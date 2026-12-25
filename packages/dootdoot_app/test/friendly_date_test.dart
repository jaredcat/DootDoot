import 'package:dootdoot_app/core/format/friendly_date.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 10, 22);

  test('formats today, tomorrow, and weekday dates', () {
    expect(formatFriendlyDate('2026-10-22', now: now), 'Today');
    expect(formatFriendlyDate('2026-10-23', now: now), 'Tomorrow');
    expect(formatFriendlyDate('2026-10-21', now: now), 'Yesterday');
    expect(formatFriendlyDate('2026-10-24', now: now), 'Sat, Oct 24');
    expect(formatFriendlyDate('2027-01-02', now: now), 'Sat, Jan 2, 2027');
  });

  test('passes through empty and unparseable values', () {
    expect(formatFriendlyDate(null, now: now), '');
    expect(formatFriendlyDate('', now: now), '');
    expect(formatFriendlyDate('soon', now: now), 'soon');
  });
}
