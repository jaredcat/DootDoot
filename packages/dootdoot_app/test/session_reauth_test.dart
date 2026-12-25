import 'dart:convert';

import 'package:dootdoot_app/core/accounts/account_profile.dart';
import 'package:dootdoot_app/core/accounts/account_secrets.dart';
import 'package:dootdoot_app/core/accounts/account_store.dart';
import 'package:dootdoot_app/core/accounts/session_reauth_notice.dart';
import 'package:dootdoot_app/core/notifications/notification_service.dart';
import 'package:dootdoot_app/core/providers.dart';
import 'package:dootdoot_app/core/routing/app_router.dart';
import 'package:dootdoot_app/features/auth/sign_in_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemorySecrets extends AccountSecrets {
  _MemorySecrets([Map<String, String>? seed]) : _data = {...?seed};

  final Map<String, String> _data;

  @override
  Future<void> saveBearerToken(String accountId, String token) async {
    _data['account/$accountId/bearer'] = token;
  }

  @override
  Future<String?> readBearerToken(String accountId) async {
    return _data['account/$accountId/bearer'];
  }

  @override
  Future<void> deleteAll(String accountId) async {
    _data.remove('account/$accountId/bearer');
    _data.remove('account/$accountId/cookies');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const accountId = 'acc-1';
  final accountJson = jsonEncode([
    {
      'id': accountId,
      'baseUrl': 'https://todo.example.com',
      'label': 'Example',
      'email': 'ada@example.com',
      'authKind': 'apiToken',
      'createdAt': '2026-01-01T00:00:00.000',
      'lastUsedAt': '2026-01-01T00:00:00.000',
    },
  ]);

  Future<SharedPreferences> prefsWithAccount() async {
    SharedPreferences.setMockInitialValues({
      'dootdoot.accounts': accountJson,
      'dootdoot.activeAccountId': accountId,
    });
    return SharedPreferences.getInstance();
  }

  test('hasBearerToken is false when the saved token is missing', () async {
    final prefs = await prefsWithAccount();
    final store = AccountStore(prefs, secrets: _MemorySecrets());

    expect(store.loadAccounts(), isNotEmpty);
    expect(await store.hasBearerToken(accountId), isFalse);

    await store.addAccount(
      baseUrl: 'https://todo.example.com',
      email: 'ada@example.com',
      authKind: AccountAuthKind.apiToken,
      bearerToken: 'token-1',
    );
    expect(await store.hasBearerToken(accountId), isTrue);
  });

  test('reauth notice is posted once per missing-token account', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final service = NotificationService();

    await SessionReauthNotice.maybeShow(
      service: service,
      prefs: prefs,
      accountId: accountId,
    );
    // Notifications are unauthorized in unit tests, so nothing is stored yet.
    expect(prefs.getString(SessionReauthNotice.prefsKey), isNull);

    await prefs.setString(SessionReauthNotice.prefsKey, accountId);
    await SessionReauthNotice.maybeShow(
      service: service,
      prefs: prefs,
      accountId: accountId,
    );
    expect(prefs.getString(SessionReauthNotice.prefsKey), accountId);

    await SessionReauthNotice.clear(service: service, prefs: prefs);
    expect(prefs.getString(SessionReauthNotice.prefsKey), isNull);
  });

  testWidgets('restored account without a token opens sign-in again', (
    tester,
  ) async {
    final prefs = await prefsWithAccount();
    final store = AccountStore(prefs, secrets: _MemorySecrets());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          accountStoreProvider.overrideWithValue(store),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            return MaterialApp.router(
              routerConfig: ref.watch(appRouterProvider),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign in again'), findsOneWidget);
    expect(
      find.text(
        'This device no longer has the saved login for this account. '
        'Sign in again to load your tasks.',
      ),
      findsOneWidget,
    );
    expect(find.text('Nothing for today'), findsNothing);
    expect(find.byType(SignInPage), findsOneWidget);

    final emailField = tester
        .widgetList<TextField>(find.byType(TextField))
        .firstWhere((field) {
          final decoration = field.decoration;
          return decoration is InputDecoration &&
              decoration.labelText == 'Email';
        });
    expect(emailField.controller?.text, 'ada@example.com');
  });

  testWidgets('account with a token still opens the task shell', (
    tester,
  ) async {
    final prefs = await prefsWithAccount();
    final store = AccountStore(
      prefs,
      secrets: _MemorySecrets({'account/$accountId/bearer': 'token-1'}),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          accountStoreProvider.overrideWithValue(store),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            return MaterialApp.router(
              routerConfig: ref.watch(appRouterProvider),
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Sign in again'), findsNothing);
    expect(find.text('Today'), findsWidgets);
  });
}
