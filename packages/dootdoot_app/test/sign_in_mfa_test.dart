import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dootdoot_app/core/accounts/account_session.dart';
import 'package:dootdoot_app/core/accounts/account_store.dart';
import 'package:dootdoot_app/core/providers.dart';
import 'package:dootdoot_app/features/auth/sign_in_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tududi_api/tududi_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = _OfflineHttpOverrides();

  testWidgets('MFA fields appear after a stubbed mfa_required login', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = AccountStore(prefs);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          accountSessionProvider.overrideWithValue(_MfaSession(store)),
        ],
        child: const MaterialApp(home: SignInPage(kind: 'cloud')),
      ),
    );
    await tester.pump();

    await tester.enterText(find.byType(TextFormField).at(0), 'ada@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Two-factor authentication'), findsOneWidget);
    expect(find.text('Authentication code'), findsOneWidget);
    expect(find.text('Use a recovery code'), findsOneWidget);
    expect(find.text('Email'), findsNothing);
    expect(find.text('Password'), findsNothing);

    await tester.tap(find.text('Use a recovery code'));
    await tester.pump();
    expect(find.text('Recovery code'), findsOneWidget);
    expect(find.text('Use an authenticator code'), findsOneWidget);
  });
}

class _MfaSession extends AccountSessionService {
  _MfaSession(super.store);

  @override
  Future<PasswordSignInResult> signInWithPassword({
    required String baseUrl,
    required String email,
    required String password,
    String? label,
  }) async {
    final jar = CookieJar();
    return PasswordSignInResult.mfaRequired(
      PendingMfaSignIn(
        baseUrl: TududiUrls.cloud,
        email: email,
        cookieJar: jar,
        sessionClient: const TududiClientFactory().create(
          TududiClientConfig(baseUrl: TududiUrls.cloud, cookieJar: jar),
        ),
      ),
    );
  }
}

class _OfflineHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _OfflineHttpClient();
}

class _OfflineHttpClient implements HttpClient {
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) {
    return Future<HttpClientRequest>.error(const SocketException('offline'));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.isMethod) {
      return Future<Object?>.error(const SocketException('offline'));
    }
    return null;
  }
}
