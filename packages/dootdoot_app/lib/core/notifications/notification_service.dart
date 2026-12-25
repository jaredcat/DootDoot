import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:tududi_api/tududi_api.dart';

import 'notification_action_handler.dart';
import 'notification_actions.dart';
import 'notification_channels.dart';
import 'notification_due.dart';
import 'notification_preferences.dart';

typedef NotificationTapHandler = void Function(String? payload);

/// Schedules and presents local notifications. Safe to use from background
/// isolates after [initialize] has run in that isolate.
class NotificationService {
  NotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const digestNotificationId = 1;
  static const reauthNotificationId = 2;
  static const reauthPayload = 'reauth';
  static const _maxTaskNotifications = 60;

  final FlutterLocalNotificationsPlugin _plugin;
  NotificationPreferences? _preferences;
  bool _initialized = false;
  NotificationTapHandler? onNotificationTap;

  NotificationPreferences get preferences {
    final prefs = _preferences;
    if (prefs == null) {
      throw StateError('NotificationPreferences have not been attached');
    }
    return prefs;
  }

  void attachPreferences(NotificationPreferences preferences) {
    _preferences = preferences;
  }

  Future<void> initialize({NotificationTapHandler? onTap}) async {
    if (_initialized) {
      onNotificationTap = onTap ?? onNotificationTap;
      return;
    }

    onNotificationTap = onTap;
    tz_data.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // Fall back to UTC if the platform timezone cannot be resolved.
      tz.setLocalLocation(tz.UTC);
    }

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    final darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
      notificationCategories: taskDueDarwinCategories,
    );
    try {
      await _plugin.initialize(
        settings: InitializationSettings(
          android: android,
          iOS: darwin,
          macOS: darwin,
        ),
        onDidReceiveNotificationResponse: (response) {
          if (TaskNotificationActions.isQuickAction(response.actionId)) {
            handleTaskNotificationAction(response);
            return;
          }
          onNotificationTap?.call(response.payload);
        },
        onDidReceiveBackgroundNotificationResponse:
            onBackgroundNotificationResponse,
      );
      await _ensureAndroidChannels();
      _initialized = true;
    } catch (_) {
      // Missing plugin bindings in unit/widget tests.
      _initialized = false;
    }
  }

  Future<void> _ensureAndroidChannels() async {
    if (kIsWeb || !Platform.isAndroid) return;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return;

    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        DootNotificationChannels.taskDue,
        DootNotificationChannels.taskDueName,
        description: DootNotificationChannels.taskDueDescription,
        importance: Importance.high,
      ),
    );
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        DootNotificationChannels.dailyDigest,
        DootNotificationChannels.dailyDigestName,
        description: DootNotificationChannels.dailyDigestDescription,
        importance: Importance.defaultImportance,
      ),
    );
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        DootNotificationChannels.habits,
        DootNotificationChannels.habitsName,
        description: DootNotificationChannels.habitsDescription,
        importance: Importance.defaultImportance,
      ),
    );
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        DootNotificationChannels.goals,
        DootNotificationChannels.goalsName,
        description: DootNotificationChannels.goalsDescription,
        importance: Importance.defaultImportance,
      ),
    );
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        DootNotificationChannels.account,
        DootNotificationChannels.accountName,
        description: DootNotificationChannels.accountDescription,
        importance: Importance.high,
      ),
    );
  }

  Future<bool> areNotificationsAuthorized() async {
    try {
      if (kIsWeb) return false;
      if (Platform.isAndroid) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        return await android?.areNotificationsEnabled() ?? false;
      }
      if (Platform.isIOS || Platform.isMacOS) {
        final ios = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final options = await ios?.checkPermissions();
        if (options != null) {
          return options.isEnabled;
        }
        final status = await Permission.notification.status;
        return status.isGranted;
      }
      return false;
    } catch (_) {
      // Missing plugin bindings in unit/widget tests.
      return false;
    }
  }

  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final granted = await android?.requestNotificationsPermission();
      await requestExactAlarmsPermission();
      return granted ?? false;
    }
    if (Platform.isIOS || Platform.isMacOS) {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      final granted = await ios?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }
    return false;
  }

  Future<bool> canScheduleExactAlarms() async {
    if (kIsWeb || !Platform.isAndroid) return true;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    try {
      return await android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> requestExactAlarmsPermission() async {
    if (kIsWeb || !Platform.isAndroid) return;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    try {
      await android?.requestExactAlarmsPermission();
    } catch (_) {
      // Older Android / missing permission — fall back to inexact later.
    }
  }

  Future<AndroidScheduleMode> _androidScheduleMode() async {
    if (await canScheduleExactAlarms()) {
      return AndroidScheduleMode.exactAllowWhileIdle;
    }
    return AndroidScheduleMode.inexactAllowWhileIdle;
  }

  Future<void> openSystemNotificationSettings() => openAppSettings();

  Future<void> cancelAll() => _plugin.cancelAll();

  Future<void> rescheduleFromTasks({
    required List<TududiTask> tasks,
    List<TududiHabit> habits = const [],
    List<TududiGoal> goals = const [],
    bool proUnlocked = false,
  }) async {
    if (!_initialized) return;

    final authorized = await areNotificationsAuthorized();
    if (!authorized) {
      await _plugin.cancelAllPendingNotifications();
      return;
    }

    try {
      await preferences.reload();
    } catch (_) {}

    final keepIds = <int>{};
    if (preferences.taskDueEnabled) {
      keepIds.addAll(await _scheduleTaskDue(tasks));
    }
    if (preferences.dailyDigestEnabled) {
      await _scheduleDailyDigest(tasks);
      keepIds.add(digestNotificationId);
    }
    if (proUnlocked && preferences.habitsEnabled) {
      final habitId = await _scheduleHabits(habits);
      if (habitId != null) keepIds.add(habitId);
    }
    if (proUnlocked && preferences.goalsEnabled) {
      keepIds.addAll(await _scheduleGoals(goals));
    }
    await _cancelStalePending(keepIds);
  }

  Future<Set<int>> _scheduleTaskDue(List<TududiTask> tasks) async {
    final upcoming = <({TududiTask task, tz.TZDateTime when})>[];
    final missed = <({TududiTask task, tz.TZDateTime when})>[];
    final now = tz.TZDateTime.now(tz.local);
    final keepIds = <int>{};

    for (final task in tasks) {
      if (!task.isOpen) continue;
      final uid = task.uid ?? task.id.toString();
      final reminder = _taskReminder(task, uid: uid, now: now);
      if (reminder == null) continue;
      switch (reminder.action) {
        case DueNotifyAction.schedule:
          upcoming.add((task: task, when: reminder.when));
        case DueNotifyAction.deliverNow:
          missed.add((task: task, when: reminder.when));
        case DueNotifyAction.skip:
          break;
      }
    }

    upcoming.sort((a, b) => a.when.compareTo(b.when));
    missed.sort((a, b) => a.when.compareTo(b.when));
    final scheduleMode = await _androidScheduleMode();
    final pendingIds = await _pendingIds();
    final activeIds = await _activeIds();

    for (final entry in missed.take(_maxTaskNotifications)) {
      final uid = entry.task.uid ?? entry.task.id.toString();
      final id = _taskNotificationId(uid);
      final reminder = _taskReminder(entry.task, uid: uid, now: now);
      final key = reminderDeliveryKey(
        uid,
        entry.when,
        kind: reminder?.kind ?? 'due',
      );
      if (preferences.hasDeliveredDue(key) || activeIds.contains(id)) {
        await preferences.markDeliveredDue(key);
        if (reminder?.kind == 'snooze') {
          await preferences.clearSnooze(uid);
        }
        // Keep the posted alert; cancel() also dismisses a shown notification.
        keepIds.add(id);
        continue;
      }
      // Give a just-due OS alarm a brief window to fire before replacing it.
      if (pendingIds.contains(id) &&
          now.difference(entry.when) <= dueNotificationDeliveryWindow) {
        keepIds.add(id);
        continue;
      }
      await _showTaskDue(id: id, uid: uid, task: entry.task);
      await preferences.markDeliveredDue(key);
      if (reminder?.kind == 'snooze') {
        await preferences.clearSnooze(uid);
      }
      keepIds.add(id);
    }

    for (final entry in upcoming.take(_maxTaskNotifications)) {
      final uid = entry.task.uid ?? entry.task.id.toString();
      final id = _taskNotificationId(uid);
      keepIds.add(id);
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: entry.when,
        title: 'Task due',
        body: entry.task.displayName,
        payload: 'task:$uid',
        androidScheduleMode: scheduleMode,
        notificationDetails: _taskDueDetails(entry.task.displayName),
      );
    }
    return keepIds;
  }

  ({String kind, tz.TZDateTime when, DueNotifyAction action})? _taskReminder(
    TududiTask task, {
    required String uid,
    required tz.TZDateTime now,
  }) {
    final snooze = preferences.snoozeUntil(uid);
    if (snooze != null) {
      final when = tzFromLocal(snooze);
      return (
        kind: 'snooze',
        when: when,
        action: when.isAfter(now)
            ? DueNotifyAction.schedule
            : DueNotifyAction.deliverNow,
      );
    }

    final defer = taskDeferDateTime(task);
    if (defer != null && defer.isAfter(now)) {
      return (kind: 'defer', when: defer, action: DueNotifyAction.schedule);
    }
    if (defer != null) {
      return (
        kind: 'defer',
        when: defer,
        action: now.difference(defer) <= dueNotificationGrace
            ? DueNotifyAction.deliverNow
            : DueNotifyAction.skip,
      );
    }

    final when = taskDueDateTime(task);
    if (when == null) return null;
    return (
      kind: 'due',
      when: when,
      action: dueNotifyAction(
        when: when,
        now: now,
        explicitDueTime: taskHasExplicitDueTime(task),
      ),
    );
  }

  /// Asks the user to sign in again after the saved API token disappeared.
  Future<void> showReauthRequired() async {
    try {
      await initialize();
      await _plugin.show(
        id: reauthNotificationId,
        title: 'Sign in to DootDoot',
        body: 'This device no longer has the saved login. Sign in again to load your tasks.',
        payload: reauthPayload,
        notificationDetails: _details(
          channelId: DootNotificationChannels.account,
          channelName: DootNotificationChannels.accountName,
          channelDescription: DootNotificationChannels.accountDescription,
          importance: Importance.high,
        ),
      );
    } catch (_) {
      // Missing plugin bindings in unit/widget tests.
    }
  }

  Future<void> cancelReauthRequired() async {
    try {
      await _plugin.cancel(id: reauthNotificationId);
    } catch (_) {}
  }

  Future<void> showTaskDue({required String uid, required String title}) {
    return _plugin.show(
      id: taskNotificationId(uid),
      title: 'Task due',
      body: title,
      payload: 'task:$uid',
      notificationDetails: _taskDueDetails(title),
    );
  }

  Future<void> scheduleTaskDue({
    required String uid,
    required String title,
    required DateTime when,
  }) async {
    final scheduled = tzFromLocal(when);
    await _plugin.zonedSchedule(
      id: taskNotificationId(uid),
      scheduledDate: scheduled,
      title: 'Task due',
      body: title,
      payload: 'task:$uid',
      androidScheduleMode: await _androidScheduleMode(),
      notificationDetails: _taskDueDetails(title),
    );
  }

  Future<void> cancelTaskDue(String uid) =>
      _plugin.cancel(id: taskNotificationId(uid));

  Future<void> _showTaskDue({
    required int id,
    required String uid,
    required TududiTask task,
  }) {
    return _plugin.show(
      id: id,
      title: 'Task due',
      body: task.displayName,
      payload: 'task:$uid',
      notificationDetails: _taskDueDetails(task.displayName),
    );
  }

  NotificationDetails _taskDueDetails(String body) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        DootNotificationChannels.taskDue,
        DootNotificationChannels.taskDueName,
        channelDescription: DootNotificationChannels.taskDueDescription,
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        styleInformation: BigTextStyleInformation(body),
        actions: taskDueAndroidActions,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        categoryIdentifier: TaskNotificationActions.darwinCategory,
      ),
    );
  }

  Future<Set<int>> _pendingIds() async {
    try {
      final pending = await _plugin.pendingNotificationRequests();
      return {for (final item in pending) item.id};
    } catch (_) {
      return {};
    }
  }

  Future<Set<int>> _activeIds() async {
    try {
      final active = await _plugin.getActiveNotifications();
      return {
        for (final item in active)
          if (item.id != null) item.id!,
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> _cancelStalePending(Set<int> keepIds) async {
    try {
      final pending = await _plugin.pendingNotificationRequests();
      for (final item in pending) {
        if (!keepIds.contains(item.id)) {
          await _plugin.cancel(id: item.id);
        }
      }
    } catch (_) {
      // Plugin unavailable in tests.
    }
  }

  Future<void> _scheduleDailyDigest(List<TududiTask> tasks) async {
    final hour = preferences.digestHour;
    var next = tz.TZDateTime(
      tz.local,
      tz.TZDateTime.now(tz.local).year,
      tz.TZDateTime.now(tz.local).month,
      tz.TZDateTime.now(tz.local).day,
      hour,
    );
    if (!next.isAfter(tz.TZDateTime.now(tz.local))) {
      next = next.add(const Duration(days: 1));
    }

    final todayCount = tasks.where((t) {
      if (!t.isOpen || t.dueDate == null) return false;
      final due = DateTime.tryParse(t.dueDate!);
      if (due == null) return false;
      final now = DateTime.now();
      return due.year == now.year &&
          due.month == now.month &&
          due.day == now.day;
    }).length;

    final body = todayCount == 0
        ? 'No tasks for today'
        : todayCount == 1
        ? '1 task for today'
        : '$todayCount tasks for today';

    await _plugin.zonedSchedule(
      id: digestNotificationId,
      scheduledDate: next,
      title: 'Today in DootDoot',
      body: body,
      payload: 'digest',
      androidScheduleMode: await _androidScheduleMode(),
      matchDateTimeComponents: DateTimeComponents.time,
      notificationDetails: _details(
        channelId: DootNotificationChannels.dailyDigest,
        channelName: DootNotificationChannels.dailyDigestName,
        channelDescription: DootNotificationChannels.dailyDigestDescription,
      ),
    );
  }

  Future<int?> _scheduleHabits(List<TududiHabit> habits) async {
    final incomplete = habits.where((h) => !h.completedToday).toList();
    if (incomplete.isEmpty) return null;

    var when = tz.TZDateTime(
      tz.local,
      tz.TZDateTime.now(tz.local).year,
      tz.TZDateTime.now(tz.local).month,
      tz.TZDateTime.now(tz.local).day,
      18,
    );
    if (!when.isAfter(tz.TZDateTime.now(tz.local))) {
      when = when.add(const Duration(days: 1));
    }

    final names = incomplete.take(3).map((h) => h.name).join(', ');
    final more = incomplete.length > 3 ? ' +${incomplete.length - 3} more' : '';

    await _plugin.zonedSchedule(
      id: 200001,
      scheduledDate: when,
      title: 'Habits waiting',
      body: '$names$more',
      payload: 'habits',
      androidScheduleMode: await _androidScheduleMode(),
      matchDateTimeComponents: DateTimeComponents.time,
      notificationDetails: _details(
        channelId: DootNotificationChannels.habits,
        channelName: DootNotificationChannels.habitsName,
        channelDescription: DootNotificationChannels.habitsDescription,
      ),
    );
    return 200001;
  }

  Future<Set<int>> _scheduleGoals(List<TududiGoal> goals) async {
    final now = tz.TZDateTime.now(tz.local);
    final upcoming = <({TududiGoal goal, tz.TZDateTime when})>[];
    final keepIds = <int>{};

    for (final goal in goals) {
      if (goal.status != 'active') continue;
      final date = goal.targetDate;
      if (date == null || date.isEmpty) continue;
      final parsed = DateTime.tryParse(date);
      if (parsed == null) continue;
      final when = tz.TZDateTime(
        tz.local,
        parsed.year,
        parsed.month,
        parsed.day,
        9,
      );
      if (!when.isAfter(now)) continue;
      upcoming.add((goal: goal, when: when));
    }

    upcoming.sort((a, b) => a.when.compareTo(b.when));
    final scheduleMode = await _androidScheduleMode();
    for (final entry in upcoming.take(20)) {
      final uid = entry.goal.uid ?? entry.goal.id.toString();
      final id = _goalNotificationId(uid);
      keepIds.add(id);
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: entry.when,
        title: 'Goal deadline',
        body: entry.goal.title,
        payload: 'goal:$uid',
        androidScheduleMode: scheduleMode,
        notificationDetails: _details(
          channelId: DootNotificationChannels.goals,
          channelName: DootNotificationChannels.goalsName,
          channelDescription: DootNotificationChannels.goalsDescription,
        ),
      );
    }
    return keepIds;
  }

  NotificationDetails _details({
    required String channelId,
    required String channelName,
    required String channelDescription,
    Importance importance = Importance.defaultImportance,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: importance,
        priority: importance == Importance.high
            ? Priority.high
            : Priority.defaultPriority,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
  }

  int taskNotificationId(String uid) => 1000 + (uid.hashCode.abs() % 90000);

  int _taskNotificationId(String uid) => taskNotificationId(uid);

  int _goalNotificationId(String uid) => 300000 + (uid.hashCode.abs() % 90000);
}
