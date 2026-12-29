import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tududi_api/tududi_api.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/deeplink/copy_doot_link.dart';
import '../../core/deeplink/doot_link.dart';
import '../../core/feedback/completion_sound.dart';
import '../../core/edit_history/edit_commands.dart';
import '../../core/edit_history/edit_history.dart';
import '../../core/edit_history/edit_overlay.dart';
import '../../core/format/friendly_date.dart';
import '../../core/offline/offline_write_coordinator.dart';
import '../../core/widgets/doot_error_pane.dart';
import '../../core/widgets/shell_list_padding.dart';
import 'recurrence_picker.dart';
import 'tag_picker.dart';
import 'task_actions.dart';
import 'task_providers.dart';
import 'task_status_display.dart';

class TaskDetailPage extends ConsumerStatefulWidget {
  const TaskDetailPage({super.key, required this.uid});

  final String uid;

  @override
  ConsumerState<TaskDetailPage> createState() => _TaskDetailPageState();
}

class _TaskDetailPageState extends ConsumerState<TaskDetailPage> {
  final _nameController = TextEditingController();
  final _noteController = TextEditingController();
  bool _initialized = false;
  bool _saving = false;

  /// Local switch value so the Completed toggle flips before the network returns.
  bool? _completedOverride;

  @override
  void dispose() {
    _nameController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  static const _statusChoices = [
    TaskStatus.notStarted,
    TaskStatus.inProgress,
    TaskStatus.waiting,
    TaskStatus.planned,
    TaskStatus.done,
    TaskStatus.archived,
    TaskStatus.cancelled,
  ];

  void _invalidateTaskLists() {
    invalidateAllTaskLists(ref, detailUid: widget.uid);
  }

  Future<void> _save(TududiTask task) async {
    setState(() => _saving = true);
    try {
      final result = await ref.read(offlineWriteCoordinatorProvider).updateTask(
        widget.uid,
        {
          'name': _nameController.text.trim(),
          'note': _noteController.text.trim(),
          'status': task.status,
          'priority': task.priority,
          if (task.projectId != null) 'project_id': task.projectId,
          if (task.projectUid != null) 'project_uid': task.projectUid,
        },
        current: task,
      );
      ref
          .read(editHistoryProvider.notifier)
          .push(TaskUpdateCommand(before: task, after: result.value));
      _invalidateTaskLists();
      if (mounted) {
        final offlineMsg = offlineQueuedMessage(result);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(offlineMsg ?? 'Saved')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggleDone(TududiTask task, bool done) async {
    if (done) playCompletionSound();
    final before = task.uid == widget.uid
        ? task
        : task.copyWith(uid: widget.uid);
    final overlay = ref.read(editOverlayProvider.notifier);
    final restoreStatus = done ? null : overlay.consumeOpenStatus(widget.uid);
    if (done) overlay.rememberOpenStatus(widget.uid, before.status);
    final optimistic = before.copyWith(
      status: done ? TaskStatus.done : (restoreStatus ?? TaskStatus.notStarted),
    );
    // Flip the switch and Status row immediately — don't wait on the network.
    setState(() => _completedOverride = done);
    overlay.setTask(widget.uid, optimistic);

    try {
      final result = await ref
          .read(offlineWriteCoordinatorProvider)
          .completeTask(
            widget.uid,
            done: done,
            current: before,
            restoreStatus: restoreStatus,
          );
      var after = result.value.uid == widget.uid
          ? result.value
          : result.value.copyWith(uid: widget.uid);

      // Recurring templates: tududi logs the completion then advances the same
      // task to the next due date with status back to not-started.
      if (done && !after.isDone) {
        if (mounted) {
          setState(() => _completedOverride = false);
          showTaskCompleteSnackBar(
            context,
            requestedDone: done,
            after: after,
            result: result,
          );
        }
        ref
            .read(editHistoryProvider.notifier)
            .push(TaskUpdateCommand(before: before, after: after));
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
          .push(TaskUpdateCommand(before: before, after: after));
      if (mounted) {
        setState(() => _completedOverride = after.isDone);
        showTaskCompleteSnackBar(
          context,
          requestedDone: done,
          after: after,
          result: result,
        );
      }
    } catch (e) {
      ref.read(editOverlayProvider.notifier).setTask(widget.uid, before);
      if (mounted) {
        setState(() => _completedOverride = before.isDone);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      _invalidateTaskLists();
    }
  }

  Future<void> _patch(
    TududiTask task,
    Map<String, dynamic> body, {
    String? successMessage,
  }) async {
    setState(() => _saving = true);
    try {
      await patchTaskFields(
        context,
        ref,
        task,
        body: {
          'name': _nameController.text.trim(),
          'note': _noteController.text.trim(),
          ...body,
        },
        successMessage: successMessage,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickRecurrence(TududiTask task) async {
    final draft = await showRecurrencePicker(context, task: task);
    if (draft == null || !mounted) return;
    final label = draft.previewLabel;
    final time = draft.dueTime;
    final success = !draft.isActive
        ? 'Does not repeat'
        : (time != null && time.isNotEmpty)
        ? 'Repeats: $label · $time'
        : 'Repeats: $label';
    await _patch(task, draft.toPatchBody(), successMessage: success);
  }

  Future<void> _pickStatus(TududiTask task) async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Text(
                  'Status',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              for (final status in _statusChoices)
                ListTile(
                  title: Text(TaskStatus.label(status)),
                  trailing: status == task.status
                      ? const Icon(Symbols.check)
                      : null,
                  onTap: () => Navigator.of(context).pop(status),
                ),
            ],
          ),
        );
      },
    );
    if (selected != null && mounted) {
      if (selected == TaskStatus.done && !task.isDone) {
        playCompletionSound();
      }
      await _patch(task, {'status': selected});
    }
  }

  Future<void> _pickDue(TududiTask task) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Text(
                  'Due',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ListTile(
                leading: const Icon(Symbols.today),
                title: const Text('Today'),
                onTap: () => Navigator.of(context).pop('today'),
              ),
              ListTile(
                leading: const Icon(Symbols.event),
                title: const Text('Tomorrow'),
                onTap: () => Navigator.of(context).pop('tomorrow'),
              ),
              ListTile(
                leading: const Icon(Symbols.calendar_month),
                title: const Text('Pick date…'),
                onTap: () => Navigator.of(context).pop('pick'),
              ),
              ListTile(
                leading: const Icon(Symbols.schedule),
                title: const Text('Set time…'),
                onTap: () => Navigator.of(context).pop('time'),
              ),
              if (task.dueTime != null && task.dueTime!.isNotEmpty)
                ListTile(
                  leading: const Icon(Symbols.timer_off),
                  title: const Text('Clear time'),
                  onTap: () => Navigator.of(context).pop('clear_time'),
                ),
              ListTile(
                leading: const Icon(Symbols.beach_access),
                title: const Text('Clear due'),
                onTap: () => Navigator.of(context).pop('clear'),
              ),
            ],
          ),
        );
      },
    );
    if (selected == null || !mounted) return;

