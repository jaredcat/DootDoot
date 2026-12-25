import 'package:intl/intl.dart';

/// Human due/target dates: `Today`, `Thu, Oct 22`, or `Thu, Oct 22, 2027`.
String formatFriendlyDate(String? raw, {DateTime? now}) {
  if (raw == null || raw.trim().isEmpty) return '';
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(parsed.year, parsed.month, parsed.day);
  if (day == today) return 'Today';
  if (day == today.add(const Duration(days: 1))) return 'Tomorrow';
  if (day == today.subtract(const Duration(days: 1))) return 'Yesterday';
  if (parsed.year == n.year) {
    return DateFormat('EEE, MMM d').format(parsed);
  }
  return DateFormat('EEE, MMM d, y').format(parsed);
}
