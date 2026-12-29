import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../providers.dart';
import 'doot_link.dart';

/// AppBar action that copies a `https://dootdoot.dev/...` link for [uid].
class CopyDootLinkButton extends ConsumerWidget {
  const CopyDootLinkButton({super.key, required this.kind, required this.uid});

  final DootLinkKind kind;
  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      tooltip: 'Copy link',
      icon: const Icon(Symbols.link),
      onPressed: () => copyDootLink(context, ref, kind: kind, uid: uid),
    );
  }
}

Future<void> copyDootLink(
  BuildContext context,
  WidgetRef ref, {
  required DootLinkKind kind,
  required String uid,
}) async {
  final account = ref.read(activeAccountProvider);
  if (account == null) return;
  final host = normalizeDootLinkHost(account.baseUrl);
  if (host == null) return;
  final uri = buildDootHttpsUri(kind: kind, uid: uid, host: host);
  await Clipboard.setData(ClipboardData(text: uri.toString()));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('Link copied')));
}
