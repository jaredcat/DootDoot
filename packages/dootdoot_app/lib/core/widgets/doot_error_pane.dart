import 'package:dootdoot_design/dootdoot_design.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tududi_api/tududi_api.dart';

/// Friendly load/save failure copy. Prefer API messages; hide raw stack dumps.
String friendlyErrorMessage(Object error) {
  if (error is TududiApiException) {
    final message = error.message.trim();
    if (message.isNotEmpty) return message;
  }
  return 'Something went wrong. Check your connection and try again.';
}

/// Centered error with Retry. Used by lists and detail screens.
class DootErrorPane extends StatelessWidget {
  const DootErrorPane({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(DootSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: DootSpacing.sm),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
