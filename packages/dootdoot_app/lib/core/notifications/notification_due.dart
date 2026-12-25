import 'package:timezone/timezone.dart' as tz;
import 'package:tududi_api/tududi_api.dart';

/// How long after a timed due instant DootDoot may still deliver a missed alert.
const dueNotificationGrace = Duration(hours: 2);

/// If a timed reminder is only slightly overdue, leave the OS alarm in place.
const dueNotificationDeliveryWindow = Duration(minutes: 2);

enum DueNotifyAction { skip, schedule, deliverNow }

/// Local due instant for [task], using `due_time` when set and 09:00 otherwise.
tz.TZDateTime? taskDueDateTime(TududiTask task, {tz.Location? location}) {
  final dateRaw = task.dueDate;
  if (dateRaw == null || dateRaw.isEmpty) return null;
  final date = DateTime.tryParse(dateRaw);
  if (date == null) return null;

  var hour = 9;
  var minute = 0;
  final timeRaw = task.dueTime;
  if (timeRaw != null && timeRaw.isNotEmpty) {
    final parts = timeRaw.split(':');
    if (parts.isNotEmpty) {
      hour = int.tryParse(parts[0]) ?? 9;
    }
    if (parts.length > 1) {
      minute = int.tryParse(parts[1]) ?? 0;
    }
  }

  return tz.TZDateTime(
    location ?? tz.local,
    date.year,
    date.month,
    date.day,
    hour,
    minute,
  );
}

bool taskHasExplicitDueTime(TududiTask task) {
  final timeRaw = task.dueTime;
  return timeRaw != null && timeRaw.isNotEmpty;
}

/// Decide whether to schedule, fire immediately, or ignore a due instant.
DueNotifyAction dueNotifyAction({
  required tz.TZDateTime when,
  required tz.TZDateTime now,
  required bool explicitDueTime,
  Duration grace = dueNotificationGrace,
}) {
  if (when.isAfter(now)) return DueNotifyAction.schedule;
  if (!explicitDueTime) return DueNotifyAction.skip;
  if (now.difference(when) <= grace) return DueNotifyAction.deliverNow;
  return DueNotifyAction.skip;
}

String dueDeliveryKey(String uid, tz.TZDateTime when) {
  return reminderDeliveryKey(uid, when);
}

String reminderDeliveryKey(
  String uid,
  tz.TZDateTime when, {
  String kind = 'due',
}) {
  final y = when.year.toString().padLeft(4, '0');
  final m = when.month.toString().padLeft(2, '0');
  final d = when.day.toString().padLeft(2, '0');
  final h = when.hour.toString().padLeft(2, '0');
  final min = when.minute.toString().padLeft(2, '0');
  final stamp = '$y-$m-${d}T$h:$min';
  if (kind == 'due') return '$uid|$stamp';
  return '$uid|$kind|$stamp';
}
