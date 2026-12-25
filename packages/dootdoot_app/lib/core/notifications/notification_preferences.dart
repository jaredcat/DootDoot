import 'package:shared_preferences/shared_preferences.dart';

/// On-device notification toggles and permission-prompt state.
class NotificationPreferences {
  NotificationPreferences(this._prefs);

  static const askedKey = 'dootdoot.notif.asked';
  static const taskDueKey = 'dootdoot.notif.taskDue';
  static const dailyDigestKey = 'dootdoot.notif.dailyDigest';
  static const habitsKey = 'dootdoot.notif.habits';
  static const goalsKey = 'dootdoot.notif.goals';
  static const digestHourKey = 'dootdoot.notif.digestHour';
  static const exactAskedKey = 'dootdoot.notif.exactAsked';
  static const deliveredKey = 'dootdoot.notif.deliveredDue';
  static const snoozeKey = 'dootdoot.notif.snoozeUntil';
  static const _maxDelivered = 80;

  final SharedPreferences _prefs;

  bool get permissionAsked => _prefs.getBool(askedKey) ?? false;

  Future<void> setPermissionAsked(bool value) =>
      _prefs.setBool(askedKey, value);

  bool get taskDueEnabled => _prefs.getBool(taskDueKey) ?? false;

  Future<void> setTaskDueEnabled(bool value) =>
      _prefs.setBool(taskDueKey, value);

  bool get dailyDigestEnabled => _prefs.getBool(dailyDigestKey) ?? false;

  Future<void> setDailyDigestEnabled(bool value) =>
      _prefs.setBool(dailyDigestKey, value);

  bool get habitsEnabled => _prefs.getBool(habitsKey) ?? false;

  Future<void> setHabitsEnabled(bool value) => _prefs.setBool(habitsKey, value);

  bool get goalsEnabled => _prefs.getBool(goalsKey) ?? false;

  Future<void> setGoalsEnabled(bool value) => _prefs.setBool(goalsKey, value);

  int get digestHour => _prefs.getInt(digestHourKey) ?? 8;

  Future<void> setDigestHour(int hour) =>
      _prefs.setInt(digestHourKey, hour.clamp(0, 23));

  bool get exactAsked => _prefs.getBool(exactAskedKey) ?? false;

  Future<void> setExactAsked(bool value) =>
      _prefs.setBool(exactAskedKey, value);

  bool hasDeliveredDue(String key) =>
      (_prefs.getStringList(deliveredKey) ?? const []).contains(key);

  Future<void> markDeliveredDue(String key) async {
    final next = [...(_prefs.getStringList(deliveredKey) ?? const <String>[])];
    next.remove(key);
    next.add(key);
    if (next.length > _maxDelivered) {
      next.removeRange(0, next.length - _maxDelivered);
    }
    await _prefs.setStringList(deliveredKey, next);
  }

  /// Defaults turned on after the user grants OS notification permission.
  Future<void> enableRecommendedDefaults() async {
    await setTaskDueEnabled(true);
    await setDailyDigestEnabled(true);
  }

  Future<void> reload() => _prefs.reload();

  DateTime? snoozeUntil(String uid) {
    for (final entry in _prefs.getStringList(snoozeKey) ?? const <String>[]) {
      final split = entry.indexOf('|');
      if (split <= 0) continue;
      if (entry.substring(0, split) != uid) continue;
      return DateTime.tryParse(entry.substring(split + 1));
    }
    return null;
  }

  Future<void> setSnoozeUntil(String uid, DateTime until) async {
    final next = <String>[
      for (final entry in _prefs.getStringList(snoozeKey) ?? const <String>[])
        if (!entry.startsWith('$uid|')) entry,
      '$uid|${until.toUtc().toIso8601String()}',
    ];
    await _prefs.setStringList(snoozeKey, next);
  }

  Future<void> clearSnooze(String uid) async {
    final current = _prefs.getStringList(snoozeKey) ?? const <String>[];
    final next = [
      for (final entry in current)
        if (!entry.startsWith('$uid|')) entry,
    ];
    if (next.length == current.length) return;
    await _prefs.setStringList(snoozeKey, next);
  }
}
