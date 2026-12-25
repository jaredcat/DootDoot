import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tududi_api/tududi_api.dart';

import '../accounts/account_profile.dart';
import '../accounts/account_secrets.dart';
import '../accounts/account_store.dart';
import '../offline/drift/drift_offline_cache.dart';
import '../sync/background_sync.dart';
import 'notification_actions.dart';
import 'notification_preferences.dart';

/// Handles Done / Snooze / Tomorrow from a due-task notification.
///
/// Runs on a background isolate when the OS does not open the UI.
@pragma('vm:entry-point')
Future<void> onBackgroundNotificationResponse(
  NotificationResponse response,
) async {
  WidgetsFlutterBinding.ensureInitialized();
  await handleTaskNotificationAction(response);
}

Future<void> handleTaskNotificationAction(NotificationResponse response) async {
  if (!TaskNotificationActions.isQuickAction(response.actionId)) return;
  final uid = taskUidFromPayload(response.payload);
  if (uid == null) return;

  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final notifPrefs = NotificationPreferences(prefs);
    final service = BackgroundSync.notificationService;
    service.attachPreferences(notifPrefs);
    await service.initialize();

    final lookup = await _lookupTask(uid, prefs);
    final title = lookup?.task.displayName ?? 'Task';

    switch (response.actionId) {
      case TaskNotificationActions.done:
        final ok = await _completeTask(uid, lookup, prefs);
        if (!ok) {
          await service.showTaskDue(uid: uid, title: title);
          return;
        }
        await notifPrefs.clearSnooze(uid);
        await service.cancelTaskDue(uid);
      case TaskNotificationActions.snooze:
        final until = snoozeUntilFrom(DateTime.now());
        await notifPrefs.setSnoozeUntil(uid, until);
        await service.cancelTaskDue(uid);
        await service.scheduleTaskDue(uid: uid, title: title, when: until);
      case TaskNotificationActions.tomorrow:
        final until = tomorrowMorningFrom(DateTime.now());
        final deferred = await _deferTask(uid, lookup, prefs, until);
        if (!deferred) {
          await notifPrefs.setSnoozeUntil(uid, until);
        } else {
          await notifPrefs.clearSnooze(uid);
        }
        await service.cancelTaskDue(uid);
        await service.scheduleTaskDue(uid: uid, title: title, when: until);
    }

    await BackgroundSync.run(notifications: service);
  } catch (_) {
    // Keep the isolate alive if a single action fails.
  }
}

class _TaskLookup {
  const _TaskLookup({
    required this.account,
    required this.client,
    required this.task,
  });

  final AccountProfile account;
  final TududiClient client;
  final TududiTask task;
}

Future<_TaskLookup?> _lookupTask(String uid, SharedPreferences prefs) async {
  final store = AccountStore(prefs);
  final secrets = AccountSecrets();
  final factory = const TududiClientFactory();
  final accounts = store.loadAccounts();
  final ordered = <AccountProfile>[
    if (store.activeAccount != null) store.activeAccount!,
    ...accounts.where((account) => account.id != store.activeAccount?.id),
  ];

  for (final account in ordered) {
    final token = await secrets.readBearerToken(account.id);
    if (token == null || token.isEmpty) continue;
    final client = factory.create(
      TududiClientConfig(baseUrl: account.baseUrl, bearerToken: token),
    );
    try {
      final task = await client.getTask(uid);
      return _TaskLookup(account: account, client: client, task: task);
    } catch (_) {
      // Wrong account or unreachable server — try the next signed-in account.
    }
  }
  return null;
}

Future<bool> _completeTask(
  String uid,
  _TaskLookup? lookup,
  SharedPreferences prefs,
) async {
  if (lookup == null) return false;
  try {
    await lookup.client.completeTask(uid);
    return true;
  } on TududiApiException catch (e) {
    if (await _queueIfPro(
      prefs: prefs,
      accountId: lookup.account.id,
      error: e,
      op: {
        'entity': 'task',
        'op': 'complete',
        'clientId': DateTime.now().toIso8601String(),
        'uid': uid,
        'body': {'done': true},
      },
    )) {
      return true;
    }
    return false;
  } catch (_) {
    return false;
  }
}

Future<bool> _deferTask(
  String uid,
  _TaskLookup? lookup,
  SharedPreferences prefs,
  DateTime until,
) async {
  if (lookup == null) return false;
  final body = {'defer_until': until.toIso8601String()};
  try {
    await lookup.client.updateTask(uid, body);
    return true;
  } on TududiApiException catch (e) {
    if (await _queueIfPro(
      prefs: prefs,
      accountId: lookup.account.id,
      error: e,
      op: {
        'entity': 'task',
        'op': 'update',
        'clientId': DateTime.now().toIso8601String(),
        'uid': uid,
        'body': body,
      },
    )) {
      return true;
    }
    return false;
  } catch (_) {
    return false;
  }
}

Future<bool> _queueIfPro({
  required SharedPreferences prefs,
  required String accountId,
  required TududiApiException error,
  required Map<String, dynamic> op,
}) async {
  if (!error.isTransportFailure) return false;
  final proUnlocked = prefs.getBool('dootdoot.proUnlocked') ?? false;
  if (!proUnlocked) return false;
  try {
    final cache = DriftOfflineCache.open(prefs: prefs);
    await cache.enqueueWrite(accountId, op);
    return true;
  } catch (_) {
    return false;
  }
}
