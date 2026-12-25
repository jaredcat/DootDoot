import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tududi_api/tududi_api.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/edit_history/edit_commands.dart';
import '../../core/edit_history/edit_history.dart';
import '../../core/edit_history/edit_overlay.dart';
import '../../core/offline/offline_write_coordinator.dart';
import '../../core/widgets/doot_empty_state.dart';
import '../../core/widgets/doot_error_pane.dart';
import '../../core/widgets/quick_add_sheet.dart';
import '../../core/widgets/shell_list_padding.dart';
import 'task_actions.dart';
import 'task_list_organize.dart';
import 'task_providers.dart';
import 'task_tile.dart';
import 'today_section_prefs.dart';
import 'upcoming_sort_prefs.dart';

export 'task_providers.dart' show TaskListFilter;

/// Persists Upcoming Active/Completed/All for the session.
final upcomingStatusFilterProvider =
    NotifierProvider<UpcomingStatusFilterNotifier, UpcomingStatusFilter>(
      UpcomingStatusFilterNotifier.new,
    );

class UpcomingStatusFilterNotifier extends Notifier<UpcomingStatusFilter> {
  @override
  UpcomingStatusFilter build() => UpcomingStatusFilter.active;

  void setFilter(UpcomingStatusFilter value) => state = value;
}

class TaskListView extends ConsumerWidget {
  const TaskListView({super.key, required this.filter});

  final TaskListFilter filter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(tasksProvider(filter));
    final overlay = ref.watch(editOverlayProvider);

    return async.when(
      skipLoadingOnReload: true,
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => DootErrorPane(
        message: friendlyErrorMessage(e),
        onRetry: () => ref.invalidate(tasksProvider(filter)),
      ),
      data: (rawTasks) {
        final tasks = mergeTaskOverlay(rawTasks, overlay.tasks);
        return switch (filter) {
          TaskListFilter.today => _TodayTaskList(
            tasks: tasks,
            onRefresh: () async {
              ref.invalidate(tasksProvider(filter));
            },
            onToggle: (task) => _toggle(context, ref, task),
            onDelete: (task) => deleteTaskWithConfirm(context, ref, task),
            onDueToday: (task) => pinTaskToToday(context, ref, task),
            onPickPriority: (task) =>
                pickAndSetTaskPriority(context, ref, task),
          ),
          TaskListFilter.upcoming => _UpcomingTaskList(
            tasks: tasks,
            onRefresh: () async {
              ref.invalidate(tasksProvider(filter));
            },
            onToggle: (task) => _toggle(context, ref, task),
            onDelete: (task) => deleteTaskWithConfirm(context, ref, task),
            onDueToday: (task) => pinTaskToToday(context, ref, task),
            onPickPriority: (task) =>
                pickAndSetTaskPriority(context, ref, task),
          ),
          _ => _FlatTaskList(
            tasks: tasks,
            emptyLabel: _emptyLabel(filter),
            emptyBody: _emptyBody(filter),
            onRefresh: () async {
              ref.invalidate(tasksProvider(filter));
            },
            onToggle: (task) => _toggle(context, ref, task),
            onDelete: (task) => deleteTaskWithConfirm(context, ref, task),
            onDueToday: (task) => pinTaskToToday(context, ref, task),
            onPickPriority: (task) =>
                pickAndSetTaskPriority(context, ref, task),
          ),
        };
      },
    );
  }

  String _emptyLabel(TaskListFilter filter) {
    return switch (filter) {
      TaskListFilter.today => 'Nothing for today',
      TaskListFilter.upcoming => 'No upcoming tasks',
      TaskListFilter.inbox => 'Inbox is clear',
      TaskListFilter.someday => 'No someday tasks',
      TaskListFilter.all => 'No tasks yet',
    };
  }

  String _emptyBody(TaskListFilter filter) {
    return switch (filter) {
      TaskListFilter.today => 'Add a task, or pin one to today.',
      TaskListFilter.upcoming => 'Tasks with a due date show up here.',
      TaskListFilter.inbox => 'New tasks without a project land in Inbox.',
      TaskListFilter.someday => 'Tasks without a due date can wait here.',
      TaskListFilter.all => 'Add a task to get started.',
    };
  }

  Future<void> _toggle(
    BuildContext context,
    WidgetRef ref,
    TududiTask task,
  ) async {
    final uid = task.uid;
    if (uid == null) return;
    final done = !task.isDone;
    final overlay = ref.read(editOverlayProvider.notifier);
    final restoreStatus = done ? null : overlay.consumeOpenStatus(uid);
    if (done) overlay.rememberOpenStatus(uid, task.status);
    final optimistic = task.copyWith(
      status: done ? TaskStatus.done : (restoreStatus ?? TaskStatus.notStarted),
    );
    overlay.setTask(uid, optimistic);
    try {
      final result = await ref
          .read(offlineWriteCoordinatorProvider)
          .completeTask(
            uid,
            done: done,
            current: task,
            restoreStatus: restoreStatus,
          );
      var after = result.value.uid == uid
          ? result.value
          : result.value.copyWith(uid: uid);
      if (done && !after.isDone) {
        // Recurring template advanced to the next occurrence.
        ref
            .read(editHistoryProvider.notifier)
            .push(TaskUpdateCommand(before: task, after: after));
        if (context.mounted) {
          showTaskCompleteSnackBar(
            context,
            requestedDone: done,
            after: after,
            result: result,
          );
        }
        return;
      }
      if (after.isDone != done) {
        after = after.copyWith(
          status: done
              ? TaskStatus.done
              : (restoreStatus ?? TaskStatus.notStarted),
        );
      }
      ref
          .read(editHistoryProvider.notifier)
          .push(TaskUpdateCommand(before: task, after: after));
      if (context.mounted) {
        showTaskCompleteSnackBar(
          context,
          requestedDone: done,
          after: after,
          result: result,
        );
      }
    } catch (e) {
      ref.read(editOverlayProvider.notifier).setTask(uid, task);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      ref.invalidate(tasksProvider(filter));
    }
  }
}

