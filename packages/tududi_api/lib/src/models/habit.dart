import 'package:equatable/equatable.dart';

class TududiHabit extends Equatable {
  const TududiHabit({
    required this.id,
    required this.name,
    this.uid,
    this.streak = 0,
    this.completedToday = false,
  });

  final int id;
  final String name;
  final String? uid;
  final int streak;
  final bool completedToday;

  factory TududiHabit.fromJson(Map<String, dynamic> json) {
    return TududiHabit(
      id: _asInt(json['id']),
      name: (json['name'] ?? json['title'] ?? '').toString(),
      uid: json['uid']?.toString(),
      streak: _asInt(
        json['habit_current_streak'] ??
            json['streak'] ??
            json['current_streak'],
      ),
      completedToday: _completedToday(json),
    );
  }

  @override
  List<Object?> get props => [id, uid, name, streak, completedToday];
}

bool _completedToday(Map<String, dynamic> json) {
  if (json['completed_today'] == true || json['done_today'] == true) {
    return true;
  }
  final progress = json['habit_progress'];
  if (progress is! Map) return false;
  final checkIns = progress['today_check_ins'];
  if (checkIns is num && checkIns > 0) return true;
  final parsed = int.tryParse(checkIns?.toString() ?? '');
  if (parsed != null && parsed > 0) return true;
  return progress['met'] == true;
}

int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}
