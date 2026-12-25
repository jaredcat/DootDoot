import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tududi_api/tududi_api.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/format/friendly_date.dart';
import '../../core/providers.dart';
import '../../core/widgets/doot_empty_state.dart';
import '../../core/widgets/doot_error_pane.dart';
import '../../core/widgets/shell_list_padding.dart';
import '../tasks/task_providers.dart';
import 'search_criteria.dart';
import 'views_page.dart';

/// Matches tududi web search: wait for a typing pause before hitting the API.
const searchDebounce = Duration(milliseconds: 300);

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({
    super.key,
    this.initial,
    this.viewUid,
    this.viewName,
    this.isPinned = false,
    this.onPinChanged,
  });

  final SearchCriteria? initial;
  final String? viewUid;
  final String? viewName;
  final bool isPinned;
  final VoidCallback? onPinChanged;

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  late final TextEditingController _controller;
  late SearchCriteria _criteria;
  bool _busy = false;
  Map<String, dynamic>? _rawResult;
  Map<String, dynamic>? _result;
  String? _error;
  bool _offline = false;
  Timer? _debounce;
  int _searchToken = 0;
  String _lastFieldText = '';
  String? _lastServerKey;

  @override
  void initState() {
    super.initState();
    _criteria = widget.initial ?? const SearchCriteria();
    _controller = TextEditingController(text: _criteria.query);
    _lastFieldText = _controller.text;
    _controller.addListener(_onQueryChanged);
    if (_criteria.query.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _runSearch();
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.removeListener(_onQueryChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged() {
    final text = _controller.text;
    if (text == _lastFieldText) return;
    _lastFieldText = text;
    _scheduleSearch();
  }

  void _scheduleSearch({bool immediate = false}) {
    _debounce?.cancel();
    final query = _controller.text.trim();
    if (query.isEmpty) {
      _searchToken++;
      setState(() {
        _busy = false;
        _error = null;
        _offline = false;
        _rawResult = null;
        _result = null;
        _lastServerKey = null;
        _criteria = _criteria.copyWith(query: '');
      });
      return;
    }
    if (immediate) {
      _runSearch();
      return;
    }
    _debounce = Timer(searchDebounce, _runSearch);
  }

  String _serverKey(String query) {
    return [
      query,
      _criteria.priority ?? '',
      _criteria.due ?? '',
      _criteria.tag ?? '',
    ].join('\u0001');
  }

  void _applyLocalFilters() {
    final raw = _rawResult;
    if (raw == null) return;
    setState(() {
      _result = filterSearchResult(raw, _criteria);
    });
  }

  Future<void> _runSearch() async {
    final query = _controller.text.trim();
    if (query.isEmpty) {
      _scheduleSearch();
      return;
    }
    final key = _serverKey(query);
    if (key == _lastServerKey && _rawResult != null && !_busy) {
      _criteria = _criteria.copyWith(query: query);
      _applyLocalFilters();
      return;
    }
    final token = ++_searchToken;
    setState(() {
      _busy = true;
      _error = null;
      _criteria = _criteria.copyWith(query: query);
    });
    try {
      final client = await ref.read(tududiClientProvider.future);
      if (!mounted || token != _searchToken) return;
      if (client == null) {
        setState(() => _error = 'Not signed in');
        return;
      }
      Map<String, dynamic> raw;
      var offline = false;
      try {
        raw = await client.search(
          query,
          priority: _criteria.priority,
          due: _criteria.due,
          tags: _criteria.tag == null ? null : [_criteria.tag!],
        );
      } on TududiApiException catch (e) {
        if (e.isRateLimited || !e.isTransportFailure) rethrow;
        raw = await _offlineFallback(query);
        offline = true;
      }
      if (!mounted || token != _searchToken) return;
      final filtered = filterSearchResult(raw, _criteria);
      setState(() {
        _rawResult = raw;
        _result = filtered;
        _offline = filtered['offline'] == true || offline;
        _lastServerKey = key;
      });
    } catch (e) {
      if (!mounted || token != _searchToken) return;
      setState(() => _error = friendlyErrorMessage(e));
    } finally {
      if (mounted && token == _searchToken) setState(() => _busy = false);
    }
  }

  Future<Map<String, dynamic>> _offlineFallback(String query) async {
    List<TududiTask> tasks = const [];
    List<TududiProject> projects = const [];
    List<TududiNote> notes = const [];
    try {
      tasks = await ref.read(tasksProvider(TaskListFilter.all).future);
    } catch (_) {}
    try {
      projects = await ref.read(projectsProvider.future);
    } catch (_) {}
    try {
      notes = await ref.read(notesProvider.future);
    } catch (_) {}
    if (tasks.isEmpty && projects.isEmpty && notes.isEmpty) {
      throw TududiApiException(
        message: 'Search unavailable offline (no cached data)',
      );
    }
    return offlineSearchResult(
      criteria: _criteria.copyWith(query: query),
      tasks: tasks,
      projects: projects,
      notes: notes,
    );
  }

  Future<void> _saveAsView() async {
    final nameController = TextEditingController(
      text: _controller.text.trim().isEmpty
          ? 'Saved search'
          : _controller.text.trim(),
    );
    final name = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Save as View'),
          content: TextField(
            controller: nameController,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'View name'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, nameController.text.trim()),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    nameController.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    try {
      final client = await ref.read(tududiClientProvider.future);
      if (client == null) throw TududiApiException(message: 'Not signed in');
      final created = await client.createView(
        _criteria.copyWith(query: _controller.text).toViewBody(name),
      );
      if (!mounted) return;
      ref.invalidate(viewsProvider);
      final messenger = ScaffoldMessenger.of(context);
      messenger.showSnackBar(
        SnackBar(content: Text('Saved view “${created.name}”')),
      );
      final uid = created.uid;
      if (uid != null && mounted) context.push('/more/views/$uid');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  String _priorityChipLabel(String? value) {
    return switch (value) {
      'high' => 'High',
      'medium' => 'Medium',
      'low' => 'Low',
      _ => value ?? 'Priority',
    };
  }

  String _dueChipLabel(String? value) {
    return switch (value) {
      'today' => 'Today',
      'this_week' => 'This week',
      'overdue' => 'Overdue',
      'no_due_date' => 'No due date',
      _ => value ?? 'Due',
    };
  }

  @override
  Widget build(BuildContext context) {
    final tasks = (_result?['tasks'] as List?) ?? const [];
    final projects = (_result?['projects'] as List?) ?? const [];
    final notes = (_result?['notes'] as List?) ?? const [];

    final viewingSaved = widget.viewUid != null;

    return Scaffold(
      appBar: AppBar(
        title: viewingSaved
            ? Text(
                widget.viewName ?? 'View',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              )
            : TextField(
                controller: _controller,
                autofocus: widget.initial == null,
                textAlignVertical: TextAlignVertical.center,
                decoration: InputDecoration(
                  hintText: 'Search tududi',
                  border: InputBorder.none,
                  filled: false,
                  isDense: true,
                  suffixIcon: _busy
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : null,
                ),
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _scheduleSearch(immediate: true),
              ),
        actions: [
          if (viewingSaved)
            IconButton(
              tooltip: widget.isPinned ? 'Unpin' : 'Pin',
              icon: Icon(widget.isPinned ? Symbols.star : Symbols.star_outline),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  final client = await ref.read(tududiClientProvider.future);
                  if (client == null) return;
                  await client.updateView(widget.viewUid!, {
                    'is_pinned': !widget.isPinned,
                  });
                  widget.onPinChanged?.call();
                } catch (e) {
                  messenger.showSnackBar(
                    SnackBar(content: Text(friendlyErrorMessage(e))),
                  );
                }
              },
            ),
          if (!viewingSaved) ...[
            IconButton(
              tooltip: 'Views',
              onPressed: () => context.push('/more/views'),
              icon: const Icon(Symbols.bookmark),
            ),
            IconButton(
              tooltip: 'Save as View',
              onPressed: _busy ? null : _saveAsView,
              icon: const Icon(Symbols.bookmark_add),
            ),
          ],
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilterChip(
                  label: const Text('Tasks'),
                  selected: _criteria.includeTasks,
                  onSelected: (v) {
                    setState(() {
                      _criteria = _criteria.copyWith(includeTasks: v);
                    });
                    _applyLocalFilters();
                  },
                ),
                FilterChip(
                  label: const Text('Projects'),
                  selected: _criteria.includeProjects,
                  onSelected: (v) {
                    setState(() {
                      _criteria = _criteria.copyWith(includeProjects: v);
                    });
                    _applyLocalFilters();
                  },
                ),
                FilterChip(
                  label: const Text('Notes'),
                  selected: _criteria.includeNotes,
                  onSelected: (v) {
                    setState(() {
                      _criteria = _criteria.copyWith(includeNotes: v);
                    });
                    _applyLocalFilters();
                  },
                ),
                ActionChip(
                  label: Text(
                    _criteria.priority == null
                        ? 'Priority'
                        : 'Priority: ${_priorityChipLabel(_criteria.priority)}',
                  ),
                  onPressed: () async {
                    final v = await _pickOption(
                      title: 'Priority',
                      options: const {
                        'Any': null,
                        'High': 'high',
                        'Medium': 'medium',
                        'Low': 'low',
                      },
                    );
                    if (v == null && !mounted) return;
                    setState(() {
                      _criteria = v == '__clear__'
                          ? _criteria.copyWith(clearPriority: true)
                          : _criteria.copyWith(priority: v);
                    });
                    _scheduleSearch(immediate: true);
                  },
                ),
                ActionChip(
                  label: Text(
                    _criteria.due == null
                        ? 'Due'
                        : 'Due: ${_dueChipLabel(_criteria.due)}',
                  ),
                  onPressed: () async {
                    final v = await _pickOption(
                      title: 'Due',
                      options: const {
                        'Any': null,
                        'Today': 'today',
                        'This week': 'this_week',
                        'Overdue': 'overdue',
                        'No due date': 'no_due_date',
                      },
                    );
                    if (!mounted) return;
                    setState(() {
                      _criteria = v == null || v == '__clear__'
                          ? _criteria.copyWith(clearDue: true)
                          : _criteria.copyWith(due: v);
                    });
                    _scheduleSearch(immediate: true);
                  },
                ),
              ],
            ),
          ),
          if (_offline)
            ListTile(
              dense: true,
              leading: const Icon(Symbols.cloud_off),
              title: const Text('Showing cached results (offline)'),
              trailing: TextButton(
                onPressed: () => _scheduleSearch(immediate: true),
                child: const Text('Retry'),
              ),
            ),
          Expanded(
            child: _error != null
                ? DootErrorPane(
                    message: _error!,
                    onRetry: () => _scheduleSearch(immediate: true),
                  )
                : _result == null
                ? const Center(
                    child: DootEmptyState(
                      icon: Symbols.search,
                      title: 'Search tududi',
                      body: 'Search tasks, projects, and notes.',
                    ),
                  )
                : ListView(
                    padding: shellListPadding(context, top: 0),
                    children: [
                      if (tasks.isNotEmpty) ...[
                        const ListTile(title: Text('Tasks')),
                        ...tasks.whereType<Map>().map((t) {
                          final uid = t['uid']?.toString();
                          final name =
                              (t['name'] ?? t['original_name'] ?? 'Task')
                                  .toString();
                          final due = t['due_date']?.toString();
                          return ListTile(
                            leading: const Icon(Symbols.check_circle),
                            title: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: due == null || due.isEmpty
                                ? null
                                : Text(formatFriendlyDate(due)),
                            onTap: uid == null
                                ? null
                                : () => context.push('/task/$uid'),
                          );
                        }),
                      ],
                      if (projects.isNotEmpty) ...[
                        const ListTile(title: Text('Projects')),
                        ...projects.whereType<Map>().map((p) {
                          final uid = p['uid']?.toString();
                          return ListTile(
                            leading: const Icon(Symbols.folder),
                            title: Text(
                              (p['name'] ?? 'Project').toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: uid == null
                                ? null
                                : () => context.push('/more/projects/$uid'),
                          );
                        }),
                      ],
                      if (notes.isNotEmpty) ...[
                        const ListTile(title: Text('Notes')),
                        ...notes.whereType<Map>().map((n) {
                          final uid = n['uid']?.toString();
                          return ListTile(
                            leading: const Icon(Symbols.notes),
                            title: Text(
                              (n['title'] ?? n['name'] ?? 'Note').toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: uid == null
                                ? null
                                : () => context.push('/more/notes/$uid'),
                          );
                        }),
                      ],
                      if (tasks.isEmpty && projects.isEmpty && notes.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: DootEmptyState(
                            icon: Symbols.search_off,
                            title: 'No matches',
                            body: 'Try a different word or clear a filter.',
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Future<String?> _pickOption({
    required String title,
    required Map<String, String?> options,
  }) async {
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
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              for (final entry in options.entries)
                ListTile(
                  title: Text(entry.key),
                  onTap: () =>
                      Navigator.of(context).pop(entry.value ?? '__clear__'),
                ),
            ],
          ),
        );
      },
    );
    return selected;
  }
}