class _FlatTaskList extends StatelessWidget {
  const _FlatTaskList({
    required this.tasks,
    required this.emptyLabel,
    required this.emptyBody,
    required this.onRefresh,
    required this.onToggle,
    required this.onDelete,
    required this.onDueToday,
    required this.onPickPriority,
  });

  final List<TududiTask> tasks;
  final String emptyLabel;
  final String emptyBody;
  final Future<void> Function() onRefresh;
  final Future<void> Function(TududiTask task) onToggle;
  final Future<void> Function(TududiTask task) onDelete;
  final Future<void> Function(TududiTask task) onDueToday;
  final Future<void> Function(TududiTask task) onPickPriority;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) {
      return _EmptyRefreshList(
        label: emptyLabel,
        body: emptyBody,
        onRefresh: onRefresh,
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        padding: shellListPadding(context, fab: true),
        itemCount: tasks.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final task = tasks[index];
          return TaskTile(
            task: task,
            onToggle: () => onToggle(task),
            onOpen: () {
              final uid = task.uid;
              if (uid != null) context.push('/task/$uid');
            },
            onDelete: () => onDelete(task),
            onDueToday: () => onDueToday(task),
            onPickPriority: () => onPickPriority(task),
          );
        },
      ),
    );
  }
}

class _TodayTaskList extends ConsumerWidget {
  const _TodayTaskList({
    required this.tasks,
    required this.onRefresh,
    required this.onToggle,
    required this.onDelete,
    required this.onDueToday,
    required this.onPickPriority,
  });

