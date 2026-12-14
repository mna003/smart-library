import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/library_models.dart';
import '../models/user_model.dart';
import '../utils/library_clock.dart';

abstract interface class ExtensionServiceApi {
  Stream<List<ExtensionRequestModel>> forStudent(String uid);
  Stream<List<ExtensionRequestModel>> all({String? status});
  Stream<ExtensionRequestModel?> requestById(String uid, String id);
  Future<void> create({
    required IssuedBookModel loan,
    required UserModel student,
    String? reason,
  });
  Future<void> cancel(ExtensionRequestModel request, String uid);
  Future<void> decide(
    ExtensionRequestModel request, {
    required String adminId,
    required bool approve,
    String? reason,
  });
}

class ExtensionService implements ExtensionServiceApi {
  ExtensionService({FirebaseFirestore? firestore, LibraryClock? clock})
    : _db = firestore ?? FirebaseFirestore.instance,
      _clock = clock ?? systemLibraryClock;
  final FirebaseFirestore _db;
  final LibraryClock _clock;
  CollectionReference<Map<String, dynamic>> get _requests =>
      _db.collection('extension_requests');

  @override
  Stream<ExtensionRequestModel?> requestById(String uid, String id) =>
      _requests.doc(id).snapshots().map((snapshot) {
        final data = snapshot.data();
        if (!snapshot.exists || data == null || data['studentId'] != uid) {
          return null;
        }
        return ExtensionRequestModel.fromMap(snapshot.id, data);
      });

  @override
  Stream<List<ExtensionRequestModel>> forStudent(String uid) => _requests
      .where('studentId', isEqualTo: uid)
      .orderBy('requestedAt', descending: true)
      .limit(100)
      .snapshots()
      .map(
        (s) => s.docs
            .map((d) => ExtensionRequestModel.fromMap(d.id, d.data()))
            .toList(),
      );

  @override
  Stream<List<ExtensionRequestModel>> all({String? status}) {
    Query<Map<String, dynamic>> q = _requests
        .orderBy('requestedAt', descending: true)
        .limit(250);
    if (status != null) {
      q = _requests
          .where('status', isEqualTo: status)
          .orderBy('requestedAt', descending: true)
          .limit(250);
    }
    return q.snapshots().map(
      (s) => s.docs
          .map((d) => ExtensionRequestModel.fromMap(d.id, d.data()))
          .toList(),
    );
  }

