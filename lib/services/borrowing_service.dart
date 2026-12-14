import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/book_model.dart';
import '../models/library_models.dart';
import '../models/user_model.dart';
import '../utils/library_clock.dart';
import 'fine_calculator.dart';
import 'reservation_service.dart';

abstract interface class BorrowingServiceApi {
  Stream<List<IssueRequestModel>> requestsFor(String uid);
  Stream<List<IssuedBookModel>> loansFor(String uid);
  Stream<List<IssueRequestModel>> allRequests();
  Stream<List<IssuedBookModel>> allLoans();
  Stream<IssuedBookModel?> loanById(String uid, String id);
  Stream<int> pendingCount();
  Future<LibrarySettingsModel> settings();
  Stream<LibrarySettingsModel> settingsStream();
  Future<void> createRequest({
    required BookModel book,
    required UserModel student,
  });
  Future<void> cancelRequest(IssueRequestModel request, String uid);
  Future<void> decide(
    IssueRequestModel request, {
    required String adminId,
    required bool approve,
    String? reason,
  });
  Future<void> returnBook(IssuedBookModel loan, String adminId);
  Future<void> syncPendingFineRecords();
  Future<void> saveSettings(LibrarySettingsModel value);
}

class BorrowingService implements BorrowingServiceApi {
  BorrowingService({
    FirebaseFirestore? firestore,
    ReservationService? reservationService,
    LibraryClock? clock,
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _reservationService =
           reservationService ?? ReservationService(firestore: firestore),
       _clock = clock ?? systemLibraryClock;
  final FirebaseFirestore _db;
  final ReservationService _reservationService;
  final LibraryClock _clock;
  CollectionReference<Map<String, dynamic>> get _requests =>
      _db.collection('issue_requests');
  CollectionReference<Map<String, dynamic>> get _loans =>
      _db.collection('issued_books');
  DocumentReference<Map<String, dynamic>> get _settings =>
      _db.collection('settings').doc('library');
  @override
  Future<LibrarySettingsModel> settings() async =>
      LibrarySettingsModel.fromMap((await _settings.get()).data());
  @override
  Stream<LibrarySettingsModel> settingsStream() => _settings.snapshots().map(
    (snapshot) => LibrarySettingsModel.fromMap(snapshot.data()),
  );
  @override
  Stream<List<IssueRequestModel>> requestsFor(String uid) => _requests
      .where('studentId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .limit(100)
      .snapshots()
      .map(
        (s) => s.docs
            .map((d) => IssueRequestModel.fromMap(d.id, d.data()))
            .toList(),
      );
  @override
  Stream<List<IssuedBookModel>> loansFor(String uid) => _loans
      .where('studentId', isEqualTo: uid)
      .orderBy('issuedAt', descending: true)
      .limit(100)
      .snapshots()
      .map(
        (s) =>
            s.docs.map((d) => IssuedBookModel.fromMap(d.id, d.data())).toList(),
      );
  @override
  Stream<List<IssueRequestModel>> allRequests() => _requests
      .orderBy('createdAt', descending: true)
      .limit(250)
      .snapshots()
      .map(
        (s) => s.docs
            .map((d) => IssueRequestModel.fromMap(d.id, d.data()))
            .toList(),
      );
  @override
  Stream<List<IssuedBookModel>> allLoans() => _loans
      .orderBy('issuedAt', descending: true)
      .limit(250)
      .snapshots()
      .map(
        (s) =>
            s.docs.map((d) => IssuedBookModel.fromMap(d.id, d.data())).toList(),
      );
  @override
  Stream<IssuedBookModel?> loanById(String uid, String id) =>
      _loans.doc(id).snapshots().map((snapshot) {
        final data = snapshot.data();
        if (!snapshot.exists || data == null || data['studentId'] != uid) {
          return null;
        }
        return IssuedBookModel.fromMap(snapshot.id, data);
      });
  @override
  Stream<int> pendingCount() => _requests
      .where('status', isEqualTo: 'pending')
      .limit(250)
      .snapshots()
      .map((s) => s.size);

  @override
  Future<void> createRequest({
    required BookModel book,
    required UserModel student,
  }) async {
    final elapsed = Stopwatch()..start();
    var transactionAttempts = 0;
    var transactionReadMicros = 0;
    var settingsReadMs = 0;
    var pendingQueryMs = 0;
    var activeLoanQueryMs = 0;
    var transactionMs = 0;
    if (!student.isActive || student.isAdmin) {
      throw StateError('Only active student accounts can request books.');
    }
    if (!book.isActive || book.availableCopies < 1) {
      throw StateError('This book is unavailable.');
    }
    final request = _requests.doc();
    final lockRef = _db
        .collection('borrow_locks')
        .doc('${student.uid}__${book.id}');
    try {
      final settingsTimer = Stopwatch()..start();
      final settingsFuture = this.settings().whenComplete(
        () => settingsReadMs = settingsTimer.elapsedMilliseconds,
      );
      final pendingQueryTimer = Stopwatch()..start();
      final pendingRequestsFuture = _requests
          .where('studentId', isEqualTo: student.uid)
          .where('bookId', isEqualTo: book.id)
          .where('status', isEqualTo: 'pending')
          .limit(1)
          .get()
          .whenComplete(
            () => pendingQueryMs = pendingQueryTimer.elapsedMilliseconds,
          );
      final preflight = await Future.wait<dynamic>([
        settingsFuture,
        pendingRequestsFuture,
      ]);
      final settings = preflight[0] as LibrarySettingsModel;
      final pendingRequests =
          preflight[1] as QuerySnapshot<Map<String, dynamic>>;
      if (pendingRequests.docs.isNotEmpty) {
        throw StateError('You already have a pending request for this book.');
      }

      final activeQueryTimer = Stopwatch()..start();
      final activeLoans = await _loans
          .where('studentId', isEqualTo: student.uid)
          .where('status', isEqualTo: 'active')
          .limit(settings.maxActiveLoans)
          .get()
          .whenComplete(
            () => activeLoanQueryMs = activeQueryTimer.elapsedMilliseconds,
          );
      if (activeLoans.size >= settings.maxActiveLoans) {
        throw StateError(
          'You have reached the limit of ${settings.maxActiveLoans} active books.',
        );
      }
      if (activeLoans.docs.any((loan) => loan.data()['bookId'] == book.id)) {
        throw StateError('You already have this book checked out.');
      }

      final transactionTimer = Stopwatch()..start();
      try {
        await _db.runTransaction((tx) async {
          transactionAttempts++;
          final readElapsed = Stopwatch()..start();
          final latest = await tx.get(_db.collection('books').doc(book.id));
          final lock = await tx.get(lockRef);
          final queue = await tx.get(
            _db.collection('reservation_queues').doc(book.id),
          );
          transactionReadMicros += readElapsed.elapsedMicroseconds;
          final queueData = queue.data();
          if (lock.exists) {
            throw StateError(
              'A pending request or active loan already exists for this book.',
            );
          }
          if ((queueData?['waitingCount'] as int? ?? 0) > 0 ||
              (latest.data()?['availableCopies'] as int? ?? 0) <=
                  (queueData?['heldCount'] as int? ?? 0)) {
            throw StateError('Available copies are held for reservations.');
          }
          if (!latest.exists ||
              latest.data()?['isActive'] != true ||
              (latest.data()?['availableCopies'] as int? ?? 0) < 1) {
            throw StateError('This book is no longer available.');
          }
          tx.set(request, {
            'id': request.id,
            'studentId': student.uid,
            'studentName': student.name,
            'studentEmail': student.email,
            'bookId': book.id,
            'bookTitle': latest.data()?['title'] as String? ?? book.title,
            'bookAuthor': latest.data()?['author'] as String? ?? book.author,
            'coverUrl': latest.data()?['coverUrl'],
            'status': 'pending',
            'createdAt': FieldValue.serverTimestamp(),
            'processedAt': null,
            'processedBy': null,
            'rejectionReason': null,
          });
          tx.set(lockRef, {
            'studentId': student.uid,
            'bookId': book.id,
            'requestId': request.id,
            'status': 'pending',
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        });
      } finally {
        transactionMs = transactionTimer.elapsedMilliseconds;
      }
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw StateError(
          'Request was blocked by library security checks. Confirm that your student account is active, the book is available, and your active-loan limit has not been reached.',
        );
      }
      rethrow;
    } finally {
      if (kDebugMode) {
        debugPrint(
          '[borrowing] createRequest attempts=$transactionAttempts '
          'settingsReadMs=$settingsReadMs pendingQueryMs=$pendingQueryMs '
          'activeLoanQueryMs=$activeLoanQueryMs '
          'transactionReadMs=${transactionReadMicros ~/ 1000} '
          'transactionMs=$transactionMs '
          'elapsedMs=${elapsed.elapsedMilliseconds}',
        );
      }
    }
  }

  @override
  Future<void> cancelRequest(IssueRequestModel request, String uid) async {
    if (request.studentId != uid || request.status != 'pending') {
      throw StateError('Only your pending requests can be cancelled.');
    }
    if (request.reservationId != null) {
      await _reservationService.cancelClaimedRequest(request, uid);
      return;
    }
    final lockRef = _db
        .collection('borrow_locks')
        .doc('${request.studentId}__${request.bookId}');
    try {
      await _db.runTransaction((tx) async {
        tx.delete(lockRef);
        tx.update(_requests.doc(request.id), {
          'status': 'cancelled',
          'processedAt': FieldValue.serverTimestamp(),
        });
      });
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied' || error.code == 'not-found') {
        throw StateError(
          'Cancellation was not recorded. This request may no longer be pending or its borrowing lock may be inconsistent.',
        );
      }
      rethrow;
    }
  }

  @override
  Future<void> decide(
    IssueRequestModel request, {
    required String adminId,
    required bool approve,
    String? reason,
  }) async {
    final ref = _requests.doc(request.id);
    final bookRef = _db.collection('books').doc(request.bookId);
    final lockRef = _db
        .collection('borrow_locks')
        .doc('${request.studentId}__${request.bookId}');
    final settings = await this.settings();
    try {
      await _db.runTransaction((tx) async {
        final reservationId = request.reservationId;
        Map<String, dynamic>? reservation;
        Map<String, dynamic>? queue;
        Map<String, dynamic>? entry;
        if (reservationId != null) {
          final reservationSnap = await tx.get(
            _db.collection('reservations').doc(reservationId),
          );
          final queueSnap = await tx.get(
            _db.collection('reservation_queues').doc(request.bookId),
          );
          final entrySnap = await tx.get(
            _db.collection('reservation_queue_entries').doc(reservationId),
          );
          reservation = reservationSnap.data();
          queue = queueSnap.data();
          entry = entrySnap.data();
          await tx.get(
            _db
                .collection('reservation_locks')
                .doc('${request.studentId}__${request.bookId}'),
          );
          await tx.get(
            _db.collection('reservation_accounts').doc(request.studentId),
          );
          if (reservation?['status'] != 'claimed' ||
              reservation?['linkedRequestId'] != request.id ||
              entry?['status'] != 'claimed' ||
              queue == null) {
            throw StateError('Reservation claim is no longer pending.');
          }
        }
        if (!approve) {
          tx.delete(lockRef);
          if (reservationId != null) {
            tx.update(_db.collection('reservations').doc(reservationId), {
              'status': 'cancelled',
              'claimDeadline': null,
              'cancelledAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp(),
            });
            tx.update(
              _db.collection('reservation_queue_entries').doc(reservationId),
              {
                'status': 'cancelled',
                'updatedAt': FieldValue.serverTimestamp(),
              },
            );
            tx.update(
              _db.collection('reservation_queues').doc(request.bookId),
              {
                'heldCount': FieldValue.increment(-1),
                'eventReservationId': reservationId,
                'eventKind': 'release_hold',
                'updatedAt': FieldValue.serverTimestamp(),
              },
            );
            tx.delete(
              _db
                  .collection('reservation_locks')
                  .doc('${request.studentId}__${request.bookId}'),
            );
            tx.set(
              _db.collection('reservation_accounts').doc(request.studentId),
              {
                'activeReservations': FieldValue.increment(-1),
                'lastReservationId': reservationId,
                'updatedAt': FieldValue.serverTimestamp(),
              },
              SetOptions(merge: true),
            );
          }
          tx.update(ref, {
            'status': 'rejected',
            'processedAt': FieldValue.serverTimestamp(),
            'processedBy': adminId,
            'rejectionReason': (reason ?? '').trim().isEmpty
                ? null
                : reason!.trim(),
          });
          _writeBorrowingNotification(tx, request, 'borrowing_rejected');
          return;
        }
        final accountRef = _db
            .collection('loan_accounts')
            .doc(request.studentId);
        final bTitle = request.bookTitle;
        final bAuthor = request.bookAuthor;
        final loanId = request.id;
        final loanRef = _loans.doc(loanId);
        final now = _clock().toUtc();
        final due = now.add(Duration(days: settings.loanDurationDays));
        tx.set(loanRef, {
          'id': loanId,
          'requestId': request.id,
          'studentId': request.studentId,
          'studentName': request.studentName,
          'bookId': request.bookId,
          'bookTitle': bTitle,
          'bookAuthor': bAuthor,
          'coverUrl': request.coverUrl,
          'status': 'active',
          'issuedAt': FieldValue.serverTimestamp(),
          'dueAt': Timestamp.fromDate(due),
          'returnedAt': null,
          'returnedBy': null,
          'approvedExtensions': 0,
          'lastExtensionRequestId': null,
          'finePerDay': settings.finePerDay,
          'fineCurrency': settings.fineCurrency,
          'fineGraceDays': settings.fineGraceDays,
          'finesEnabled': settings.finesEnabled,
        });
        tx.update(lockRef, {
          'studentId': request.studentId,
          'bookId': request.bookId,
          'requestId': request.id,
          'loanId': loanId,
          'status': 'active',
          'updatedAt': FieldValue.serverTimestamp(),
        });
        if (reservationId != null) {
          tx.update(
            _db.collection('reservation_queue_entries').doc(reservationId),
            {'status': 'consumed', 'updatedAt': FieldValue.serverTimestamp()},
          );
          tx.update(_db.collection('reservation_queues').doc(request.bookId), {
            'heldCount': FieldValue.increment(-1),
            'eventReservationId': reservationId,
            'eventKind': 'consume_hold',
            'updatedAt': FieldValue.serverTimestamp(),
          });
          tx.delete(
            _db
                .collection('reservation_locks')
                .doc('${request.studentId}__${request.bookId}'),
          );
          tx.set(
            _db.collection('reservation_accounts').doc(request.studentId),
            {
              'activeReservations': FieldValue.increment(-1),
              'lastReservationId': reservationId,
              'updatedAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
        }
        tx.update(bookRef, {
          'availableCopies': FieldValue.increment(-1),
          'updatedAt': FieldValue.serverTimestamp(),
          'lastBorrowRequestId': request.id,
          'lastBorrowLoanId': loanId,
        });
        tx.set(accountRef, {
          'studentId': request.studentId,
          'activeLoans': FieldValue.increment(1),
          'lastLoanId': loanId,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        tx.update(ref, {
          'status': 'approved',
          'processedAt': FieldValue.serverTimestamp(),
          'processedBy': adminId,
          'issuedBookId': loanId,
        });
        _writeBorrowingNotification(tx, request, 'borrowing_approved');
      });
      await _reservationService.advanceQueue(request.bookId);
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw StateError(
          'Approval was blocked by library security checks. Set this device to automatic date and time (the allowed clock drift is five minutes), and confirm the student is active and below the loan limit.',
        );
      }
      rethrow;
    }
  }

  @override
  Future<void> returnBook(IssuedBookModel loan, String adminId) async {
    final loanRef = _loans.doc(loan.id);
    String? returnedBookId;
    try {
      await _db.runTransaction((tx) async {
        final snapshot = await tx.get(loanRef);
        final data = snapshot.data();
        if (data == null || data['status'] != 'active') {
          throw StateError('This loan is no longer active.');
        }
        final studentId = data['studentId'] as String?;
        final bookId = data['bookId'] as String?;
        returnedBookId = bookId;
        final requestId = data['requestId'] as String?;
        if (studentId == null || bookId == null || requestId != loan.id) {
          throw StateError(
            'Loan data is inconsistent; return was not recorded.',
          );
        }
        final bookRef = _db.collection('books').doc(bookId);
        final accountRef = _db.collection('loan_accounts').doc(studentId);
        final lockRef = _db
            .collection('borrow_locks')
            .doc('${studentId}__$bookId');
        tx.update(loanRef, {
          'status': 'returned',
          'returnedAt': FieldValue.serverTimestamp(),
          'returnedBy': adminId,
          'finePolicyEvaluatedAt': FieldValue.serverTimestamp(),
        });
        tx.update(bookRef, {
          'availableCopies': FieldValue.increment(1),
          'updatedAt': FieldValue.serverTimestamp(),
          'lastReturnLoanId': loan.id,
        });
        tx.set(accountRef, {
          'studentId': studentId,
          'activeLoans': FieldValue.increment(-1),
          'lastLoanId': loan.id,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        tx.delete(lockRef);
      });
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied' || error.code == 'not-found') {
        throw StateError(
          'Return was not recorded. The loan, inventory, borrowing lock, or student loan counter is inconsistent, or administrator access changed. No records were partially updated.',
        );
      }
      rethrow;
    }
    try {
      await _materializeFineRecord(loan.id);
    } on FirebaseException {
      // The finalized amount remains on the returned loan for idempotent admin resync.
    }
    if (returnedBookId != null) {
      await _reservationService.advanceQueue(returnedBookId!);
    }
  }

  @override
  Future<void> syncPendingFineRecords() async {
    final returned = await _loans
        .where('status', isEqualTo: 'returned')
        .orderBy('returnedAt', descending: true)
        .limit(250)
        .get();
    for (final loan in returned.docs) {
      if (loan.data()['status'] != 'returned') continue;
      try {
        await _materializeFineRecord(loan.id);
      } on FirebaseException {
        // A later admin dashboard refresh can retry this already finalized obligation.
      }
    }
  }

  Future<void> _materializeFineRecord(String loanId) async {
    final loanRef = _loans.doc(loanId);
    final fineRef = _db.collection('fines').doc(loanId);
    await _db.runTransaction((tx) async {
      final loan = await tx.get(loanRef);
      final data = loan.data();
      if (data == null || data['status'] != 'returned') return;
      if (data['finePolicyEvaluatedAt'] is! Timestamp) return;
      final returnedAt = (data['returnedAt'] as Timestamp?)?.toDate();
      if (returnedAt == null) return;
      final loanModel = IssuedBookModel.fromMap(loanId, data);
      final assessment = const FineCalculator().assessLoan(
        loanModel,
        at: returnedAt,
      );
      if (!assessment.isChargeable) return;
      if ((await tx.get(fineRef)).exists) return;
      tx.set(fineRef, {
        'id': loanId,
        'loanId': loanId,
        'studentId': data['studentId'],
        'studentName': data['studentName'],
        'bookId': data['bookId'],
        'bookTitle': data['bookTitle'],
        'effectiveDueAt': data['dueAt'],
        'returnedAt': data['returnedAt'],
        'chargeableOverdueDays': assessment.chargeableDays,
        'dailyFineRate': assessment.dailyRate,
        'amount': assessment.amount,
        'currency': assessment.currency,
        'status': 'unpaid',
        'assessedAt': data['returnedAt'],
        'paidAt': null,
        'paidBy': null,
        'paymentReference': null,
      });
    });
    final loan = await loanRef.get();
    final data = loan.data();
    if (data == null || data['status'] != 'returned') return;
    final notificationId = 'fine_${loanId}_assessed';
    final notificationRef = _db.collection('notifications').doc(notificationId);
    await _db.runTransaction((tx) async {
      if ((await tx.get(notificationRef)).exists) return;
      tx.set(notificationRef, {
        'id': notificationId,
        'studentId': data['studentId'],
        'type': 'fine_assessed',
        'title': 'Overdue fine assessed',
        'body': 'An overdue fine was finalized for “${data['bookTitle']}”.',
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
        'eventId': loanId,
      });
    });
  }

  @override
  Future<void> saveSettings(LibrarySettingsModel value) async {
    if (value.maxActiveLoans < 1 ||
        value.maxActiveLoans > 20 ||
        value.loanDurationDays < 1 ||
        value.loanDurationDays > 90 ||
        value.maxActiveReservations < 1 ||
        value.maxActiveReservations > 10 ||
        value.reservationClaimHours < 1 ||
        value.reservationClaimHours > 168 ||
        value.extensionDurationDays < 1 ||
        value.extensionDurationDays > 30 ||
        value.maxExtensionsPerLoan < 0 ||
        value.maxExtensionsPerLoan > 3 ||
        value.finePerDay < 0 ||
        value.finePerDay > maxFinePerDay ||
        value.fineGraceDays < 0 ||
        value.fineGraceDays > 365 ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(value.fineCurrency)) {
      throw ArgumentError('Settings are out of range.');
    }
    await _settings.set(value.toMap());
  }

  void _writeBorrowingNotification(
    Transaction transaction,
    IssueRequestModel request,
    String type,
  ) {
    final notificationId = '${request.id}_$type';
    transaction.set(_db.collection('notifications').doc(notificationId), {
      'id': notificationId,
      'studentId': request.studentId,
      'type': type,
      'title': type == 'borrowing_approved'
          ? 'Borrowing request approved'
          : 'Borrowing request declined',
      'body': type == 'borrowing_approved'
          ? 'Your request for “${request.bookTitle}” was approved.'
          : 'Your request for “${request.bookTitle}” was rejected.',
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
      'eventId': request.id,
    });
  }
}
