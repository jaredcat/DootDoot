import 'package:dootdoot_app/features/projects/project_status_groups.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tududi_api/tududi_api.dart';

void main() {
  TududiProject project(int id, String name, {String? state}) {
    return TududiProject(id: id, name: name, state: state);
  }

  test('groups projects by status and keeps empty statuses out', () {
    final groups = groupProjectsByStatus([
      project(1, 'Inbox cleanup', state: ProjectState.notStarted),
      project(2, 'Launch', state: ProjectState.inProgress),
      project(3, 'Taxes', state: ProjectState.waiting),
      project(4, 'Archive', state: ProjectState.done),
      project(5, 'Untitled'),
    ]);

    expect(groups.map((g) => g.label).toList(), [
      'In progress',
      'Waiting',
      'Not started',
      'Done',
    ]);
    expect(groups[0].projects.single.name, 'Launch');
    expect(groups[2].projects.map((p) => p.name), [
      'Inbox cleanup',
      'Untitled',
    ]);
  });
}