    switch (selected) {
      case 'today':
        await _patch(task, {
          'due_date': todayYmd(),
        }, successMessage: 'Due today');
      case 'tomorrow':
        await _patch(task, {
          'due_date': tomorrowYmd(),
        }, successMessage: 'Due tomorrow');
      case 'clear':
        await _patch(task, {
          'due_date': null,
          'due_time': null,
        }, successMessage: 'Due date cleared');
      case 'clear_time':
        await _patch(task, {
          'due_time': null,
        }, successMessage: 'Due time cleared');
      case 'time':
        final initial = _parseDueTime(task.dueTime) ?? TimeOfDay.now();
        final picked = await showTimePicker(
          context: context,
          initialTime: initial,
        );
        if (picked != null && mounted) {
          final time = formatTimeHm(picked);
          final body = <String, dynamic>{
            'due_time': time,
            if (task.dueDate == null || task.dueDate!.isEmpty)
              'due_date': todayYmd(),
          };
          await _patch(task, body, successMessage: 'Due time $time');
        }
      case 'pick':
        final now = DateTime.now();
        final initial = _parseDue(task.dueDate) ?? now;
        final picked = await showDatePicker(
          context: context,
          initialDate: initial,
          firstDate: DateTime(now.year - 1),
          lastDate: DateTime(now.year + 5),
        );
        if (picked != null && mounted) {
          await _patch(task, {
            'due_date': formatDateYmd(picked),
          }, successMessage: 'Due ${formatDateYmd(picked)}');
        }
    }
  }

  DateTime? _parseDue(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  TimeOfDay? _parseDueTime(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final parts = raw.split(':');
    if (parts.isEmpty) return null;
    final hour = int.tryParse(parts[0]);
    if (hour == null) return null;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return TimeOfDay(hour: hour.clamp(0, 23), minute: minute.clamp(0, 59));
  }

  Future<void> _pickPriority(TududiTask task) async {
    final selected = await showPriorityPicker(context, current: task.priority);
    if (selected != null && mounted) {
      await _patch(task, {
        'priority': selected,
      }, successMessage: 'Priority: ${priorityLabel(selected)}');
    }
  }

  Future<void> _pickProject(TududiTask task) async {
    final projects = await ref.read(projectsProvider.future);
    if (!mounted) return;
    final selected = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Text(
                  'Project',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ListTile(
                title: const Text('Inbox (no project)'),
                trailing: task.projectId == null && task.projectUid == null
                    ? const Icon(Symbols.check)
                    : null,
                onTap: () => Navigator.of(context).pop('inbox'),
              ),
              for (final project in projects)
                ListTile(
                  title: Text(project.name),
                  trailing:
                      (project.uid != null && project.uid == task.projectUid) ||
                          project.id == task.projectId
                      ? const Icon(Symbols.check)
                      : null,
                  onTap: () => Navigator.of(context).pop(project),
                ),
            ],
          ),
        );
      },
    );
    if (selected == null || !mounted) return;

    if (selected == 'inbox') {
      await _patch(task, {
        'project_id': null,
        'project_uid': null,
        'project_name': null,
      }, successMessage: 'Moved to Inbox');
      return;
    }

    if (selected is TududiProject) {
      await _patch(task, {
        'project_id': selected.id,
        if (selected.uid != null) 'project_uid': selected.uid,
        'project_name': selected.name,
      }, successMessage: 'Moved to ${selected.name}');
    }
  }

  Future<void> _pickArea(TududiTask task) async {
    final areas = await ref.read(areasProvider.future);
    if (!mounted) return;
    final selected = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Text(
                  'Area',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ListTile(
                title: const Text('None'),
                trailing: task.areaId == null && task.areaUid == null
                    ? const Icon(Symbols.check)
                    : null,
                onTap: () => Navigator.of(context).pop('none'),
              ),
              for (final area in areas)
                ListTile(
                  title: Text(area.name),
                  trailing:
                      (area.uid != null && area.uid == task.areaUid) ||
                          area.id == task.areaId
                      ? const Icon(Symbols.check)
                      : null,
                  onTap: () => Navigator.of(context).pop(area),
                ),
            ],
          ),
        );
      },
    );
    if (selected == null || !mounted) return;
    if (selected == 'none') {
      await _patch(task, {
        'area_id': null,
        'area_uid': null,
      }, successMessage: 'Area cleared');
      return;
    }
    if (selected is TududiArea) {
      await _patch(task, {
        'area_id': selected.id,
        if (selected.uid != null) 'area_uid': selected.uid,
      }, successMessage: 'Area set');
    }
  }

  Future<void> _pickGoal(TududiTask task) async {
    List<TududiGoal> goals;
    try {
      goals = await ref.read(goalsProvider.future);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Could not load goals')));
      return;
    }
    if (!mounted) return;
    final selected = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Text(
                  'Goal',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ListTile(
                title: const Text('None'),
                trailing: task.goalUid == null
                    ? const Icon(Symbols.check)
                    : null,
                onTap: () => Navigator.of(context).pop('none'),
              ),
              for (final goal in goals)
                ListTile(
                  title: Text(goal.title),
                  trailing: goal.uid != null && goal.uid == task.goalUid
                      ? const Icon(Symbols.check)
                      : null,
                  onTap: () => Navigator.of(context).pop(goal),
                ),
            ],
          ),
        );
      },
    );
    if (selected == null || !mounted) return;
    if (selected == 'none') {
      await _patch(task, {'goal_uid': null}, successMessage: 'Goal cleared');
      return;
    }
    if (selected is TududiGoal && selected.uid != null) {
      await _patch(task, {
        'goal_uid': selected.uid,
      }, successMessage: 'Goal linked');
    }
  }

  Future<void> _delete(TududiTask task) async {
    await deleteTaskWithConfirm(
      context,
      ref,
      task,
      onDeleted: () {
        if (mounted) context.pop();
      },
    );
  }

  String _areaLabel(TududiTask task) {
    if (task.areaId == null && task.areaUid == null) return 'None';
    final areas = ref.read(areasProvider).asData?.value;
    if (areas != null) {
      for (final a in areas) {
        if ((task.areaUid != null && a.uid == task.areaUid) ||
            a.id == task.areaId) {
          return a.name;
        }
      }
    }
    return task.areaUid ?? 'Area';
  }

  String _goalLabel(TududiTask task) {
    if (task.goalUid == null || task.goalUid!.isEmpty) return 'None';
    final goals = ref.read(goalsProvider).asData?.value;
    if (goals != null) {
      for (final g in goals) {
        if (g.uid == task.goalUid) return g.title;
      }
    }
    return 'Linked';
  }

  String _dueSubtitle(TududiTask task) {
    if (task.dueDate == null || task.dueDate!.isEmpty) {
      if (task.dueTime != null && task.dueTime!.isNotEmpty) {
        return task.dueTime!;
      }
      return 'None';
    }
    final due = formatFriendlyDate(task.dueDate);
    if (task.dueTime != null && task.dueTime!.isNotEmpty) {
      return '$due · ${task.dueTime}';
    }
    return due;
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(taskDetailProvider(widget.uid));
    final overlay = ref.watch(editOverlayProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Task'),
        actions: [
          CopyDootLinkButton(kind: DootLinkKind.task, uid: widget.uid),
          async.maybeWhen(
            data: (task) => PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'delete') {
                  _delete(overlayTaskOr(widget.uid, task, overlay) ?? task);
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
            orElse: () => const SizedBox.shrink(),
          ),
          async.maybeWhen(
            data: (task) => IconButton(
              tooltip: 'Save',
              onPressed: _saving ? null : () => _save(task),
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Symbols.check),
            ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: async.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => DootErrorPane(
          message: friendlyErrorMessage(e),
          onRetry: () => ref.invalidate(taskDetailProvider(widget.uid)),
        ),
        data: (rawTask) {
          final task = overlayTaskOr(widget.uid, rawTask, overlay) ?? rawTask;
          if (!_initialized) {
            _nameController.text = task.displayName;
            _noteController.text = task.note ?? '';
            _initialized = true;
          }
          return ListView(
            padding: shellListPadding(
              context,
              top: 16,
            ).copyWith(left: 16, right: 16),
            children: [
              TextField(
                controller: _nameController,
                minLines: 1,
                maxLines: 4,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.done,
                style: Theme.of(context).textTheme.titleLarge,
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  hintText: 'Task name',
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Completed'),
                value: _completedOverride ?? task.isDone,
                onChanged: _saving ? null : (value) => _toggleDone(task, value),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Status'),
                subtitle: Text(
                  TaskStatus.label(
                    (_completedOverride ?? task.isDone)
                        ? TaskStatus.done
                        : (_completedOverride == false
                              ? TaskStatus.notStarted
                              : task.status),
                  ),
                ),
                trailing: const Icon(Symbols.chevron_right),
                onTap: _saving ? null : () => _pickStatus(task),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Due'),
                subtitle: Text(_dueSubtitle(task)),
                trailing: const Icon(Symbols.chevron_right),
                onTap: _saving ? null : () => _pickDue(task),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Repeat'),
                subtitle: Text(recurrenceLabel(task) ?? 'Does not repeat'),
                trailing: const Icon(Symbols.chevron_right),
                onTap: _saving ? null : () => _pickRecurrence(task),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Priority'),
                subtitle: Text(priorityLabel(task.priority)),
                trailing: const Icon(Symbols.chevron_right),
                onTap: _saving ? null : () => _pickPriority(task),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Project'),
                subtitle: Text(
                  task.projectName?.isNotEmpty == true
                      ? task.projectName!
                      : 'Inbox',
                ),
                trailing: const Icon(Symbols.chevron_right),
                onTap: _saving ? null : () => _pickProject(task),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Area'),
                subtitle: Text(_areaLabel(task)),
                trailing: const Icon(Symbols.chevron_right),
                onTap: _saving ? null : () => _pickArea(task),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Goal'),
                subtitle: Text(_goalLabel(task)),
                trailing: const Icon(Symbols.chevron_right),
                onTap: _saving ? null : () => _pickGoal(task),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Defer until'),
                subtitle: Text(
                  task.deferUntil == null || task.deferUntil!.isEmpty
                      ? 'None'
                      : formatFriendlyDate(task.deferUntil),
                ),
                trailing: const Icon(Symbols.chevron_right),
                onTap: _saving ? null : () => _pickDefer(task),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Tags'),
                subtitle: Text(
                  task.tags.isEmpty
                      ? 'None'
                      : task.tags.map((t) => t.name).join(', '),
                ),
                trailing: const Icon(Symbols.chevron_right),
                onTap: _saving ? null : () => _pickTags(task),
              ),
              if (task.tags.isNotEmpty)
                Wrap(
                  spacing: 8,
                  children: task.tags
                      .map((t) => Chip(label: Text(t.name)))
                      .toList(),
                ),
              const SizedBox(height: 12),
              Text('Notes', style: Theme.of(context).textTheme.titleMedium),
              TextField(
                controller: _noteController,
                maxLines: 8,
                decoration: const InputDecoration(hintText: 'Add details…'),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Subtasks',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (!task.isSubtask)
                    TextButton.icon(
                      onPressed: _saving ? null : () => _addSubtask(task),
                      icon: const Icon(Symbols.add, size: 18),
                      label: const Text('Add'),
                    ),
                ],
              ),
              if (task.subtasks.isEmpty)
                Text(
                  'No subtasks',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ...task.subtasks.map(
                (s) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: IconButton(
                    icon: Icon(
                      s.isDone
                          ? Symbols.check_box
                          : Symbols.check_box_outline_blank,
                    ),
                    onPressed: _saving || s.uid == null
                        ? null
                        : () => _toggleSubtask(s),
                  ),
                  title: Text(s.displayName),
                  trailing: s.uid == null
                      ? null
                      : const Icon(Symbols.chevron_right),
                  onTap: s.uid == null
                      ? null
                      : () => context.push('/task/${s.uid}'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _pickTags(TududiTask task) async {
    final all = await ref.read(tagsProvider.future);
    if (!mounted) return;
    final names = await showTagPicker(
      context,
      selected: task.tags,
      allTags: all,
    );
    if (names == null || !mounted) return;
    await _patch(task, {
      'tags': names,
    }, successMessage: names.isEmpty ? 'Tags cleared' : 'Tags updated');
    ref.invalidate(tagsProvider);
  }

  Future<void> _pickDefer(TududiTask task) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Text(
                  'Defer until',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ListTile(
                leading: const Icon(Symbols.today),
                title: const Text('Tomorrow morning'),
                onTap: () => Navigator.of(context).pop('tomorrow'),
              ),
              ListTile(
                leading: const Icon(Symbols.calendar_month),
                title: const Text('Pick date…'),
                onTap: () => Navigator.of(context).pop('pick'),
              ),
              ListTile(
                leading: const Icon(Symbols.event_busy),
                title: const Text('Clear defer'),
                onTap: () => Navigator.of(context).pop('clear'),
              ),
            ],
          ),
        );
      },
    );
    if (selected == null || !mounted) return;
    switch (selected) {
      case 'clear':
        await _patch(task, {
          'defer_until': null,
        }, successMessage: 'Defer cleared');
      case 'tomorrow':
        final tomorrow = DateTime.now().add(const Duration(days: 1));
        final at = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9);
        await _patch(task, {
          'defer_until': at.toIso8601String(),
        }, successMessage: 'Deferred until tomorrow 9:00');
      case 'pick':
        final now = DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: now.add(const Duration(days: 1)),
          firstDate: now,
          lastDate: DateTime(now.year + 5),
        );
        if (picked == null || !mounted) return;
        final at = DateTime(picked.year, picked.month, picked.day, 9);
        await _patch(task, {
          'defer_until': at.toIso8601String(),
        }, successMessage: 'Deferred until ${formatDateYmd(picked)}');
    }
  }

  Future<void> _toggleSubtask(TududiTask subtask) async {
    final uid = subtask.uid;
    if (uid == null) return;
    final done = !subtask.isDone;
    if (done) playCompletionSound();
    final overlay = ref.read(editOverlayProvider.notifier);
    final restoreStatus = done ? null : overlay.consumeOpenStatus(uid);
    if (done) overlay.rememberOpenStatus(uid, subtask.status);
    try {
      await ref
          .read(offlineWriteCoordinatorProvider)
          .completeTask(
            uid,
            done: done,
            current: subtask,
            restoreStatus: restoreStatus,
          );
      ref.invalidate(taskDetailProvider(widget.uid));
      invalidateAllTaskLists(ref);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _addSubtask(TududiTask parent) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Add subtask'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Subtask name'),
            onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(controller.text.trim()),
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    try {
      await ref.read(offlineWriteCoordinatorProvider).createTask({
        'name': name,
        'parent_task_id': parent.id,
        if (parent.projectId != null) 'project_id': parent.projectId,
        if (parent.projectUid != null) 'project_uid': parent.projectUid,
      });
      ref.invalidate(taskDetailProvider(widget.uid));
      invalidateAllTaskLists(ref);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Subtask added')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }
}
