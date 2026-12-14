import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/library_models.dart';
import '../models/user_model.dart';
import 'borrowing_service.dart';
import 'extension_service.dart';
import 'reservation_service.dart';

class StudentPage {
  const StudentPage({
    required this.students,
    required this.cursor,
    required this.hasMore,
  });
  final List<UserModel> students;
  final DocumentSnapshot<Map<String, dynamic>>? cursor;
  final bool hasMore;
}

class StudentDetailsBundle {
  const StudentDetailsBundle({
    required this.loans,
    required this.requests,
    required this.reservations,
    required this.extensions,
    required this.fines,
  });
  final List<IssuedBookModel> loans;
  final List<IssueRequestModel> requests;
  final List<ReservationModel> reservations;
  final List<ExtensionRequestModel> extensions;
  final List<FineModel> fines;
}

abstract interface class StudentManagementApi {
  Future<StudentPage> firstPage({
    String? department,
    bool? active,
    String sortBy = 'name',
    bool descending = false,
    int pageSize = 40,
  });
  Future<StudentPage> nextPage({
    required DocumentSnapshot<Map<String, dynamic>> cursor,
    String? department,
    bool? active,
    String sortBy = 'name',
    bool descending = false,
    int pageSize = 40,
  });
  Future<List<String>> departments();
  Future<StudentDetailsBundle> details(String uid);
  Future<void> setStudentActive({
    required String studentId,
    required bool active,
    required String adminId,
    String? reason,
  });
  Future<void> resolveInactiveActivity(String studentId, String adminId);
}

