import 'package:equatable/equatable.dart';

class TududiUser extends Equatable {
  const TududiUser({
    required this.id,
    required this.email,
    this.uid,
    this.name,
    this.timezone,
  });

  final int id;
  final String email;
  final String? uid;
  final String? name;
  final String? timezone;

  factory TududiUser.fromJson(Map<String, dynamic> json) {
    final uid = json['uid']?.toString();
    return TududiUser(
      id: _asInt(json['id']),
      email: (json['email'] ?? '').toString(),
      uid: (uid == null || uid.isEmpty) ? null : uid,
      name: json['name']?.toString() ?? json['username']?.toString(),
      timezone: json['timezone']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    if (uid != null) 'uid': uid,
    if (name != null) 'name': name,
    if (timezone != null) 'timezone': timezone,
  };

  @override
  List<Object?> get props => [id, uid, email, name, timezone];
}

int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}
