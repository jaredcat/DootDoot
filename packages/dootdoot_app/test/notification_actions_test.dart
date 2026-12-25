import 'package:dootdoot_app/core/notifications/notification_actions.dart';
import 'package:dootdoot_app/core/notifications/notification_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:tududi_api/tududi_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('America/Los_Angeles'));
  });

  test('payload uid parsing', () {
    expect(taskUidFromPayload('task:play-rewards'), 'play-rewards');
    expect(taskUidFromPayload('task:'), isNull);
    expect(taskUidFromPayload('digest'), isNull);
    expect(taskUidFromPayload(null), isNull);
  });

  test('quick action ids', () {
    expect(TaskNotificationActions.isQuickAction('task_done'), isTrue);
    expect(TaskNotificationActions.isQuickAction('task_snooze'), isTrue);
    expect(TaskNotificationActions.isQuickAction('task_tomorrow'), isTrue);
    expect(TaskNotificationActions.isQuickAction(null), isFalse);
    expect(TaskNotificationActions.isQuickAction('open'), isFalse);
  });

  test('snooze is one hour later', () {
    final now = DateTime(2026, 12, 25, 0, 38);
    expect(snoozeUntilFrom(now), DateTime(2026, 12, 25, 1, 38));
  });

  test('tomorrow defers until 09:00 the next day', () {
    final now = DateTime(2026, 12, 25, 0, 38);
    expect(tomorrowMorningFrom(now), DateTime(2026, 12, 26, 9));
  });

  test('defer_until parses into local time', () {
    final task = TududiTask(
      id: 1,
      uid: 'play-rewards',
      name: 'Google Play Rewards',
      deferUntil: '2026-12-26T09:00:00',
    );
    final when = taskDeferDateTime(task);
    expect(when, isNotNull);
    expect(when!.year, 2026);
    expect(when.month, 12);
    expect(when.day, 26);
    expect(when.hour, 9);
  });

  test('snooze until is remembered per task', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = NotificationPreferences(
      await SharedPreferences.getInstance(),
    );
    final until = DateTime.utc(2026, 12, 25, 9, 38);

    expect(prefs.snoozeUntil('play-rewards'), isNull);
    await prefs.setSnoozeUntil('play-rewards', until);
    expect(prefs.snoozeUntil('play-rewards')?.toUtc(), until);
    await prefs.clearSnooze('play-rewards');
    expect(prefs.snoozeUntil('play-rewards'), isNull);
  });
}
