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
import 'area_edit_sheet.dart';

class AreasPage extends ConsumerWidget {
  const AreasPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(areasProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Areas'),
        actions: const [ShellAppBarActions()],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'New area',
        onPressed: () => _createArea(context, ref),
        child: const Icon(Symbols.add),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => DootErrorPane(
          message: friendlyErrorMessage(e),
          onRetry: () => ref.invalidate(areasProvider),
        ),
        data: (areas) {
          if (areas.isEmpty) {
            return DootEmptyRefresh(
              onRefresh: () async => ref.invalidate(areasProvider),
              child: DootEmptyState(
                icon: Symbols.layers,
                title: 'No areas yet',
                body: 'Areas group projects and tasks by part of life.',
                actionLabel: 'New area',
                onAction: () => _createArea(context, ref),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(areasProvider),
            child: ListView.separated(
              padding: shellListPadding(context, fab: true),
              itemCount: areas.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final area = areas[index];
                return ListTile(
                  leading: const Icon(Symbols.layers),
                  title: Text(
                    area.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle:
                      area.description != null && area.description!.isNotEmpty
                      ? Text(
                          area.description!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        )
                      : null,
                  trailing: const Icon(Symbols.chevron_right),
                  onTap: () {
                    final uid = area.uid;
                    if (uid != null) {
                      context.push('/more/areas/$uid');
                    }
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }

  Future<void> _createArea(BuildContext context, WidgetRef ref) async {
    final body = await showAreaEditSheet(context);
    if (body == null || !context.mounted) return;
    try {
      final client = await ref.read(tududiClientProvider.future);
      if (client == null) throw TududiApiException(message: 'Not signed in');
      final created = await client.createArea(body);
      ref.invalidate(areasProvider);
      if (!context.mounted) return;
      final uid = created.uid;
      if (uid != null) {
        context.push('/more/areas/$uid');
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Area created')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    }
  }
}
