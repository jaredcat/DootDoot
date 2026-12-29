import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tududi_api/tududi_api.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/deeplink/copy_doot_link.dart';
import '../../core/deeplink/doot_link.dart';
import '../../core/edit_history/edit_commands.dart';
import '../../core/edit_history/edit_history.dart';
import '../../core/edit_history/edit_overlay.dart';
import '../../core/offline/offline_write_coordinator.dart';
import '../../core/providers.dart';
import '../../core/widgets/doot_empty_state.dart';
import '../../core/widgets/doot_error_pane.dart';
import '../../core/widgets/quick_add_sheet.dart';
import '../../core/widgets/shell_list_padding.dart';
import '../tasks/task_actions.dart';
import '../tasks/task_providers.dart';
import '../tasks/task_tile.dart';
import 'area_edit_sheet.dart';

final areaDetailProvider =
    FutureProvider.family<(TududiArea, List<TududiTask>), String>((
      ref,
      uid,
    ) async {
      final client = await ref.watch(tududiClientProvider.future);
      if (client == null) {
        throw TududiApiException(message: 'Not signed in');
      }
      final areas = await client.listAreas();
      TududiArea? area;
      for (final a in areas) {
        if (a.uid == uid) {
          area = a;
          break;
        }
      }
      if (area == null) {
        throw TududiApiException(message: 'Area not found');
      }
      var tasks = await client.listTasks(areaUid: uid);
      if (tasks.isEmpty) {
        // Fallback if server ignores area_uid: filter client-side.
        final all = await client.listTasks();
        tasks = all.where((t) => t.areaUid == uid).toList();
      }
      return (area, tasks);
    });

class AreaDetailPage extends ConsumerWidget {
  const AreaDetailPage({super.key, required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(areaDetailProvider(uid));
    final overlay = ref.watch(editOverlayProvider);

    return async.when(
      skipLoadingOnReload: true,
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Area')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('Area')),
        body: DootErrorPane(
          message: friendlyErrorMessage(e),
          onRetry: () => ref.invalidate(areaDetailProvider(uid)),
        ),
      ),
      data: (data) {
        final area = data.$1;
        final tasks = mergeTaskOverlay(data.$2, overlay.tasks);
        return Scaffold(
          appBar: AppBar(
            title: Text(
              area.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              CopyDootLinkButton(kind: DootLinkKind.area, uid: uid),
              IconButton(
                tooltip: 'Edit area',
                icon: const Icon(Symbols.edit),
                onPressed: () => _edit(context, ref, area),
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                onSelected: (value) {
                  if (value == 'delete') _delete(context, ref, area);
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            tooltip: 'Add task',
            onPressed: () => showQuickAddSheet(context),
            child: const Icon(Symbols.add),
          ),
          body: RefreshIndicator(
            onRefresh: () async => ref.invalidate(areaDetailProvider(uid)),
            child: ListView(
              padding: shellListPadding(context, fab: true, top: 0),
              children: [
                if (area.description != null && area.description!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(area.description!),
                  ),
                const Divider(),
                if (tasks.isEmpty)
                  DootEmptyState(
                    icon: Symbols.check_circle,
                    title: 'No tasks in this area',
                    body: 'Add a task, then set this area on it.',
                    actionLabel: 'Add task',
                    onAction: () => showQuickAddSheet(context),
                  ),
                ...tasks.map(
                  (task) => TaskTile(
                    task: task,
                    onToggle: () async {
                      final taskUid = task.uid;
                      if (taskUid == null) return;
                      try {
                        final done = !task.isDone;
                        final result = await ref
                            .read(offlineWriteCoordinatorProvider)
                            .completeTask(taskUid, done: done, current: task);
                        final after = result.value.uid == taskUid
                            ? result.value
                            : result.value.copyWith(uid: taskUid);
                        ref
                            .read(editHistoryProvider.notifier)
                            .push(
                              TaskUpdateCommand(before: task, after: after),
                            );
                        if (context.mounted) {
                          showTaskCompleteSnackBar(
                            context,
                            requestedDone: done,
                            after: after,
                            result: result,
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(
                            context,
                          ).showSnackBar(SnackBar(content: Text(e.toString())));
                        }
                      } finally {
                        ref.invalidate(areaDetailProvider(uid));
                      }
                    },
                    onOpen: () {
                      final taskUid = task.uid;
                      if (taskUid != null) context.push('/task/$taskUid');
                    },
                    onDelete: () => deleteTaskWithConfirm(
                      context,
                      ref,
                      task,
                      onDeleted: () => ref.invalidate(areaDetailProvider(uid)),
                    ),
                    onDueToday: () async {
                      await pinTaskToToday(context, ref, task);
                      ref.invalidate(areaDetailProvider(uid));
                    },
                    onPickPriority: () => pickAndSetTaskPriority(
                      context,
                      ref,
                      task,
                      onDone: () => ref.invalidate(areaDetailProvider(uid)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    TududiArea area,
  ) async {
    final body = await showAreaEditSheet(context, existing: area);
    if (body == null || !context.mounted) return;
    try {
      final client = await ref.read(tududiClientProvider.future);
      if (client == null) throw TududiApiException(message: 'Not signed in');
      await client.updateArea(uid, body);
      ref.invalidate(areaDetailProvider(uid));
      ref.invalidate(areasProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Area saved')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    TududiArea area,
  ) async {
    final ok = await confirmDelete(
      context,
      title: 'Delete area?',
      body: area.name,
    );
    if (!ok || !context.mounted) return;
    try {
      final client = await ref.read(tududiClientProvider.future);
      if (client == null) throw TududiApiException(message: 'Not signed in');
      await client.deleteArea(uid);
      ref.invalidate(areasProvider);
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Area deleted')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }
}
