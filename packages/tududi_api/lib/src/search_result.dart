/// Normalizes tududi `/api/search` payloads into `{tasks, projects, notes}`.
///
/// Current servers return a flat `{results: [{type: Task|Project|Note, ...}]}`
/// list. Older servers returned grouped `tasks` / `projects` / `notes` arrays.
Map<String, dynamic> normalizeSearchResponse(Object? data) {
  final map = _asMap(data);
  if (map['results'] is List) {
    return _fromResults(map['results'] as List);
  }
  return {
    'tasks': _asMapList(map['tasks']),
    'projects': _asMapList(map['projects']),
    'notes': _asMapList(map['notes']).map(_normalizeNote).toList(),
    if (map['offline'] == true) 'offline': true,
  };
}

Map<String, dynamic> _fromResults(List<dynamic> results) {
  final tasks = <Map<String, dynamic>>[];
  final projects = <Map<String, dynamic>>[];
  final notes = <Map<String, dynamic>>[];
  for (final item in results.whereType<Map>()) {
    final map = Map<String, dynamic>.from(item);
    switch ((map['type'] ?? '').toString().toLowerCase()) {
      case 'task':
        tasks.add(_normalizeTask(map));
      case 'project':
        projects.add(map);
      case 'note':
        notes.add(_normalizeNote(map));
    }
  }
  return {'tasks': tasks, 'projects': projects, 'notes': notes};
}

Map<String, dynamic> _normalizeTask(Map<String, dynamic> map) {
  final priority = _priorityLabel(map['priority']);
  if (priority != null) map['priority'] = priority;
  return map;
}

Map<String, dynamic> _normalizeNote(Map<String, dynamic> map) {
  map['title'] ??= map['name'];
  map['content'] ??= map['description'] ?? map['body'];
  return map;
}

String? _priorityLabel(Object? value) {
  if (value == null) return null;
  return switch (value.toString().trim().toLowerCase()) {
    '0' || 'low' => 'low',
    '1' || 'medium' => 'medium',
    '2' || 'high' => 'high',
    final other => other.isEmpty ? null : other,
  };
}

Map<String, dynamic> _asMap(Object? data) {
  if (data is Map<String, dynamic>) return Map<String, dynamic>.from(data);
  if (data is Map) return Map<String, dynamic>.from(data);
  return <String, dynamic>{};
}

List<Map<String, dynamic>> _asMapList(Object? value) {
  if (value is! List) return const [];
  return [
    for (final item in value.whereType<Map>()) Map<String, dynamic>.from(item),
  ];
}
