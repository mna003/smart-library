import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/book_model.dart';
import '../models/library_models.dart';
import '../models/user_model.dart';
import '../utils/library_clock.dart';

abstract interface class ReservationServiceApi {
  Stream<List<ReservationModel>> forStudent(String uid);
  Stream<List<ReservationModel>> all({String? status});
  Stream<ReservationModel?> reservationById(String uid, String id);
  Future<void> reserve({required BookModel book, required UserModel student});
  Future<String> claim(ReservationModel reservation, UserModel student);
  Future<void> cancel(ReservationModel reservation, String uid);
  Future<void> adminCancel(ReservationModel reservation, String adminId);
  Future<void> expireClaim(ReservationModel reservation);
  Future<void> processExpired({required String adminId});
  Stream<List<LibraryNotificationModel>> notificationsFor(String uid);
  Stream<int> unreadCount(String uid);
  Future<void> markRead(LibraryNotificationModel notification, String uid);
  Future<void> markAllRead(String uid);
  Future<void> syncDueNotifications(String uid);
}

class ReservationService implements ReservationServiceApi {
  ReservationService({FirebaseFirestore? firestore, LibraryClock? clock})
    : _db = firestore ?? FirebaseFirestore.instance,
      _clock = clock ?? systemLibraryClock;
  final FirebaseFirestore _db;
  final LibraryClock _clock;

  CollectionReference<Map<String, dynamic>> get _reservations =>
      _db.collection('reservations');
  CollectionReference<Map<String, dynamic>> get _entries =>
      _db.collection('reservation_queue_entries');
  DocumentReference<Map<String, dynamic>> _queue(String bookId) =>
      _db.collection('reservation_queues').doc(bookId);
  DocumentReference<Map<String, dynamic>> _studentAccount(String uid) =>
      _db.collection('reservation_accounts').doc(uid);
  DocumentReference<Map<String, dynamic>> _reservationLock(
    String uid,
    String bookId,
  ) => _db.collection('reservation_locks').doc('${uid}__$bookId');
  DocumentReference<Map<String, dynamic>> _borrowLock(
    String uid,
    String bookId,
  ) => _db.collection('borrow_locks').doc('${uid}__$bookId');

  @override
  Stream<List<ReservationModel>> forStudent(String uid) => _reservations
      .where('studentId', isEqualTo: uid)
      .orderBy('reservedAt', descending: true)
      .limit(100)
      .snapshots()
      .map(
        (s) => s.docs
            .map((d) => ReservationModel.fromMap(d.id, d.data()))
            .toList(),
      );

  @override
  Stream<ReservationModel?> reservationById(String uid, String id) =>
      _reservations.doc(id).snapshots().map((snapshot) {
        final data = snapshot.data();
        if (!snapshot.exists || data == null || data['studentId'] != uid) {
          return null;
        }
        return ReservationModel.fromMap(snapshot.id, data);
      });

  @override
  Stream<List<ReservationModel>> all({String? status}) {
    Query<Map<String, dynamic>> q = _reservations
        .orderBy('queueOrder')
        .limit(250);
    if (status != null) {
      q = _reservations
          .where('status', isEqualTo: status)
          .orderBy('queueOrder')
          .limit(250);
    }
    return q.snapshots().map(
      (s) =>
          s.docs.map((d) => ReservationModel.fromMap(d.id, d.data())).toList(),
    );
  }