  @override
  Future<void> create({
    required IssuedBookModel loan,
    required UserModel student,
    String? reason,
  }) async {
    final request = _requests.doc();
    final loanRef = _db.collection('issued_books').doc(loan.id);
    final lockRef = _db.collection('extension_locks').doc(loan.id);
    final queueRef = _db.collection('reservation_queues').doc(loan.bookId);
    final settingsRef = _db.collection('settings').doc('library');
    await _db.runTransaction((tx) async {
      final loanSnap = await tx.get(loanRef);
      final lockSnap = await tx.get(lockRef);
      final queueSnap = await tx.get(queueRef);
      final settingsSnap = await tx.get(settingsRef);
      final current = loanSnap.data();
      final settings = settingsSnap.data() ?? const <String, dynamic>{};
      if (current == null ||
          current['studentId'] != student.uid ||
          current['status'] != 'active') {
        throw StateError('Only your active loans can be extended.');
      }
      final dueAt = (current['dueAt'] as Timestamp?)?.toDate();
      if (dueAt == null) throw StateError('The loan due date is missing.');
      if (settings['allowOverdueExtensions'] != true &&
          dueAt.isBefore(_clock())) {
        throw StateError(
          'Overdue loans cannot be extended under current policy.',
        );
      }
      if (settings['blockExtensionWhenReserved'] != false &&
          (queueSnap.data()?['waitingCount'] as int? ?? 0) > 0) {
        throw StateError('A reservation is waiting for this book.');
      }
      if ((current['approvedExtensions'] as int? ?? 0) >=
          (settings['maxExtensionsPerLoan'] as int? ?? 1)) {
        throw StateError('This loan has reached the extension limit.');
      }
      if (lockSnap.exists) {
        throw StateError(
          'An extension request is already pending for this loan.',
        );
      }
      tx.set(request, {
        'id': request.id,
        'loanId': loan.id,
        'studentId': student.uid,
        'studentName': student.name,
        'bookId': loan.bookId,
        'bookTitle': loan.bookTitle,
        'currentDueAt': Timestamp.fromDate(dueAt),
        'durationDays': settings['extensionDurationDays'] as int? ?? 7,
        'reason': (reason ?? '').trim().isEmpty ? null : reason!.trim(),
        'status': 'pending',
        'requestedAt': FieldValue.serverTimestamp(),
        'processedAt': null,
        'processedBy': null,
        'approvedDueAt': null,
        'rejectionReason': null,
      });
      tx.set(lockRef, {
        'loanId': loan.id,
        'requestId': request.id,
        'studentId': student.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Future<void> cancel(ExtensionRequestModel request, String uid) async {
    if (request.studentId != uid || request.status != 'pending') {
      throw StateError('Only your pending extension request can be cancelled.');
    }
    final ref = _requests.doc(request.id);
    final lock = _db.collection('extension_locks').doc(request.loanId);
    await _db.runTransaction((tx) async {
      final current = await tx.get(ref);
      if (current.data()?['status'] != 'pending' ||
          current.data()?['studentId'] != uid) {
        throw StateError('Extension request is no longer pending.');
      }
      tx.update(ref, {
        'status': 'cancelled',
        'processedAt': FieldValue.serverTimestamp(),
        'processedBy': null,
      });
      tx.delete(lock);
    });
  }

  @override
  Future<void> decide(
    ExtensionRequestModel request, {
    required String adminId,
    required bool approve,
    String? reason,
  }) async {
    final ref = _requests.doc(request.id);
    final loanRef = _db.collection('issued_books').doc(request.loanId);
    final lockRef = _db.collection('extension_locks').doc(request.loanId);
    final queueRef = _db.collection('reservation_queues').doc(request.bookId);
    final settingsRef = _db.collection('settings').doc('library');
    await _db.runTransaction((tx) async {
      final requestSnap = await tx.get(ref);
      final loanSnap = await tx.get(loanRef);
      final lockSnap = await tx.get(lockRef);
      final queueSnap = await tx.get(queueRef);
      final settingsSnap = await tx.get(settingsRef);
      final d = requestSnap.data();
      final loan = loanSnap.data();
      final settings = settingsSnap.data() ?? const <String, dynamic>{};
      if (d == null ||
          d['status'] != 'pending' ||
          loan == null ||
          loan['status'] != 'active') {
        throw StateError('Extension request or loan is no longer eligible.');
      }
      if (!lockSnap.exists || lockSnap.data()?['requestId'] != request.id) {
        throw StateError('Extension request lock is inconsistent.');
      }
      final currentDue = loan['dueAt'] as Timestamp?;
      if (currentDue == null || currentDue != d['currentDueAt']) {
        throw StateError(
          'The loan due date changed after the request was submitted.',
        );
      }
      final now = _clock();
      if (!approve) {
        tx.update(ref, {
          'status': 'rejected',
          'processedAt': FieldValue.serverTimestamp(),
          'processedBy': adminId,
          'rejectionReason': (reason ?? '').trim().isEmpty
              ? null
              : reason!.trim(),
        });
        tx.delete(lockRef);
        _writeNotification(
          tx,
          d['studentId'] as String,
          request.id,
          'extension_rejected',
          'Extension request declined',
          reason?.trim().isNotEmpty == true
              ? reason!.trim()
              : 'Your extension request for “${request.bookTitle}” was declined.',
        );
        return;
      }
      if (loan['studentId'] != d['studentId'] ||
          loan['bookId'] != d['bookId']) {
        throw StateError('The extension request does not match its loan.');
      }
      if (settings['allowOverdueExtensions'] != true &&
          currentDue.toDate().isBefore(now)) {
        throw StateError('Overdue extensions are disabled by current policy.');
      }
      if (settings['blockExtensionWhenReserved'] != false &&
          (queueSnap.data()?['waitingCount'] as int? ?? 0) > 0) {
        throw StateError('A reservation is waiting for this book.');
      }
      final count = loan['approvedExtensions'] as int? ?? 0;
      if (count >= (settings['maxExtensionsPerLoan'] as int? ?? 1)) {
        throw StateError('This loan has reached the extension limit.');
      }
      final duration = settings['extensionDurationDays'] as int? ?? 7;
      final newDue = currentDue.toDate().add(Duration(days: duration));
      tx.update(loanRef, {
        'dueAt': Timestamp.fromDate(newDue),
        'approvedExtensions': count + 1,
        'lastExtensionRequestId': request.id,
      });
      tx.update(ref, {
        'status': 'approved',
        'processedAt': FieldValue.serverTimestamp(),
        'processedBy': adminId,
        'approvedDueAt': Timestamp.fromDate(newDue),
        'rejectionReason': null,
      });
      tx.delete(lockRef);
      _writeNotification(
        tx,
        d['studentId'] as String,
        request.id,
        'extension_approved',
        'Loan extension approved',
        '“${request.bookTitle}” is now due ${newDue.toLocal()}.',
      );
    });
  }

  void _writeNotification(
    Transaction tx,
    String uid,
    String requestId,
    String type,
    String title,
    String body,
  ) {
    final id = '${requestId}_$type';
    tx.set(_db.collection('notifications').doc(id), {
      'id': id,
      'studentId': uid,
      'type': type,
      'title': title,
      'body': body,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
      'eventId': requestId,
    });
  }
}
