import 'package:dootdoot_app/features/tasks/task_actions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tududi_api/tududi_api.dart';

void main() {
  const timed = TududiTask(
    id: 40,
    uid: 'fh9bqrk8kjr38xv',
    name: 'Google Play Rewards',
    dueDate: '2026-12-25',
    dueTime: '00:00',
  );

  test('keeps an existing due time when the due date is rewritten', () {
    final body = preserveDueTimeOnPatch(timed, {'due_date': '2026-12-26'});
    expect(body['due_date'], '2026-12-26');
    expect(body['due_time'], '00:00');
  });

  test('does not invent a due time for date-only tasks', () {
    const dateOnly = TududiTask(
      id: 1,
      name: 'Date only',
      dueDate: '2026-12-25',
    );
    final body = preserveDueTimeOnPatch(dateOnly, {'due_date': '2026-12-26'});
    expect(body.containsKey('due_time'), isFalse);
  });

  test('leaves an explicit due time change or clear alone', () {
    expect(
      preserveDueTimeOnPatch(timed, {
        'due_date': '2026-12-25',
        'due_time': '09:30',
      })['due_time'],
      '09:30',
    );
    expect(
      preserveDueTimeOnPatch(timed, {
        'due_date': null,
        'due_time': null,
      })['due_time'],
      isNull,
    );
  });

  test('does not add due fields to unrelated patches', () {
    final body = preserveDueTimeOnPatch(timed, {'priority': 'high'});
    expect(body.containsKey('due_date'), isFalse);
    expect(body.containsKey('due_time'), isFalse);
  });
}