  @override
  Future<void> reserve({
    required BookModel book,
    required UserModel student,
  }) async {
    if (!student.isActive || student.isAdmin) {
      throw StateError('Only active student accounts can reserve books.');
    }
    if (!book.isActive) throw StateError('Archived books cannot be reserved.');
    final reservation = _reservations.doc();
    final lockRef = _reservationLock(student.uid, book.id);
    final borrowLock = _borrowLock(student.uid, book.id);
    final queueRef = _queue(book.id);
    try {
      await _db.runTransaction((tx) async {
        final bookSnap = await tx.get(_db.collection('books').doc(book.id));
        final queueSnap = await tx.get(queueRef);
        final accountSnap = await tx.get(_studentAccount(student.uid));
        final reservationLockSnap = await tx.get(lockRef);
        final borrowLockSnap = await tx.get(borrowLock);
        final queue = queueSnap.data() ?? const <String, dynamic>{};
        final tailId = queue['tailReservationId'] as String?;
        final tailRef = tailId == null ? null : _entries.doc(tailId);
        if (tailRef != null) await tx.get(tailRef);
        final latest = bookSnap.data();
        final held = queue['heldCount'] as int? ?? 0;
        final account = accountSnap.data();
        final settingsSnap = await tx.get(
          _db.collection('settings').doc('library'),
        );
        final maxReservations =
            settingsSnap.data()?['maxActiveReservations'] as int? ?? 3;
        if (latest == null || latest['isActive'] != true) {
          throw StateError('Archived books cannot be reserved.');
        }
        if ((latest['availableCopies'] as int? ?? 0) > held) {
          throw StateError(
            'A copy is available to borrow; reservation is not needed.',
          );
        }
        if (reservationLockSnap.exists) {
          throw StateError(
            'You already have an active reservation for this book.',
          );
        }
        if (borrowLockSnap.exists) {
          throw StateError(
            'You already have a pending request or active loan for this book.',
          );
        }
        if ((account?['activeReservations'] as int? ?? 0) >= maxReservations) {
          throw StateError(
            'You have reached the active reservation limit of $maxReservations.',
          );
        }
        final order = (queue['lastOrder'] as int? ?? 0) + 1;
        tx.set(reservation, {
          'id': reservation.id,
          'studentId': student.uid,
          'studentName': student.name,
          'studentEmail': student.email,
          'bookId': book.id,
          'bookTitle': latest['title'],
          'bookAuthor': latest['author'],
          'coverUrl': latest['coverUrl'],
          'status': 'waiting',
          'queueOrder': order,
          'reservedAt': FieldValue.serverTimestamp(),
          'availableAt': null,
          'claimDeadline': null,
          'cancelledAt': null,
          'linkedRequestId': null,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.set(_entries.doc(reservation.id), {
          'reservationId': reservation.id,
          'bookId': book.id,
          'queueOrder': order,
          'status': 'waiting',
          'nextReservationId': null,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        if (tailRef != null) {
          tx.update(tailRef, {
            'nextReservationId': reservation.id,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
        tx.set(queueRef, {
          'bookId': book.id,
          'headReservationId': queue['headReservationId'] ?? reservation.id,
          'tailReservationId': reservation.id,
          'eventReservationId': reservation.id,
          'eventKind': 'append',
          'lastOrder': order,
          'waitingCount': (queue['waitingCount'] as int? ?? 0) + 1,
          'heldCount': held,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        tx.set(lockRef, {
          'studentId': student.uid,
          'bookId': book.id,
          'reservationId': reservation.id,
          'status': 'active',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.set(_studentAccount(student.uid), {
          'studentId': student.uid,
          'activeReservations': FieldValue.increment(1),
          'lastReservationId': reservation.id,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      });
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw StateError(
          'Reservation blocked. Check account eligibility, the reservation limit and this book’s status.',
        );
      }
      rethrow;
    }
  }

  @override
  Future<String> claim(ReservationModel reservation, UserModel student) async {
    if (reservation.studentId != student.uid || reservation.status != 'ready') {
      throw StateError('This reservation is not ready for you to claim.');
    }
    final requestRef = _db.collection('issue_requests').doc();
    final reservationRef = _reservations.doc(reservation.id);
    final entryRef = _entries.doc(reservation.id);
    final queueRef = _queue(reservation.bookId);
    final lockRef = _borrowLock(student.uid, reservation.bookId);
    try {
      await _db.runTransaction((tx) async {
        final reservationSnap = await tx.get(reservationRef);
        final bookSnap = await tx.get(
          _db.collection('books').doc(reservation.bookId),
        );
        final lockSnap = await tx.get(lockRef);
        final reservationLockRef = _reservationLock(
          student.uid,
          reservation.bookId,
        );
        final reservationLockSnap = await tx.get(reservationLockRef);
        final data = reservationSnap.data();
        final book = bookSnap.data();
        if (data == null || data['status'] != 'ready') {
          throw StateError('Reservation is no longer ready.');
        }
        if (data['claimDeadline'] is Timestamp &&
            (data['claimDeadline'] as Timestamp).toDate().isBefore(
              _clock().toUtc(),
            )) {
          throw StateError(
            'The claim window has expired. Refresh and try again.',
          );
        }
        if (book == null || book['isActive'] != true) {
          throw StateError(
            'This book is no longer available for reservation claims.',
          );
        }
        if (lockSnap.exists) {
          throw StateError(
            'You already have a pending request or active loan for this book.',
          );
        }
        if (!reservationLockSnap.exists ||
            reservationLockSnap.data()?['reservationId'] != reservation.id) {
          throw StateError('Reservation lock is inconsistent.');
        }
        final queueSnap = await tx.get(queueRef);
        final queue = queueSnap.data();
        if (queue == null || (queue['heldCount'] as int? ?? 0) < 1) {
          throw StateError('Reservation hold is inconsistent.');
        }
        tx.update(reservationRef, {
          'status': 'claimed',
          'linkedRequestId': requestRef.id,
          'claimedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.update(entryRef, {
          'status': 'claimed',
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.update(reservationLockRef, {
          'requestId': requestRef.id,
          'status': 'claimed',
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.set(lockRef, {
          'studentId': student.uid,
          'bookId': reservation.bookId,
          'requestId': requestRef.id,
          'reservationId': reservation.id,
          'status': 'pending',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.set(requestRef, {
          'id': requestRef.id,
          'studentId': student.uid,
          'studentName': student.name,
          'studentEmail': student.email,
          'bookId': reservation.bookId,
          'bookTitle': reservation.bookTitle,
          'bookAuthor': reservation.bookAuthor,
          'coverUrl': reservation.coverUrl,
          'status': 'pending',
          'createdAt': FieldValue.serverTimestamp(),
          'processedAt': null,
          'processedBy': null,
          'rejectionReason': null,
          'reservationId': reservation.id,
        });
      });
      return requestRef.id;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw StateError(
          'Reservation could not be claimed. It may have expired or your loan limit may have been reached.',
        );
      }
      rethrow;
    }
  }

  @override
  Future<void> cancel(ReservationModel reservation, String uid) async {
    if (reservation.studentId != uid ||
        !['waiting', 'ready'].contains(reservation.status)) {
      throw StateError(
        'Only your waiting or ready reservation can be cancelled.',
      );
    }
    await _finishReservation(
      reservation.id,
      uid: uid,
      terminalStatus: 'cancelled',
    );
    await advanceQueue(reservation.bookId);
  }

  @override
  Future<void> adminCancel(ReservationModel reservation, String adminId) async {
    if (!['waiting', 'ready', 'claimed'].contains(reservation.status)) {
      throw StateError('Only active reservations can be cancelled.');
    }
    await _finishReservation(
      reservation.id,
      terminalStatus: 'cancelled',
      processedBy: adminId,
    );
    await advanceQueue(reservation.bookId);
  }

  Future<void> cancelClaimedRequest(
    IssueRequestModel request,
    String uid,
  ) async {
    if (request.studentId != uid ||
        request.status != 'pending' ||
        request.reservationId == null) {
      throw StateError('This reservation request cannot be cancelled.');
    }
    await _releaseClaimedRequest(request, uid: uid, approved: false);
    await advanceQueue(request.bookId);
  }

  @override
  Future<void> expireClaim(ReservationModel reservation) async {
    if (reservation.claimDeadline == null ||
        reservation.claimDeadline!.isAfter(_clock())) {
      throw StateError('This reservation has not expired.');
    }
    if (reservation.status == 'claimed' &&
        reservation.linkedRequestId != null) {
      final request = await _db
          .collection('issue_requests')
          .doc(reservation.linkedRequestId)
          .get();
      if (request.data()?['status'] != 'pending') {
        throw StateError('This reservation claim is already complete.');
      }
    }
    await _finishReservation(reservation.id, terminalStatus: 'expired');
    await advanceQueue(reservation.bookId);
  }

  Future<void> finishClaimedRequest(
    IssueRequestModel request, {
    required bool approved,
  }) async {
    if (request.reservationId == null) return;
    await _releaseClaimedRequest(request, approved: approved);
    if (!approved) await advanceQueue(request.bookId);
  }

  Future<void> _releaseClaimedRequest(
    IssueRequestModel request, {
    String? uid,
    required bool approved,
  }) async {
    final ref = _reservations.doc(request.reservationId);
    final qRef = _queue(request.bookId);
    final entryRef = _entries.doc(request.reservationId);
    final lockRef = _reservationLock(request.studentId, request.bookId);
    final accountRef = _studentAccount(request.studentId);
    final requestRef = _db.collection('issue_requests').doc(request.id);
    await _db.runTransaction((tx) async {
      final reservationSnap = await tx.get(ref);
      final requestSnap = await tx.get(requestRef);
      final qSnap = await tx.get(qRef);
      final entrySnap = await tx.get(entryRef);
      final reservationLockSnap = await tx.get(lockRef);
      final accountSnap = await tx.get(accountRef);
      if (uid != null && requestSnap.data()?['studentId'] != uid) {
        throw StateError('This request does not belong to you.');
      }
      final reservation = reservationSnap.data();
      if (requestSnap.data()?['status'] != 'pending' ||
          reservation?['status'] != 'claimed' ||
          reservation?['linkedRequestId'] != request.id ||
          qSnap.data() == null ||
          entrySnap.data()?['status'] != 'claimed' ||
          !reservationLockSnap.exists ||
          accountSnap.data() == null) {
        throw StateError('Reservation claim is no longer pending.');
      }
      if (approved) {
        tx.update(ref, {
          'claimDeadline': null,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.update(entryRef, {
          'status': 'consumed',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } else {
        tx.update(ref, {
          'status': 'cancelled',
          'claimDeadline': null,
          'cancelledAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.update(entryRef, {
          'status': 'cancelled',
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.update(qRef, {
          'heldCount': FieldValue.increment(-1),
          'eventReservationId': request.reservationId,
          'eventKind': approved ? 'consume_hold' : 'release_hold',
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.set(accountRef, {
          'activeReservations': FieldValue.increment(-1),
          'lastReservationId': request.reservationId,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        tx.update(requestRef, {
          'status': 'cancelled',
          'processedAt': FieldValue.serverTimestamp(),
          'processedBy': null,
        });
      }
      tx.delete(lockRef);
    });
  }

  Future<void> _finishReservation(
    String id, {
    String? uid,
    required String terminalStatus,
    String? processedBy,
  }) async {
    final ref = _reservations.doc(id);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final d = snap.data();
      if (d == null || (uid != null && d['studentId'] != uid)) {
        throw StateError('Reservation is unavailable.');
      }
      final status = d['status'] as String?;
      if (!['waiting', 'ready', 'claimed'].contains(status)) return;
      final qRef = _queue(d['bookId'] as String);
      final lockRef = _reservationLock(
        d['studentId'] as String,
        d['bookId'] as String,
      );
      final entryRef = _entries.doc(id);
      final qSnap = await tx.get(qRef);
      final entrySnap = await tx.get(entryRef);
      final accountRef = _studentAccount(d['studentId'] as String);
      await tx.get(accountRef);
      final requestId = d['linkedRequestId'] as String?;
      final requestRef = requestId == null
          ? null
          : _db.collection('issue_requests').doc(requestId);
      if (requestRef != null) await tx.get(requestRef);
      if (status == 'waiting') {
        tx.update(qRef, {
          'waitingCount': FieldValue.increment(-1),
          'eventReservationId': id,
          'eventKind': 'cancel_waiting',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } else {
        tx.update(qRef, {
          'heldCount': FieldValue.increment(-1),
          'eventReservationId': id,
          'eventKind': 'release_hold',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      tx.update(ref, {
        'status': terminalStatus,
        'cancelledAt': terminalStatus == 'cancelled'
            ? FieldValue.serverTimestamp()
            : null,
        'claimDeadline': null,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      tx.update(entryRef, {
        'status': terminalStatus,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      tx.delete(lockRef);
      tx.set(accountRef, {
        'activeReservations': FieldValue.increment(-1),
        'lastReservationId': id,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (requestRef != null) {
        tx.update(requestRef, {
          'status': terminalStatus == 'expired' ? 'expired' : 'cancelled',
          'processedAt': FieldValue.serverTimestamp(),
          'processedBy': processedBy,
        });
        tx.delete(_borrowLock(d['studentId'] as String, d['bookId'] as String));
      }
      if (terminalStatus == 'expired') {
        final notificationId = 'reservation_${id}_expired';
        tx.set(_db.collection('notifications').doc(notificationId), {
          'id': notificationId,
          'studentId': d['studentId'],
          'type': 'reservation_expired',
          'title': 'Reservation expired',
          'body': 'Your claim window for “${d['bookTitle']}” has ended.',
          'isRead': false,
          'createdAt': FieldValue.serverTimestamp(),
          'eventId': id,
        });
      }
      if (status == 'waiting' &&
          entrySnap.data()?['nextReservationId'] is! String) {
        // Queue head advancement is handled by advanceQueue after commit.
      }
      final queue = qSnap.data();
      if (queue == null) throw StateError('Reservation queue is inconsistent.');
    });
  }

  Future<void> advanceQueue(String bookId, {int maxSteps = 30}) async {
    for (var i = 0; i < maxSteps; i++) {
      final result = await _db.runTransaction<String?>((tx) async {
        final qRef = _queue(bookId);
        final qSnap = await tx.get(qRef);
        final q = qSnap.data();
        final headId = q?['headReservationId'] as String?;
        if (q == null || headId == null) return null;
        final entryRef = _entries.doc(headId);
        final entrySnap = await tx.get(entryRef);
        final entry = entrySnap.data();
        if (entry == null) throw StateError('Queue entry is missing.');
        final nextId = entry['nextReservationId'] as String?;
        final status = entry['status'] as String?;
        if (status != 'waiting') {
          tx.update(qRef, {
            'headReservationId': nextId,
            if (nextId == null) 'tailReservationId': null,
            'eventReservationId': headId,
            'eventKind': 'advance_skip',
            'updatedAt': FieldValue.serverTimestamp(),
          });
          return 'skip';
        }
        final bookSnap = await tx.get(_db.collection('books').doc(bookId));
        final book = bookSnap.data();
        final held = q['heldCount'] as int? ?? 0;
        if (book == null || (book['availableCopies'] as int? ?? 0) <= held) {
          return null;
        }
        final reservationRef = _reservations.doc(headId);
        final reservationSnap = await tx.get(reservationRef);
        final reservation = reservationSnap.data();
        if (reservation == null || reservation['status'] != 'waiting') {
          tx.update(entryRef, {
            'status': 'skipped',
            'updatedAt': FieldValue.serverTimestamp(),
          });
          tx.update(qRef, {
            'headReservationId': nextId,
            'waitingCount': FieldValue.increment(-1),
            if (nextId == null) 'tailReservationId': null,
            'eventReservationId': headId,
            'eventKind': 'advance_skip',
            'updatedAt': FieldValue.serverTimestamp(),
          });
          return 'skip';
        }
        final settingsSnap = await tx.get(
          _db.collection('settings').doc('library'),
        );
        final hours =
            settingsSnap.data()?['reservationClaimHours'] as int? ?? 24;
        final deadline = _clock().toUtc().add(Duration(hours: hours));
        tx.update(reservationRef, {
          'status': 'ready',
          'availableAt': FieldValue.serverTimestamp(),
          'claimDeadline': Timestamp.fromDate(deadline),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.update(entryRef, {
          'status': 'ready',
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.update(qRef, {
          'headReservationId': nextId,
          'waitingCount': FieldValue.increment(-1),
          'heldCount': FieldValue.increment(1),
          if (nextId == null) 'tailReservationId': null,
          'eventReservationId': headId,
          'eventKind': 'allocate',
          'updatedAt': FieldValue.serverTimestamp(),
        });
        final notificationId = 'reservation_${headId}_ready';
        tx.set(_db.collection('notifications').doc(notificationId), {
          'id': notificationId,
          'studentId': reservation['studentId'],
          'type': 'reservation_ready',
          'title': 'Book ready to claim',
          'body':
              '“${reservation['bookTitle']}” is available until ${deadline.toLocal()}.',
          'isRead': false,
          'createdAt': FieldValue.serverTimestamp(),
          'eventId': headId,
        });
        return 'allocated';
      });
      if (result == null) return;
      if (result == 'allocated') continue;
    }
  }

  @override
  Future<void> processExpired({required String adminId}) async {
    final now = Timestamp.fromDate(_clock().toUtc());
    final ready = await _reservations
        .where('status', isEqualTo: 'ready')
        .where('claimDeadline', isLessThanOrEqualTo: now)
        .limit(50)
        .get();
    final claimed = await _reservations
        .where('status', isEqualTo: 'claimed')
        .where('claimDeadline', isLessThanOrEqualTo: now)
        .limit(50)
        .get();
    for (final snap in [...ready.docs, ...claimed.docs]) {
      try {
        final model = ReservationModel.fromMap(snap.id, snap.data());
        if (model.status == 'claimed' && model.linkedRequestId != null) {
          final request = await _db
              .collection('issue_requests')
              .doc(model.linkedRequestId)
              .get();
          if (request.data()?['status'] != 'pending') continue;
        }
        await _finishReservation(
          snap.id,
          terminalStatus: 'expired',
          processedBy: adminId,
        );
        await advanceQueue(model.bookId);
      } on FirebaseException catch (_) {
        // A concurrent claim, cancellation or expiry won; the next operation will see it.
      }
    }
  }

  @override
  Stream<List<LibraryNotificationModel>> notificationsFor(String uid) => _db
      .collection('notifications')
      .where('studentId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .limit(100)
      .snapshots()
      .map(
        (s) => s.docs
            .map((d) => LibraryNotificationModel.fromMap(d.id, d.data()))
            .toList(),
      );

  @override
  Stream<int> unreadCount(String uid) => _db
      .collection('notifications')
      .where('studentId', isEqualTo: uid)
      .where('isRead', isEqualTo: false)
      .snapshots()
      .map((s) => s.size);

  @override
  Future<void> markRead(LibraryNotificationModel notification, String uid) {
    if (notification.studentId != uid) {
      throw StateError('This notification belongs to another account.');
    }
    if (notification.isRead) return Future.value();
    return _db.collection('notifications').doc(notification.id).update({
      'isRead': true,
    });
  }

  @override
  Future<void> markAllRead(String uid) async {
    final unread = _db
        .collection('notifications')
        .where('studentId', isEqualTo: uid)
        .where('isRead', isEqualTo: false);
    while (true) {
      final page = await unread.limit(450).get();
      if (page.docs.isEmpty) return;
      final batch = _db.batch();
      for (final doc in page.docs) {
        batch.update(doc.reference, {'isRead': true});
      }
      await batch.commit();
      if (page.size < 450) return;
    }
  }

  @override
  Future<void> syncDueNotifications(String uid) async {
    final active = await _db
        .collection('issued_books')
        .where('studentId', isEqualTo: uid)
        .where('status', isEqualTo: 'active')
        .limit(100)
        .get();
    final now = _clock();
    for (final loan in active.docs) {
      final due = (loan.data()['dueAt'] as Timestamp?)?.toDate();
      if (due == null) continue;
      final remaining = due.difference(now);
      final type = remaining <= Duration.zero
          ? 'overdue'
          : remaining <= const Duration(days: 1)
          ? 'due_today'
          : remaining <= const Duration(days: 3)
          ? 'due_soon'
          : null;
      if (type == null) continue;
      final id = 'loan_${loan.id}_$type';
      final reference = _db.collection('notifications').doc(id);
      try {
        await _db.runTransaction((transaction) async {
          if ((await transaction.get(reference)).exists) return;
          transaction.set(reference, {
            'id': id,
            'studentId': uid,
            'type': type,
            'title': type == 'overdue'
                ? 'Book overdue'
                : type == 'due_today'
                ? 'Book due today'
                : 'Book due soon',
            'body': type == 'overdue'
                ? 'A borrowed book is overdue. Please return it to the library.'
                : type == 'due_today'
                ? 'A borrowed book is due today.'
                : 'A borrowed book is due within three days.',
            'isRead': false,
            'createdAt': FieldValue.serverTimestamp(),
            'eventId': loan.id,
          });
        });
      } on FirebaseException {
        // Server-side request.time remains authoritative if device time crossed a window.
      }
    }
  }
}
