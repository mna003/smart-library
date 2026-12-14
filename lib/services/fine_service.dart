import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/library_models.dart';

abstract interface class FineServiceApi {
  Stream<List<FineModel>> forStudent(String uid);
  Stream<List<FineModel>> all({String? status});
  Stream<FineModel?> fineById(String uid, String id);
  Stream<Map<String, int>> outstandingByCurrency(String uid);
  Future<void> recordPayment(
    FineModel fine,
    String adminId, {
    String? reference,
  });
}

class FineService implements FineServiceApi {
  FineService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _fines =>
      _db.collection('fines');

  @override
  Stream<List<FineModel>> forStudent(String uid) => _fines
      .where('studentId', isEqualTo: uid)
      .orderBy('assessedAt', descending: true)
      .limit(250)
      .snapshots()
      .map(
        (snapshot) => snapshot.docs
            .map((doc) => FineModel.fromMap(doc.id, doc.data()))
            .toList(),
      );

  @override
  Stream<List<FineModel>> all({String? status}) {
    Query<Map<String, dynamic>> query = _fines
        .orderBy('assessedAt', descending: true)
        .limit(250);
    if (status != null) {
      query = _fines
          .where('status', isEqualTo: status)
          .orderBy('assessedAt', descending: true)
          .limit(250);
    }
    return query.snapshots().map(
      (snapshot) => snapshot.docs
          .map((doc) => FineModel.fromMap(doc.id, doc.data()))
          .toList(),
    );
  }

  @override
  Stream<FineModel?> fineById(String uid, String id) =>
      _fines.doc(id).snapshots().map((snapshot) {
        final data = snapshot.data();
        if (!snapshot.exists || data == null || data['studentId'] != uid) {
          return null;
        }
        return FineModel.fromMap(snapshot.id, data);
      });

  @override
  Stream<Map<String, int>> outstandingByCurrency(String uid) => _fines
      .where('studentId', isEqualTo: uid)
      .where('status', isEqualTo: 'unpaid')
      .orderBy('assessedAt', descending: true)
      .limit(250)
      .snapshots()
      .map((snapshot) {
        final balances = <String, int>{};
        for (final document in snapshot.docs) {
          final data = document.data();
          final currency = data['currency'] as String? ?? 'PKR';
          balances[currency] =
              (balances[currency] ?? 0) + (data['amount'] as int? ?? 0);
        }
        return balances;
      });

  @override
  Future<void> recordPayment(
    FineModel fine,
    String adminId, {
    String? reference,
  }) async {
    final ref = _fines.doc(fine.id);
    final note = reference?.trim();
    if (note != null && note.length > 200) {
      throw ArgumentError('Payment reference must be 200 characters or fewer.');
    }
    await _db.runTransaction((transaction) async {
      final current = await transaction.get(ref);
      if (!current.exists || current.data()?['status'] != 'unpaid') {
        throw StateError('This fine has already been paid or is unavailable.');
      }
      transaction.update(ref, {
        'status': 'paid',
        'paidAt': FieldValue.serverTimestamp(),
        'paidBy': adminId,
        'paymentReference': note == null || note.isEmpty ? null : note,
      });
      final notificationId = 'fine_${fine.id}_paid';
      transaction.set(_db.collection('notifications').doc(notificationId), {
        'id': notificationId,
        'studentId': fine.studentId,
        'type': 'fine_paid',
        'title': 'Fine payment recorded',
        'body': 'Your fine for “${fine.bookTitle}” has been recorded as paid.',
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
        'eventId': fine.id,
      });
    });
  }
}
