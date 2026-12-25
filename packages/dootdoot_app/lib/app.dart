import 'dart:async';

import 'package:dootdoot_design/dootdoot_design.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:pro_api/pro_api.dart';

import 'core/accounts/session_reauth_notice.dart';
import 'core/edit_history/edit_history.dart';
import 'core/notifications/notification_bootstrap.dart';
import 'core/notifications/notification_providers.dart';
import 'core/providers.dart';
import 'features/tasks/task_providers.dart';
import 'core/offline/connectivity_sync.dart';
import 'core/offline/offline_write_coordinator.dart';
import 'core/routing/app_router.dart';

class DootdootApp extends ConsumerStatefulWidget {
  const DootdootApp({super.key});

  @override
  ConsumerState<DootdootApp> createState() => _DootdootAppState();
}

class _DootdootAppState extends ConsumerState<DootdootApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final service = ref.read(notificationServiceProvider);
      service.initialize(
        onTap: (payload) {
          final context = rootNavigatorKey.currentContext;
          if (context != null) {
            handleNotificationPayload(context, payload);
          }
        },
      );
      // Start connectivity → outbox drain listener (Pro).
      ref.read(connectivitySyncProvider);
      ref.read(syncStatusProvider.notifier).refreshPending();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        // Flush coalesced undo/redo writes before the process may be suspended.
        // Skip `inactive` (dialogs / app switcher peek) to avoid write storms.
        ref.read(editHistoryProvider.notifier).flushPending();
        ref.read(offlineWriteCoordinatorProvider).drain();
      case AppLifecycleState.resumed:
        ref.read(offlineWriteCoordinatorProvider).drain();
        // Pick up Play / App Store promo redemptions that happened outside the app.
        ref.read(proControllerProvider.notifier).syncPurchases();
        ref.invalidate(sessionAuthProvider);
        _refreshAfterNotificationActions();
      case AppLifecycleState.inactive:
        break;
    }
  }

  Future<void> _refreshAfterNotificationActions() async {
    try {
      await ref.read(sharedPreferencesProvider).reload();
    } catch (_) {}
    ref.invalidate(notificationPreferencesProvider);
    for (final filter in TaskListFilter.values) {
      ref.invalidate(tasksProvider(filter));
    }
    ref.invalidate(notificationScheduleProvider);
  }

  Future<void> _syncReauthNotice(SessionAuth auth) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final service = ref.read(notificationServiceProvider);
    if (auth == SessionAuth.needsReauth) {
      final account = ref.read(activeAccountProvider);
      if (account == null) return;
      await SessionReauthNotice.maybeShow(
        service: service,
        prefs: prefs,
        accountId: account.id,
      );
      return;
    }
    if (auth == SessionAuth.signedIn || auth == SessionAuth.signedOut) {
      await SessionReauthNotice.clear(service: service, prefs: prefs);
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    ref.listen<AsyncValue<SessionAuth>>(sessionAuthProvider, (_, next) {
      next.whenData((auth) => unawaited(_syncReauthNotice(auth)));
    });
    ref.watch(sessionAuthProvider).whenData((auth) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_syncReauthNotice(auth));
      });
    });

    return MaterialApp.router(
      title: 'DootDoot',
      debugShowCheckedModeBanner: false,
      theme: DootTheme.light(),
      darkTheme: DootTheme.dark(),
      themeMode: ThemeMode.system,
      routerConfig: router,
    );
  }
}