class StudentManagementService implements StudentManagementApi {
  StudentManagementService({
    FirebaseFirestore? firestore,
    BorrowingService? borrowing,
    ExtensionService? extensions,
    ReservationService? reservations,
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _borrowing = borrowing ?? BorrowingService(firestore: firestore),
       _extensions = extensions ?? ExtensionService(firestore: firestore),
       _reservations = reservations ?? ReservationService(firestore: firestore);

  final FirebaseFirestore _db;
  final BorrowingService _borrowing;
  final ExtensionService _extensions;
  final ReservationService _reservations;

  Query<Map<String, dynamic>> _studentQuery({
    String? department,
    bool? active,
    String sortBy = 'name',
    bool descending = false,
  }) {
    Query<Map<String, dynamic>> query = _db
        .collection('users')
        .where('role', isEqualTo: 'student');
    if (department != null && department.isNotEmpty) {
      query = query.where('department', isEqualTo: department);
    }
    if (active != null) query = query.where('isActive', isEqualTo: active);
    return query.orderBy(sortBy, descending: descending);
  }

  @override
  Future<StudentPage> firstPage({
    String? department,
    bool? active,
    String sortBy = 'name',
    bool descending = false,
    int pageSize = 40,
  }) async {
    final query = _studentQuery(
      department: department,
      active: active,
      sortBy: sortBy,
      descending: descending,
    );
    return _page(query, pageSize, operation: 'firstPage');
  }

  @override
  Future<StudentPage> nextPage({
    required DocumentSnapshot<Map<String, dynamic>> cursor,
    String? department,
    bool? active,
    String sortBy = 'name',
    bool descending = false,
    int pageSize = 40,
  }) async {
    final query = _studentQuery(
      department: department,
      active: active,
      sortBy: sortBy,
      descending: descending,
    ).startAfterDocument(cursor);
    return _page(query, pageSize, operation: 'nextPage');
  }

  Future<StudentPage> _page(
    Query<Map<String, dynamic>> query,
    int pageSize, {
    required String operation,
  }) async {
    try {
      final result = await query.limit(pageSize + 1).get();
      final visible = result.docs.take(pageSize).toList();
      final students = <UserModel>[];
      for (final doc in visible) {
        final data = doc.data();
        _diagnoseMalformedProfile(data, operation: operation);
        students.add(UserModel.fromMap(doc.id, data));
      }
      return StudentPage(
        students: students,
        cursor: visible.isEmpty ? null : visible.last,
        hasMore: result.docs.length > pageSize,
      );
    } catch (error) {
      _logStudentManagementFailure(operation, error);
      rethrow;
    }
  }

  @override
  Future<List<String>> departments() async {
    try {
      final result = await _db
          .collection('users')
          .where('role', isEqualTo: 'student')
          .orderBy('department')
          .limit(500)
          .get();
      return result.docs
          .map((doc) {
            final value = doc.data()['department'];
            if (value != null && value is! String) {
              _logStudentManagementFailure(
                'departments.parse',
                FormatException('Invalid department field type.'),
              );
            }
            return value is String ? value : '';
          })
          .where((value) => value.isNotEmpty)
          .toSet()
          .toList()
        ..sort();
    } catch (error) {
      _logStudentManagementFailure('departments', error);
      rethrow;
    }
  }

  @override
  Future<StudentDetailsBundle> details(String uid) async {
    final student = await _db.collection('users').doc(uid).get();
    if (!student.exists || student.data()?['role'] != 'student') {
      throw StateError('Student record is unavailable.');
    }
    final values = await Future.wait([
      _db
          .collection('issued_books')
          .where('studentId', isEqualTo: uid)
          .orderBy('issuedAt', descending: true)
          .limit(100)
          .get(),
      _db
          .collection('issue_requests')
          .where('studentId', isEqualTo: uid)
          .orderBy('createdAt', descending: true)
          .limit(100)
          .get(),
      _db
          .collection('reservations')
          .where('studentId', isEqualTo: uid)
          .orderBy('reservedAt', descending: true)
          .limit(100)
          .get(),
      _db
          .collection('extension_requests')
          .where('studentId', isEqualTo: uid)
          .orderBy('requestedAt', descending: true)
          .limit(100)
          .get(),
      _db
          .collection('fines')
          .where('studentId', isEqualTo: uid)
          .orderBy('assessedAt', descending: true)
          .limit(100)
          .get(),
    ]);
    return StudentDetailsBundle(
      loans: values[0].docs
          .map((d) => IssuedBookModel.fromMap(d.id, d.data()))
          .toList(),
      requests: values[1].docs
          .map((d) => IssueRequestModel.fromMap(d.id, d.data()))
          .toList(),
      reservations: values[2].docs
          .map((d) => ReservationModel.fromMap(d.id, d.data()))
          .toList(),
      extensions: values[3].docs
          .map((d) => ExtensionRequestModel.fromMap(d.id, d.data()))
          .toList(),
      fines: values[4].docs
          .map((d) => FineModel.fromMap(d.id, d.data()))
          .toList(),
    );
  }

  @override
  Future<void> setStudentActive({
    required String studentId,
    required bool active,
    required String adminId,
    String? reason,
  }) async {
    final ref = _db.collection('users').doc(studentId);
    final cleanReason = reason?.trim() ?? '';
    if (cleanReason.length > 300) {
      throw ArgumentError('Reason must be 300 characters or fewer.');
    }
    await _db.runTransaction((transaction) async {
      final current = await transaction.get(ref);
      final data = current.data();
      if (data == null ||
          data['role'] != 'student' ||
          data['uid'] != studentId) {
        throw StateError('Only student accounts can be changed here.');
      }
      transaction.update(ref, {
        'isActive': active,
        'statusUpdatedAt': FieldValue.serverTimestamp(),
        'statusUpdatedBy': adminId,
        'statusReason': cleanReason.isEmpty ? null : cleanReason,
      });
    });
    if (!active) {
      try {
        await resolveInactiveActivity(studentId, adminId);
      } catch (error) {
        throw StudentStatusCleanupException(error);
      }
    }
  }

  @override
  Future<void> resolveInactiveActivity(String studentId, String adminId) =>
      _resolveInactiveActivity(studentId, adminId);

  Future<void> _resolveInactiveActivity(String uid, String adminId) async {
    final profile = await _db.collection('users').doc(uid).get();
    if (profile.data()?['role'] != 'student' ||
        profile.data()?['isActive'] != false) {
      throw StateError('Only inactive student records can be cleaned up.');
    }
    final requests = _db.collection('issue_requests');
    while (true) {
      final pending = await requests
          .where('studentId', isEqualTo: uid)
          .where('status', isEqualTo: 'pending')
          .limit(50)
          .get();
      if (pending.docs.isEmpty) break;
      for (final doc in pending.docs) {
        await _borrowing.decide(
          IssueRequestModel.fromMap(doc.id, doc.data()),
          adminId: adminId,
          approve: false,
          reason: 'Student account deactivated',
        );
      }
    }
    final extensionRequests = _db.collection('extension_requests');
    while (true) {
      final pending = await extensionRequests
          .where('studentId', isEqualTo: uid)
          .where('status', isEqualTo: 'pending')
          .limit(50)
          .get();
      if (pending.docs.isEmpty) break;
      for (final doc in pending.docs) {
        await _extensions.decide(
          ExtensionRequestModel.fromMap(doc.id, doc.data()),
          adminId: adminId,
          approve: false,
          reason: 'Student account deactivated',
        );
      }
    }
    final reservations = _db.collection('reservations');
    while (true) {
      final active = await reservations
          .where('studentId', isEqualTo: uid)
          .where('status', whereIn: ['waiting', 'ready', 'claimed'])
          .limit(50)
          .get();
      if (active.docs.isEmpty) break;
      for (final doc in active.docs) {
        await _reservations.adminCancel(
          ReservationModel.fromMap(doc.id, doc.data()),
          adminId,
        );
      }
    }
  }
}

void _diagnoseMalformedProfile(
  Map<String, dynamic> data, {
  required String operation,
}) {
  if (!kDebugMode) return;
  const expectedTypes = <String, String>{
    'name': 'String',
    'email': 'String',
    'registrationNumber': 'String',
    'department': 'String',
    'role': 'String',
    'isActive': 'bool',
  };
  for (final entry in expectedTypes.entries) {
    final value = data[entry.key];
    if (value != null && value.runtimeType.toString() != entry.value) {
      debugPrint(
        '[student-management] operation=$operation kind=parse field=${entry.key} actualType=${value.runtimeType}',
      );
    }
  }
}

void _logStudentManagementFailure(String operation, Object error) {
  if (!kDebugMode) return;
  if (error is FirebaseException) {
    final message = error.message?.toLowerCase() ?? '';
    final kind = error.code == 'permission-denied'
        ? 'permission-denied'
        : error.code == 'failed-precondition' && message.contains('index')
        ? 'missing-index'
        : 'firebase';
    debugPrint(
      '[student-management] operation=$operation kind=$kind firebaseCode=${error.code}',
    );
    return;
  }
  final kind = error is TypeError || error is FormatException
      ? 'parse'
      : 'unexpected';
  debugPrint(
    '[student-management] operation=$operation kind=$kind errorType=${error.runtimeType}',
  );
}

String studentManagementErrorMessage(Object error) {
  if (error is FirebaseException) {
    if (error.code == 'permission-denied') {
      return 'Your administrator account does not have permission to list students. Verify the account and retry.';
    }
    if (error.code == 'failed-precondition') {
      return 'This student query is not ready in Firestore. Check its required index and retry.';
    }
    if (error.code == 'unavailable' || error.code == 'network-request-failed') {
      return 'Check the network connection, then retry loading students.';
    }
    return 'Firestore could not load students (code: ${error.code}). Retry or check the app diagnostics.';
  }
  if (error is TypeError || error is FormatException) {
    return 'A student profile contains a field in an unsupported format. Check the app diagnostics.';
  }
  return 'Could not load student records. Retry or check the app diagnostics.';
}

class StudentStatusCleanupException implements Exception {
  const StudentStatusCleanupException(this.cause);
  final Object cause;
  @override
  String toString() =>
      'Account status was saved, but pending activity cleanup did not finish: $cause';
}
