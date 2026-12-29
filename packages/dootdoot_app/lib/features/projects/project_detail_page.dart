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
import 'project_edit_sheet.dart';

final projectDetailProvider =
    FutureProvider.family<(TududiProject, List<TududiTask>), String>((
      ref,
      uid,
    ) async {
      final client = await ref.watch(tududiClientProvider.future);
      if (client == null) {
        throw TududiApiException(message: 'Not signed in');
      }
      final project = await client.getProject(uid);
      final tasks = await client.listTasks(projectUid: uid);
      return (project, tasks);
    });

class ProjectDetailPage extends ConsumerWidget {
  const ProjectDetailPage({super.key, required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(projectDetailProvider(uid));
    final overlay = ref.watch(editOverlayProvider);

    return async.when(
      skipLoadingOnReload: true,
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Project')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('Project')),
        body: DootErrorPane(
          message: friendlyErrorMessage(e),
          onRetry: () => ref.invalidate(projectDetailProvider(uid)),
        ),
      ),
      data: (data) {
        final project = data.$1;
        final tasks = mergeTaskOverlay(data.$2, overlay.tasks);
        final stateLabel = ProjectState.label(project.state);
        return Scaffold(
          appBar: AppBar(
            title: Text(
              project.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              CopyDootLinkButton(kind: DootLinkKind.project, uid: uid),
              IconButton(
                tooltip: 'Edit project',
                icon: const Icon(Symbols.edit),
                onPressed: () => _edit(context, ref, project),
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                onSelected: (value) {
                  if (value == 'delete') _delete(context, ref, project);
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            tooltip: 'Add task',
            onPressed: () => showQuickAddSheet(
              context,
              projectId: project.id,
              projectUid: project.uid,
              projectName: project.name,
            ),
            child: const Icon(Symbols.add),
          ),
          body: RefreshIndicator(
            onRefresh: () async => ref.invalidate(projectDetailProvider(uid)),
            child: ListView(
              padding: shellListPadding(context, fab: true, top: 0),
              children: [
                if (stateLabel.isNotEmpty)
                  ListTile(
                    leading: const Icon(Symbols.flag),
                    title: Text(stateLabel),
                  ),
                if (project.description != null &&
                    project.description!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(project.description!),
                  ),
                const Divider(),
                if (tasks.isEmpty)
                  DootEmptyState(
                    icon: Symbols.check_circle,
                    title: 'No tasks in this project',
                    body: 'Add a task to start this project.',
                    actionLabel: 'Add task',
                    onAction: () => showQuickAddSheet(
                      context,
                      projectId: project.id,
                      projectUid: project.uid,
                      projectName: project.name,
                    ),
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
                        ref.invalidate(projectDetailProvider(uid));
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
                      onDeleted: () =>
                          ref.invalidate(projectDetailProvider(uid)),
                    ),
                    onDueToday: () async {
                      await pinTaskToToday(context, ref, task);
                      ref.invalidate(projectDetailProvider(uid));
                    },
                    onPickPriority: () => pickAndSetTaskPriority(
                      context,
                      ref,
                      task,
                      onDone: () => ref.invalidate(projectDetailProvider(uid)),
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
    TududiProject project,
  ) async {
    final body = await showProjectEditSheet(context, ref, existing: project);
    if (body == null || !context.mounted) return;
    try {
      final client = await ref.read(tududiClientProvider.future);
      if (client == null) throw TududiApiException(message: 'Not signed in');
      await client.updateProject(uid, body);
      ref.invalidate(projectDetailProvider(uid));
      ref.invalidate(projectsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Project saved')));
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
    TududiProject project,
  ) async {
    final ok = await confirmDelete(
      context,
      title: 'Delete project?',
      body: project.name,
    );
    if (!ok || !context.mounted) return;
    try {
      final client = await ref.read(tududiClientProvider.future);
      if (client == null) throw TududiApiException(message: 'Not signed in');
      await client.deleteProject(uid);
      ref.invalidate(projectsProvider);
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Project deleted')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }
}