  final List<TududiTask> tasks;
  final Future<void> Function() onRefresh;
  final Future<void> Function(TududiTask task) onToggle;
  final Future<void> Function(TududiTask task) onDelete;
  final Future<void> Function(TududiTask task) onDueToday;
  final Future<void> Function(TududiTask task) onPickPriority;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visibility = ref.watch(todaySectionVisibilityProvider);
    final sections = organizeTodaySections(tasks, visibility: visibility);
    if (sections.isEmpty) {
      return Column(
        children: [
          _TodayToolbar(),
          Expanded(
            child: _EmptyRefreshList(
              label: 'Nothing for today',
              body: 'Add a task, or pin one to today.',
              onRefresh: onRefresh,
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        _TodayToolbar(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: ListView(
              padding: shellListPadding(context, fab: true, top: 0),
              children: [
                for (final section in sections) ...[
                  _SectionHeader(
                    title: section.title,
                    count: section.tasks.length,
                  ),
                  ...section.tasks.map(
                    (task) => TaskTile(
                      task: task,
                      onToggle: () => onToggle(task),
                      onOpen: () {
                        final uid = task.uid;
                        if (uid != null) context.push('/task/$uid');
                      },
                      onDelete: () => onDelete(task),
                      onDueToday: () => onDueToday(task),
                      onPickPriority: () => onPickPriority(task),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TodayToolbar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton.icon(
        onPressed: () => context.push('/more/settings/today'),
        icon: const Icon(Symbols.tune, size: 18),
        label: const Text('Sections'),
      ),
    );
  }
}

class _UpcomingTaskList extends ConsumerWidget {
  const _UpcomingTaskList({
    required this.tasks,
    required this.onRefresh,
    required this.onToggle,
    required this.onDelete,
    required this.onDueToday,
    required this.onPickPriority,
  });

  final List<TududiTask> tasks;
  final Future<void> Function() onRefresh;
  final Future<void> Function(TududiTask task) onToggle;
  final Future<void> Function(TududiTask task) onDelete;
  final Future<void> Function(TududiTask task) onDueToday;
  final Future<void> Function(TududiTask task) onPickPriority;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusFilter = ref.watch(upcomingStatusFilterProvider);
    final sort = ref.watch(upcomingSortProvider);
    final sections = organizeUpcomingSections(
      tasks,
      statusFilter: statusFilter,
      sort: sort,
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final value in UpcomingStatusFilter.values) ...[
                        ChoiceChip(
                          label: Text(value.label),
                          selected: statusFilter == value,
                          showCheckmark: false,
                          onSelected: (_) {
                            ref
                                .read(upcomingStatusFilterProvider.notifier)
                                .setFilter(value);
                          },
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ),
              PopupMenuButton<_UpcomingSortAction>(
                tooltip: 'Sort',
                icon: const Icon(Symbols.sort),
                onSelected: (action) async {
                  final notifier = ref.read(upcomingSortProvider.notifier);
                  switch (action) {
                    case _UpcomingSortAction.priority:
                      await notifier.update(
                        sort.copyWith(field: UpcomingSortField.priority),
                      );
                    case _UpcomingSortAction.dueDate:
                      await notifier.update(
                        sort.copyWith(field: UpcomingSortField.dueDate),
                      );
                    case _UpcomingSortAction.name:
                      await notifier.update(
                        sort.copyWith(field: UpcomingSortField.name),
                      );
                    case _UpcomingSortAction.toggleDirection:
                      await notifier.update(
                        sort.copyWith(ascending: !sort.ascending),
                      );
                  }
                },
                itemBuilder: (context) => [
                  for (final field in UpcomingSortField.values)
                    CheckedPopupMenuItem(
                      value: switch (field) {
                        UpcomingSortField.priority =>
                          _UpcomingSortAction.priority,
                        UpcomingSortField.dueDate =>
                          _UpcomingSortAction.dueDate,
                        UpcomingSortField.name => _UpcomingSortAction.name,
                      },
                      checked: sort.field == field,
                      child: Text(field.label),
                    ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: _UpcomingSortAction.toggleDirection,
                    child: Text(sort.ascending ? 'Ascending' : 'Descending'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: sections.isEmpty
              ? _EmptyRefreshList(
                  label: switch (statusFilter) {
                    UpcomingStatusFilter.active => 'No upcoming tasks',
                    UpcomingStatusFilter.completed =>
                      'No completed tasks this week',
                    UpcomingStatusFilter.all => 'No upcoming tasks',
                  },
                  body: switch (statusFilter) {
                    UpcomingStatusFilter.completed =>
                      'Completed tasks from this week appear here.',
                    _ => 'Tasks with a due date show up here.',
                  },
                  showAdd: statusFilter != UpcomingStatusFilter.completed,
                  onRefresh: onRefresh,
                )
              : RefreshIndicator(
                  onRefresh: onRefresh,
                  child: ListView(
                    padding: shellListPadding(context, fab: true, top: 0),
                    children: [
                      for (final section in sections) ...[
                        _SectionHeader(
                          title: section.title,
                          count: section.tasks.length,
                        ),
                        ...section.tasks.map(
                          (task) => TaskTile(
                            task: task,
                            onToggle: () => onToggle(task),
                            onOpen: () {
                              final uid = task.uid;
                              if (uid != null) context.push('/task/$uid');
                            },
                            onDelete: () => onDelete(task),
                            onDueToday: () => onDueToday(task),
                            onPickPriority: () => onPickPriority(task),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

enum _UpcomingSortAction { priority, dueDate, name, toggleDirection }

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Row(
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$count',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyRefreshList extends StatelessWidget {
  const _EmptyRefreshList({
    required this.label,
    required this.onRefresh,
    this.body,
    this.showAdd = true,
  });

  final String label;
  final String? body;
  final bool showAdd;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return DootEmptyRefresh(
      onRefresh: onRefresh,
      child: DootEmptyState(
        icon: Symbols.check_circle,
        title: label,
        body: body,
        actionLabel: showAdd ? 'Add task' : null,
        onAction: showAdd ? () => showQuickAddSheet(context) : null,
      ),
    );
  }
}
