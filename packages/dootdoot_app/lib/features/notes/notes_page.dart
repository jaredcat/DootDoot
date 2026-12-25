import 'package:dootdoot_design/dootdoot_design.dart';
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
import '../../core/widgets/shell_app_bar_actions.dart';
import '../../core/widgets/shell_list_padding.dart';
import '../../core/widgets/swipe_action_tile.dart';
import '../tasks/task_actions.dart';
import '../tasks/task_providers.dart';

class NotesPage extends ConsumerWidget {
  const NotesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(notesProvider);
    final overlay = ref.watch(editOverlayProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notes'),
        actions: const [ShellAppBarActions()],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'New note',
        onPressed: () => context.push('/notes/new'),
        child: const Icon(Symbols.add),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => DootErrorPane(
          message: friendlyErrorMessage(e),
          onRetry: () => ref.invalidate(notesProvider),
        ),
        data: (rawNotes) {
          final notes = mergeNoteOverlay(rawNotes, overlay.notes);
          if (notes.isEmpty) {
            return DootEmptyRefresh(
              onRefresh: () async => ref.invalidate(notesProvider),
              child: DootEmptyState(
                icon: Symbols.notes,
                title: 'No notes yet',
                body: 'Capture a thought, list, or meeting note.',
                actionLabel: 'New note',
                onAction: () => context.push('/notes/new'),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(notesProvider),
            child: ListView.separated(
              padding: shellListPadding(context, fab: true),
              itemCount: notes.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final note = notes[index];
                final preview = note.content == null || note.content!.isEmpty
                    ? null
                    : note.content!;
                final tagLine = note.tags.isEmpty
                    ? null
                    : note.tags.map((t) => t.name).join(' · ');
                final subtitle = [?tagLine, ?preview].join('\n');
                final tile = ListTile(
                  title: Text(
                    note.title.isEmpty ? 'Untitled' : note.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: subtitle.isEmpty
                      ? null
                      : Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                  onTap: () {
                    final uid = note.uid;
                    if (uid != null) context.push('/more/notes/$uid');
                  },
                );
                return SwipeActionTile(
                  actions: [
                    SwipeAction(
                      label: 'Delete',
                      icon: Symbols.delete,
                      backgroundColor: DootColors.coral,
                      foregroundColor: Colors.white,
                      onPressed: () => _deleteNote(context, ref, note),
                    ),
                  ],
                  child: tile,
                );
              },
            ),
          );
        },
      ),
    );
  }

  Future<void> _deleteNote(
    BuildContext context,
    WidgetRef ref,
    TududiNote note,
  ) async {
    final uid = note.uid;
    if (uid == null) return;
    final ok = await confirmDelete(
      context,
      title: 'Delete note?',
      body: note.title.isEmpty ? 'Untitled' : note.title,
    );
    if (!ok || !context.mounted) return;
    try {
      final result = await ref
          .read(offlineWriteCoordinatorProvider)
          .deleteNote(uid, current: note);
      ref.read(editHistoryProvider.notifier).push(NoteDeleteCommand(note));
      ref.invalidate(notesProvider);
      if (!context.mounted) return;
      final msg = offlineQueuedMessage(result);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(msg ?? 'Deleted')));
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }
}
