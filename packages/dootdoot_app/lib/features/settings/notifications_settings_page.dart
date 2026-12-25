import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pro_api/pro_api.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/notifications/notification_providers.dart';
import '../../core/sync/background_sync.dart';
import '../../core/widgets/shell_list_padding.dart';

class NotificationsSettingsPage extends ConsumerWidget {
  const NotificationsSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(notificationPreferencesProvider);
    final authorized = ref.watch(notificationAuthorizationProvider);
    final isPro = ref.watch(proControllerProvider);
    final service = ref.watch(notificationServiceProvider);

    final statusLabel = authorized.when(
      data: (ok) {
        if (!prefs.permissionAsked) return 'Not asked yet';
        return ok ? 'Allowed' : 'Denied in system settings';
      },
      loading: () => 'Checking…',
      error: (_, _) => 'Unknown',
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: ListView(
        padding: shellListPadding(context),
        children: [
          ListTile(
            title: const Text('Permission'),
            subtitle: Text(statusLabel),
            onTap: () async {
              await service.openSystemNotificationSettings();
              ref.invalidate(notificationAuthorizationProvider);
            },
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextButton(
                onPressed: () async {
                  await service.openSystemNotificationSettings();
                  ref.invalidate(notificationAuthorizationProvider);
                },
                child: const Text('System settings'),
              ),
            ),
          ),
          if (prefs.permissionAsked &&
              !(authorized.asData?.value ?? false)) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Notifications are off for DootDoot. Turn them on in system '
                'settings, then return here.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 8),
          ],
          const Divider(),
          SwitchListTile(
            title: const Text('Task due reminders'),
            subtitle: const Text(
              'Alert when a task is due. Actions: Done, Snooze, Tomorrow',
            ),
            value: prefs.taskDueEnabled,
            onChanged: (value) async {
              await prefs.setTaskDueEnabled(value);
              if (value) {
                await service.requestExactAlarmsPermission();
                await prefs.setExactAsked(true);
              }
              ref.invalidate(notificationPreferencesProvider);
              ref.invalidate(notificationScheduleProvider);
            },
          ),
          if (!kIsWeb && Platform.isAndroid && prefs.taskDueEnabled)
            FutureBuilder<bool>(
              future: service.canScheduleExactAlarms(),
              builder: (context, snapshot) {
                if (snapshot.data != false) return const SizedBox.shrink();
                return ListTile(
                  title: const Text('Allow exact reminder times'),
                  subtitle: const Text(
                    'Android needs Alarms & reminders access so due times '
                    'such as 12:00 AM can fire on time.',
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      await service.requestExactAlarmsPermission();
                      await prefs.setExactAsked(true);
                      ref.invalidate(notificationPreferencesProvider);
                      ref.invalidate(notificationScheduleProvider);
                    },
                    child: const Text('Allow'),
                  ),
                );
              },
            ),
          SwitchListTile(
            title: const Text('Today summary'),
            subtitle: Text(
              'Morning overview around ${prefs.digestHour.toString().padLeft(2, '0')}:00',
            ),
            value: prefs.dailyDigestEnabled,
            onChanged: (value) async {
              await prefs.setDailyDigestEnabled(value);
              ref.invalidate(notificationPreferencesProvider);
              ref.invalidate(notificationScheduleProvider);
            },
          ),
          ListTile(
            enabled: prefs.dailyDigestEnabled,
            title: const Text('Summary time'),
            subtitle: Text(
              TimeOfDay(hour: prefs.digestHour, minute: 0).format(context),
            ),
            onTap: !prefs.dailyDigestEnabled
                ? null
                : () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(hour: prefs.digestHour, minute: 0),
                    );
                    if (picked == null) return;
                    await prefs.setDigestHour(picked.hour);
                    ref.invalidate(notificationPreferencesProvider);
                    ref.invalidate(notificationScheduleProvider);
                  },
          ),
          const Divider(),
          SwitchListTile(
            title: const Text('Habit reminders'),
            subtitle: Text(
              isPro
                  ? 'Evening nudge for habits not done today'
                  : 'Pro enhancement — tap to unlock',
            ),
            secondary: isPro ? null : const ProBadge(),
            value: isPro && prefs.habitsEnabled,
            onChanged: (value) async {
              if (!isPro) {
                await showProUnlockSheet(context, ref);
                return;
              }
              await prefs.setHabitsEnabled(value);
              ref.invalidate(notificationPreferencesProvider);
              ref.invalidate(notificationScheduleProvider);
            },
          ),
          SwitchListTile(
            title: const Text('Goal deadlines'),
            subtitle: Text(
              isPro
                  ? 'Alert on a goal’s target date'
                  : 'Pro enhancement — tap to unlock',
            ),
            secondary: isPro ? null : const ProBadge(),
            value: isPro && prefs.goalsEnabled,
            onChanged: (value) async {
              if (!isPro) {
                await showProUnlockSheet(context, ref);
                return;
              }
              await prefs.setGoalsEnabled(value);
              ref.invalidate(notificationPreferencesProvider);
              ref.invalidate(notificationScheduleProvider);
            },
          ),
          const Divider(),
          ListTile(
            title: const Text('Background refresh'),
            subtitle: const Text(
              'DootDoot periodically refreshes your tududi data on this device '
              'so reminders stay current. Timing is controlled by the OS and '
              'needs network access to your tududi server.',
            ),
            isThreeLine: true,
          ),
          ListTile(
            leading: const Icon(Symbols.sync),
            title: const Text('Sync now'),
            onTap: () async {
              await BackgroundSync.run(
                notifications: ref.read(notificationServiceProvider),
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Refresh finished')),
                );
              }
            },
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Text(
              kIsWeb
                  ? 'Notification categories are managed in the browser.'
                  : Platform.isAndroid
                  ? 'On Android, these types also appear under system '
                        'App info → Notifications → Categories.'
                  : 'On iOS, system Settings controls notifications for the '
                        'whole app. Choose which kinds of alerts you want here.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
