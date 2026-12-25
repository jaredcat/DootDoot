import 'package:tududi_api/tududi_api.dart';

class ProjectStatusGroup {
  const ProjectStatusGroup({required this.label, required this.projects});

  final String label;
  final List<TududiProject> projects;
}

const _statusOrder = <String>[
  ProjectState.inProgress,
  ProjectState.waiting,
  ProjectState.planned,
  ProjectState.notStarted,
  ProjectState.done,
  ProjectState.cancelled,
];

/// Groups projects by workflow status, keeping API order inside each group.
List<ProjectStatusGroup> groupProjectsByStatus(List<TududiProject> projects) {
  final buckets = <String, List<TududiProject>>{};
  for (final project in projects) {
    final key = _statusKey(project.state);
    buckets.putIfAbsent(key, () => []).add(project);
  }

  final groups = <ProjectStatusGroup>[];
  for (final key in _statusOrder) {
    final items = buckets.remove(key);
    if (items == null || items.isEmpty) continue;
    groups.add(
      ProjectStatusGroup(label: ProjectState.label(key), projects: items),
    );
  }
  for (final entry in buckets.entries) {
    if (entry.value.isEmpty) continue;
    groups.add(
      ProjectStatusGroup(
        label: ProjectState.label(entry.key),
        projects: entry.value,
      ),
    );
  }
  return groups;
}

String _statusKey(String? state) {
  if (state == null || state.isEmpty) return ProjectState.notStarted;
  return state;
}
