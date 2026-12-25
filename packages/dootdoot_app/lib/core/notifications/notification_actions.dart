import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:tududi_api/tududi_api.dart';

/// Action ids sent back when a due-task notification button is used.
abstract final class TaskNotificationActions {
  static const done = 'task_done';
  static const snooze = 'task_snooze';
  static const tomorrow = 'task_tomorrow';

  /// iOS / macOS category registered at plugin initialize.
  static const darwinCategory = 'task_due';

  static const snoozeDuration = Duration(hours: 1);
  static const tomorrowHour = 9;

  static bool isQuickAction(String? actionId) =>
      actionId == done || actionId == snooze || actionId == tomorrow;
}

String? taskUidFromPayload(String? payload) {
  if (payload == null || !payload.startsWith('task:')) return null;
  final uid = payload.substring('task:'.length);
  return uid.isEmpty ? null : uid;
}

DateTime snoozeUntilFrom(
  DateTime now, {
  Duration duration = TaskNotificationActions.snoozeDuration,
}) {
  return now.add(duration);
}

/// Tomorrow at 09:00 local, matching in-app defer.
DateTime tomorrowMorningFrom(
  DateTime now, {
  int hour = TaskNotificationActions.tomorrowHour,
}) {
  final tomorrow = DateTime(
    now.year,
    now.month,
    now.day,
  ).add(const Duration(days: 1));
  return DateTime(tomorrow.year, tomorrow.month, tomorrow.day, hour);
}

tz.TZDateTime tzFromLocal(DateTime local, {tz.Location? location}) {
  final loc = location ?? tz.local;
  final wall = local.isUtc ? local.toLocal() : local;
  return tz.TZDateTime(
    loc,
    wall.year,
    wall.month,
    wall.day,
    wall.hour,
    wall.minute,
    wall.second,
  );
}

tz.TZDateTime? taskDeferDateTime(TududiTask task, {tz.Location? location}) {
  final raw = task.deferUntil;
  if (raw == null || raw.isEmpty) return null;
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return null;
  return tzFromLocal(parsed, location: location);
}

const taskDueAndroidActions = <AndroidNotificationAction>[
  AndroidNotificationAction(
    TaskNotificationActions.done,
    'Done',
    cancelNotification: true,
  ),
  AndroidNotificationAction(
    TaskNotificationActions.snooze,
    'Snooze',
    cancelNotification: true,
  ),
  AndroidNotificationAction(
    TaskNotificationActions.tomorrow,
    'Tomorrow',
    cancelNotification: true,
  ),
];

final taskDueDarwinCategories = <DarwinNotificationCategory>[
  DarwinNotificationCategory(
    TaskNotificationActions.darwinCategory,
    actions: <DarwinNotificationAction>[
      DarwinNotificationAction.plain(TaskNotificationActions.done, 'Done'),
      DarwinNotificationAction.plain(TaskNotificationActions.snooze, 'Snooze'),
      DarwinNotificationAction.plain(
        TaskNotificationActions.tomorrow,
        'Tomorrow',
      ),
    ],
  ),
];
