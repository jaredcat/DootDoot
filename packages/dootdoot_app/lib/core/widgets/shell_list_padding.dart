import 'package:flutter/widgets.dart';

/// Bottom inset so the last list row clears the shell nav and optional FAB.
EdgeInsets shellListPadding(
  BuildContext context, {
  bool fab = false,
  double top = 8,
}) {
  final safe = MediaQuery.paddingOf(context).bottom;
  return EdgeInsets.only(top: top, bottom: (fab ? 96 : 24) + safe);
}
