import 'dart:convert';
import 'dart:io';

import 'package:dootdoot_app/core/accounts/account_secrets.dart';
import 'package:dootdoot_app/core/accounts/account_store.dart';
import 'package:dootdoot_app/core/deeplink/pending_doot_link.dart';
import 'package:dootdoot_app/core/providers.dart';
import 'package:dootdoot_app/core/routing/app_router.dart';
import 'package:dootdoot_app/features/auth/sign_in_page.dart';
import 'package:dootdoot_app/features/tasks/task_detail_page.dart';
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
  HttpOverrides.global = _OfflineHttpOverrides();

  const hostA = 'https://todo.example.com';
  const hostB = 'https://other.example.com';

  Map<String, Object> accountJson({
    required String id,
    required String baseUrl,
    required String lastUsedAt,
  }) {
    return {
      'id': id,
      'baseUrl': baseUrl,
      'label': id,
      'email': '$id@example.com',
      'authKind': 'apiToken',
      'createdAt': '2026-01-01T00:00:00.000',
      'lastUsedAt': lastUsedAt,
    };
  }

  Future<void> pumpRouter(
    WidgetTester tester, {
    required SharedPreferences prefs,
    required AccountStore store,
  }) async {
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
  }

  testWidgets('signed-in deep link opens the matching task', (tester) async {
    SharedPreferences.setMockInitialValues({
      'dootdoot.accounts': jsonEncode([
        accountJson(
          id: 'acc-a',
          baseUrl: hostA,
          lastUsedAt: '2026-01-01T00:00:00.000',
        ),
      ]),
      'dootdoot.activeAccountId': 'acc-a',
    });
    final prefs = await SharedPreferences.getInstance();
    final store = AccountStore(
      prefs,
      secrets: _MemorySecrets({'account/acc-a/bearer': 'token-a'}),
    );

    await pumpRouter(tester, prefs: prefs, store: store);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    container
        .read(appRouterProvider)
        .go('/task/tsk_1?host=${Uri.encodeQueryComponent(hostA)}');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(TaskDetailPage), findsOneWidget);
    expect(find.text('Copy link'), findsNothing);
    expect(find.byTooltip('Copy link'), findsOneWidget);
  });

  testWidgets('signed-in tududi Cloud URL opens the matching task', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'dootdoot.accounts': jsonEncode([
        accountJson(
          id: 'acc-cloud',
          baseUrl: 'https://app.tududi.com',
          lastUsedAt: '2026-01-01T00:00:00.000',
        ),
      ]),
      'dootdoot.activeAccountId': 'acc-cloud',
    });
    final prefs = await SharedPreferences.getInstance();
    final store = AccountStore(
      prefs,
      secrets: _MemorySecrets({'account/acc-cloud/bearer': 'token-cloud'}),
    );

    await pumpRouter(tester, prefs: prefs, store: store);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    container
        .read(appRouterProvider)
        .go('https://app.tududi.com/task/tsk_cloud');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(TaskDetailPage), findsOneWidget);
  });

  testWidgets('deep link switches to the account for that host', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'dootdoot.accounts': jsonEncode([
        accountJson(
          id: 'acc-a',
          baseUrl: hostA,
          lastUsedAt: '2026-06-01T00:00:00.000',
        ),
        accountJson(
          id: 'acc-b',
          baseUrl: hostB,
          lastUsedAt: '2026-01-01T00:00:00.000',
        ),
      ]),
      'dootdoot.activeAccountId': 'acc-a',
    });
    final prefs = await SharedPreferences.getInstance();
    final store = AccountStore(
      prefs,
      secrets: _MemorySecrets({
        'account/acc-a/bearer': 'token-a',
        'account/acc-b/bearer': 'token-b',
      }),
    );

    await pumpRouter(tester, prefs: prefs, store: store);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    container
        .read(appRouterProvider)
        .go('/task/tsk_2?host=${Uri.encodeQueryComponent(hostB)}');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(container.read(activeAccountIdProvider), 'acc-b');
    expect(find.byType(TaskDetailPage), findsOneWidget);
  });

  testWidgets('signed-out deep link opens sign-in with the server prefilled', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = AccountStore(prefs, secrets: _MemorySecrets());

    await pumpRouter(tester, prefs: prefs, store: store);
    expect(find.text('Continue with tududi Cloud'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    container
        .read(appRouterProvider)
        .go('/task/tsk_3?host=${Uri.encodeQueryComponent(hostA)}');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(SignInPage), findsOneWidget);
    final urlField = tester
        .widgetList<TextField>(find.byType(TextField))
        .firstWhere((field) {
          final decoration = field.decoration;
          return decoration is InputDecoration &&
              decoration.labelText == 'Server URL';
        });
    expect(urlField.controller?.text, hostA);
    expect(readPendingDootLink(prefs)?.uid, 'tsk_3');
  });
}

class _OfflineHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _OfflineHttpClient();
}

class _OfflineHttpClient extends Fake implements HttpClient {
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) {
    throw const SocketException('offline');
  }

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);

  @override
  set autoUncompress(bool value) {}

  @override
  void close({bool force = false}) {}
}
