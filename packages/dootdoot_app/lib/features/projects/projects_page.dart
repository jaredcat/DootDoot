import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tududi_api/tududi_api.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/providers.dart';
import '../../core/widgets/doot_empty_state.dart';
import '../../core/widgets/doot_error_pane.dart';
import '../../core/widgets/shell_app_bar_actions.dart';
import '../../core/widgets/shell_list_padding.dart';
import '../tasks/task_providers.dart';
import 'project_edit_sheet.dart';
import 'project_status_groups.dart';

class ProjectsPage extends ConsumerWidget {
  const ProjectsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(projectsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Projects'),
        actions: const [ShellAppBarActions()],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Create project',
        onPressed: () => _createProject(context, ref),
        child: const Icon(Symbols.add),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => DootErrorPane(
          message: friendlyErrorMessage(e),
          onRetry: () => ref.invalidate(projectsProvider),
        ),
        data: (projects) {
          if (projects.isEmpty) {
            return DootEmptyRefresh(
              onRefresh: () async => ref.invalidate(projectsProvider),
              child: DootEmptyState(
                icon: Symbols.folder,
                title: 'No projects yet',
                body: 'Group related tasks into a project.',
                actionLabel: 'Create project',
                onAction: () => _createProject(context, ref),
              ),
            );
          }
          final groups = groupProjectsByStatus(projects);
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(projectsProvider),
            child: ListView(
              padding: shellListPadding(context, fab: true, top: 0),
              children: [
                for (final group in groups) ...[
                  _StatusHeader(
                    title: group.label,
                    count: group.projects.length,
                  ),
                  for (var i = 0; i < group.projects.length; i++) ...[
                    _ProjectTile(project: group.projects[i]),
                    if (i != group.projects.length - 1)
                      const Divider(height: 1),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _createProject(BuildContext context, WidgetRef ref) async {
    final result = await showProjectEditSheet(context, ref);
    if (result == null || !context.mounted) return;
    try {
      final client = await ref.read(tududiClientProvider.future);
      if (client == null) throw TududiApiException(message: 'Not signed in');
      final created = await client.createProject(result);
      ref.invalidate(projectsProvider);
      if (!context.mounted) return;
      final uid = created.uid;
      if (uid != null) {
        context.push('/more/projects/$uid');
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Project created')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    }
  }
}

class _StatusHeader extends StatelessWidget {
  const _StatusHeader({required this.title, required this.count});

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

class _ProjectTile extends StatelessWidget {
  const _ProjectTile({required this.project});

  final TududiProject project;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(project.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Symbols.chevron_right),
      onTap: () {
        final uid = project.uid;
        if (uid != null) {
          context.push('/more/projects/$uid');
        }
      },
    );
  }
}
