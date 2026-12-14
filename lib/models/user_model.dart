import 'package:cloud_firestore/cloud_firestore.dart';

class UserModel {
  const UserModel({
    required this.uid,
    required this.name,
    required this.email,
    required this.registrationNumber,
    required this.department,
    required this.role,
    required this.isActive,
    this.createdAt,
    this.statusUpdatedAt,
    this.statusUpdatedBy,
    this.statusReason,
  });

  final String uid;
  final String name;
  final String email;
  final String registrationNumber;
  final String department;
  final String role;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? statusUpdatedAt;
  final String? statusUpdatedBy;
  final String? statusReason;

  bool get isAdmin => role == 'admin';

  factory UserModel.fromMap(String uid, Map<String, dynamic> data) {
    final createdAtValue = data['createdAt'];
    return UserModel(
      uid: uid,
      // Older profile documents may omit optional metadata. Malformed values
      // are treated as absent so one bad field cannot break the whole page.
      name: _stringValue(data['name']),
      email: _stringValue(data['email']),
      registrationNumber: _stringValue(data['registrationNumber']),
      department: _stringValue(data['department']),
      role: _stringValue(data['role'], fallback: 'student'),
      // Fail closed for historical profiles without an explicit status.
      isActive: data['isActive'] is bool ? data['isActive'] as bool : false,
      createdAt: switch (createdAtValue) {
        Timestamp timestamp => timestamp.toDate(),
        DateTime dateTime => dateTime,
        _ => null,
      },
      statusUpdatedAt: switch (data['statusUpdatedAt']) {
        Timestamp timestamp => timestamp.toDate(),
        DateTime dateTime => dateTime,
        _ => null,
      },
      statusUpdatedBy: data['statusUpdatedBy'] is String
          ? data['statusUpdatedBy'] as String
          : null,
      statusReason: data['statusReason'] is String
          ? data['statusReason'] as String
          : null,
    );
  }

  Map<String, dynamic> toFirestore() => {
    'uid': uid,
    'name': name.trim(),
    'email': email.trim().toLowerCase(),
    'registrationNumber': registrationNumber.trim(),
    'department': department.trim(),
    'role': role,
    'isActive': isActive,
    'createdAt': FieldValue.serverTimestamp(),
  };
}

String _stringValue(Object? value, {String fallback = ''}) =>
    value is String ? value : fallback;
