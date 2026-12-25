import 'package:shared_preferences/shared_preferences.dart';

import '../notifications/notification_service.dart';

/// One-shot local notification when a restored account is missing its token.
class SessionReauthNotice {
  static const prefsKey = 'dootdoot.reauthNoticeAccountId';

  static Future<void> maybeShow({
    required NotificationService service,
    required SharedPreferences prefs,
    required String accountId,
  }) async {
    if (accountId.isEmpty) return;
    if (prefs.getString(prefsKey) == accountId) return;
    try {
      if (!await service.areNotificationsAuthorized()) return;
      await service.showReauthRequired();
      await prefs.setString(prefsKey, accountId);
    } catch (_) {
      // Plugin may be unavailable in tests or before initialization.
    }
  }

  static Future<void> clear({
    required NotificationService service,
    required SharedPreferences prefs,
  }) async {
    await prefs.remove(prefsKey);
    await service.cancelReauthRequired();
  }
}
