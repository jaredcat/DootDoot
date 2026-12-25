import 'package:dootdoot_app/core/notifications/notification_due.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:tududi_api/tududi_api.dart';

TududiTask _task({
  String? dueDate,
  String? dueTime,
  int status = TaskStatus.notStarted,
}) {
  return TududiTask(
    id: 1,
    uid: 'play-rewards',
    name: 'Google Play Rewards',
    dueDate: dueDate,
    dueTime: dueTime,
    status: status,
  );
}

void main() {
  setUpAll(() {
    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('America/Los_Angeles'));
  });

  test('midnight due time schedules at 12:00 AM local', () {
    final when = taskDueDateTime(
      _task(dueDate: '2026-12-25', dueTime: '00:00'),
    );
    expect(when, isNotNull);
    expect(when!.year, 2026);
    expect(when.month, 12);
    expect(when.day, 25);
    expect(when.hour, 0);
    expect(when.minute, 0);
  });

  test('date-only due defaults to 09:00', () {
    final when = taskDueDateTime(_task(dueDate: '2026-12-25'));
    expect(when!.hour, 9);
    expect(when.minute, 0);
  });

  test('future midnight reminder is scheduled', () {
    final when = tz.TZDateTime(tz.local, 2026, 12, 25, 0, 0);
    final now = tz.TZDateTime(tz.local, 2026, 12, 24, 23, 50);
    expect(
      dueNotifyAction(when: when, now: now, explicitDueTime: true),
      DueNotifyAction.schedule,
    );
  });

  test('timed reminder missed by a few minutes is delivered now', () {
    final when = tz.TZDateTime(tz.local, 2026, 12, 25, 0, 0);
    final now = tz.TZDateTime(tz.local, 2026, 12, 25, 0, 9);
    expect(
      dueNotifyAction(when: when, now: now, explicitDueTime: true),
      DueNotifyAction.deliverNow,
    );
  });

  test('date-only reminder is not replayed after 09:00', () {
    final when = tz.TZDateTime(tz.local, 2026, 12, 25, 9, 0);
    final now = tz.TZDateTime(tz.local, 2026, 12, 25, 10, 0);
    expect(
      dueNotifyAction(when: when, now: now, explicitDueTime: false),
      DueNotifyAction.skip,
    );
  });

  test('timed reminder older than the grace window is skipped', () {
    final when = tz.TZDateTime(tz.local, 2026, 12, 25, 0, 0);
    final now = tz.TZDateTime(tz.local, 2026, 12, 25, 3, 0);
    expect(
      dueNotifyAction(when: when, now: now, explicitDueTime: true),
      DueNotifyAction.skip,
    );
  });
}
