import 'package:cookie_jar/cookie_jar.dart';
import 'package:tududi_api/tududi_api.dart';

import 'account_profile.dart';
import 'account_store.dart';
import 'device_install_identity.dart';

/// Outcome of password sign-in. MFA accounts stop at a pending cookie session.
class PasswordSignInResult {
  const PasswordSignInResult.complete(this.account) : pendingMfa = null;

  const PasswordSignInResult.mfaRequired(this.pendingMfa) : account = null;

  final AccountProfile? account;
  final PendingMfaSignIn? pendingMfa;

  bool get needsMfa => pendingMfa != null;
}

/// Cookie-backed half sign-in waiting for a TOTP or recovery code.
class PendingMfaSignIn {
  PendingMfaSignIn({
    required this.baseUrl,
    required this.email,
    required this.cookieJar,
    required this.sessionClient,
    this.label,
  });

  final String baseUrl;
  final String email;
  final String? label;
  final CookieJar cookieJar;
  final TududiClient sessionClient;
}

/// Handles sign-in against a Tududi server and persists a Bearer token.
class AccountSessionService {
  AccountSessionService(
    this._store, {
    DeviceInstallIdentity? deviceIdentity,
    TududiClientFactory? clientFactory,
  }) : _deviceIdentity = deviceIdentity ?? DeviceInstallIdentity(),
       _factory = clientFactory ?? const TududiClientFactory();

  final AccountStore _store;
  final DeviceInstallIdentity _deviceIdentity;
  final TududiClientFactory _factory;

  Future<PasswordSignInResult> signInWithPassword({
    required String baseUrl,
    required String email,
    required String password,
    String? label,
  }) async {
    final normalized = TududiUrls.normalizeBaseUrl(baseUrl);
    final jar = CookieJar();
    final sessionClient = _factory.create(
      TududiClientConfig(baseUrl: normalized, cookieJar: jar),
    );

    await sessionClient.probeServer();
    final login = await sessionClient.login(email: email, password: password);
    if (login.mfaRequired) {
      return PasswordSignInResult.mfaRequired(
        PendingMfaSignIn(
          baseUrl: normalized,
          email: email,
          label: label,
          cookieJar: jar,
          sessionClient: sessionClient,
        ),
      );
    }

    final account = await _finishPasswordSession(
      sessionClient: sessionClient,
      cookieJar: jar,
      baseUrl: normalized,
      email: email,
      label: label,
      login: login,
    );
    return PasswordSignInResult.complete(account);
  }

  /// Finishes a pending 2FA login on the same cookie jar, then mints a key.
  Future<AccountProfile> completeMfaSignIn(
    PendingMfaSignIn pending, {
    String? code,
    String? recoveryCode,
  }) async {
    final login = await pending.sessionClient.completeMfaLogin(
      code: code,
      recoveryCode: recoveryCode,
    );
    return _finishPasswordSession(
      sessionClient: pending.sessionClient,
      cookieJar: pending.cookieJar,
      baseUrl: pending.baseUrl,
      email: pending.email,
      label: pending.label,
      login: login,
    );
  }

  Future<AccountProfile> _finishPasswordSession({
    required TududiClient sessionClient,
    required CookieJar cookieJar,
    required String baseUrl,
    required String email,
    required LoginResult login,
    String? label,
  }) async {
    final user = login.user;
    if (user == null) {
      throw TududiApiException(message: 'Login did not return a user');
    }
    final resolvedEmail = user.email.isNotEmpty ? user.email : email;
    final resolvedLabel = label ?? user.name ?? email;
    final userId = _storedUserId(user);

    final reused = await _tryReuseStoredToken(
      baseUrl: baseUrl,
      email: resolvedEmail,
      label: resolvedLabel,
      userId: userId,
    );
    if (reused != null) return reused;

    // Prefer API token so mutating calls skip CSRF (session writes need it).
    final withCsrf = _factory.create(
      TududiClientConfig(
        baseUrl: baseUrl,
        cookieJar: cookieJar,
        getCsrfToken: sessionClient.fetchCsrfToken,
      ),
    );
    final keyName = await _deviceIdentity.apiKeyName();
    final ApiKeyCreated created;
    try {
      created = await withCsrf.createApiKey(name: keyName);
    } on TududiApiException catch (e) {
      throw _mapApiKeyCreateError(e);
    }
    final token = created.token;
    if (token.isEmpty) {
      throw TududiApiException(message: 'Server returned an empty API token');
    }

    return _store.addAccount(
      baseUrl: baseUrl,
      email: resolvedEmail,
      authKind: AccountAuthKind.apiToken,
      bearerToken: token,
      label: resolvedLabel,
      userId: userId,
    );
  }

  Future<AccountProfile> signInWithApiToken({
    required String baseUrl,
    required String token,
    String? label,
  }) async {
    final normalized = TududiUrls.normalizeBaseUrl(baseUrl);
    final client = _factory.create(
      TududiClientConfig(baseUrl: normalized, bearerToken: token),
    );
    await client.probeServer();
    final user = await client.currentUser();
    return _store.addAccount(
      baseUrl: normalized,
      email: user.email,
      authKind: AccountAuthKind.apiToken,
      bearerToken: token,
      label: label ?? user.name ?? user.email,
      userId: _storedUserId(user),
    );
  }

  Future<TududiClient?> clientFor(AccountProfile? profile) async {
    if (profile == null) return null;
    if (!await _store.hasBearerToken(profile.id)) return null;
    final token = await _store.bearerTokenFor(profile.id);
    if (token == null || token.isEmpty) return null;
    return _factory.create(
      TududiClientConfig(baseUrl: profile.baseUrl, bearerToken: token),
    );
  }

  /// Persist a numeric user id only when the server actually sent one.
  int? _storedUserId(TududiUser user) => user.id > 0 ? user.id : null;

  /// If this account is already on device with a working token, reuse it.
  Future<AccountProfile?> _tryReuseStoredToken({
    required String baseUrl,
    required String email,
    required String label,
    int? userId,
  }) async {
    final existing = _store.findDuplicate(baseUrl: baseUrl, email: email);
    if (existing == null) return null;
    final token = await _store.bearerTokenFor(existing.id);
    if (token == null || token.isEmpty) return null;

    try {
      final client = _factory.create(
        TududiClientConfig(baseUrl: baseUrl, bearerToken: token),
      );
      await client.currentUser();
    } catch (_) {
      return null;
    }

    return _store.addAccount(
      baseUrl: baseUrl,
      email: email,
      authKind: AccountAuthKind.apiToken,
      bearerToken: token,
      label: label,
      userId: userId,
    );
  }

  TududiApiException _mapApiKeyCreateError(TududiApiException e) {
    if (!e.isRateLimited) return e;
    return TududiApiException(
      message:
          'This tududi server rate-limits API key changes (about 10/hour). '
          'Wait and try again, or use Advanced and paste an existing key from '
          'Profile → API Keys.',
      statusCode: e.statusCode ?? 429,
      body: e.body,
    );
  }
}
