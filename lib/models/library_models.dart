import 'package:cloud_firestore/cloud_firestore.dart';

enum BorrowStatus { pending, approved, rejected, cancelled }

enum LoanStatus { active, returned }

DateTime? _date(Object? value) => switch (value) {
  Timestamp timestamp => timestamp.toDate(),
  DateTime date => date,
  _ => null,
};

class IssueRequestModel {
  const IssueRequestModel({
    required this.id,
    required this.studentId,
    required this.bookId,
    required this.status,
    required this.createdAt,
    this.studentName = '',
    this.studentEmail = '',
    this.bookTitle = '',
    this.bookAuthor = '',
    this.coverUrl,
    this.processedAt,
    this.processedBy,
    this.rejectionReason,
    this.reservationId,
  });
  final String id, studentId, bookId, status;
  final String studentName, studentEmail, bookTitle, bookAuthor;
  final String? coverUrl;
  final DateTime? createdAt, processedAt;
  final String? processedBy, rejectionReason;
  final String? reservationId;
  factory IssueRequestModel.fromMap(String id, Map<String, dynamic> d) =>
      IssueRequestModel(
        id: id,
        studentId: d['studentId'] as String? ?? '',
        bookId: d['bookId'] as String? ?? '',
        status: d['status'] as String? ?? 'pending',
        createdAt: _date(d['createdAt']),
        studentName: d['studentName'] as String? ?? '',
        studentEmail: d['studentEmail'] as String? ?? '',
        bookTitle: d['bookTitle'] as String? ?? '',
        bookAuthor: d['bookAuthor'] as String? ?? '',
        coverUrl: d['coverUrl'] as String?,
        processedAt: _date(d['processedAt']),
        processedBy: d['processedBy'] as String?,
        rejectionReason: d['rejectionReason'] as String?,
        reservationId: d['reservationId'] as String?,
      );
}

class IssuedBookModel {
  const IssuedBookModel({
    required this.id,
    required this.studentId,
    required this.bookId,
    required this.status,
    required this.issuedAt,
    required this.dueAt,
    this.studentName = '',
    this.bookTitle = '',
    this.bookAuthor = '',
    this.coverUrl,
    this.returnedAt,
    this.returnedBy,
    this.approvedExtensions = 0,
    this.lastExtensionRequestId,
    this.finePerDay = 10,
    this.fineCurrency = 'PKR',
    this.fineGraceDays = 0,
    this.finesEnabled = true,
    this.finePolicyEvaluatedAt,
  });
  final String id,
      studentId,
      bookId,
      status,
      studentName,
      bookTitle,
      bookAuthor;
  final String? coverUrl;
  final DateTime? issuedAt, dueAt, returnedAt;
  final String? returnedBy;
  final int approvedExtensions;
  final String? lastExtensionRequestId;
  final int finePerDay, fineGraceDays;
  final String fineCurrency;
  final bool finesEnabled;
  final DateTime? finePolicyEvaluatedAt;
  bool get isOverdue => isOverdueAt(DateTime.now());
  bool isOverdueAt(DateTime now) =>
      status == 'active' && dueAt != null && now.isAfter(dueAt!);
  int? get daysRemaining => daysRemainingAt(DateTime.now());
  int? daysRemainingAt(DateTime now) => dueAt?.difference(now).inDays;
  factory IssuedBookModel.fromMap(String id, Map<String, dynamic> d) =>
      IssuedBookModel(
        id: id,
        studentId: d['studentId'] as String? ?? '',
        bookId: d['bookId'] as String? ?? '',
        status: d['status'] as String? ?? 'active',
        issuedAt: _date(d['issuedAt']),
        dueAt: _date(d['dueAt']),
        studentName: d['studentName'] as String? ?? '',
        bookTitle: d['bookTitle'] as String? ?? '',
        bookAuthor: d['bookAuthor'] as String? ?? '',
        coverUrl: d['coverUrl'] as String?,
        returnedAt: _date(d['returnedAt']),
        returnedBy: d['returnedBy'] as String?,
        approvedExtensions: d['approvedExtensions'] as int? ?? 0,
        lastExtensionRequestId: d['lastExtensionRequestId'] as String?,
        finePerDay: d['finePerDay'] as int? ?? 10,
        fineCurrency: d['fineCurrency'] as String? ?? 'PKR',
        fineGraceDays: d['fineGraceDays'] as int? ?? 0,
        finesEnabled: d['finesEnabled'] as bool? ?? true,
        finePolicyEvaluatedAt: _date(d['finePolicyEvaluatedAt']),
      );
}

class FineModel {
  const FineModel({
    required this.id,
    required this.loanId,
    required this.studentId,
    required this.bookId,
    required this.bookTitle,
    required this.studentName,
    required this.effectiveDueAt,
    required this.returnedAt,
    required this.chargeableOverdueDays,
    required this.dailyFineRate,
    required this.amount,
    required this.currency,
    required this.status,
    required this.assessedAt,
    this.paidAt,
    this.paidBy,
    this.paymentReference,
  });
  final String id, loanId, studentId, bookId, bookTitle, studentName;
  final DateTime effectiveDueAt, returnedAt, assessedAt;
  final int chargeableOverdueDays, dailyFineRate, amount;
  final String currency, status;
  final DateTime? paidAt;
  final String? paidBy, paymentReference;

  factory FineModel.fromMap(String id, Map<String, dynamic> d) => FineModel(
    id: id,
    loanId: d['loanId'] as String? ?? id,
    studentId: d['studentId'] as String? ?? '',
    bookId: d['bookId'] as String? ?? '',
    bookTitle: d['bookTitle'] as String? ?? '',
    studentName: d['studentName'] as String? ?? '',
    effectiveDueAt:
        _date(d['effectiveDueAt']) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    returnedAt:
        _date(d['returnedAt']) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    chargeableOverdueDays: d['chargeableOverdueDays'] as int? ?? 0,
    dailyFineRate: d['dailyFineRate'] as int? ?? 0,
    amount: d['amount'] as int? ?? 0,
    currency: d['currency'] as String? ?? 'PKR',
    status: d['status'] as String? ?? 'unpaid',
    assessedAt:
        _date(d['assessedAt']) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    paidAt: _date(d['paidAt']),
    paidBy: d['paidBy'] as String?,
    paymentReference: d['paymentReference'] as String?,
  );
}

class ReservationModel {
  const ReservationModel({
    required this.id,
    required this.studentId,
    required this.bookId,
    required this.status,
    required this.queueOrder,
    this.studentName = '',
    this.studentEmail = '',
    this.bookTitle = '',
    this.bookAuthor = '',
    this.coverUrl,
    this.reservedAt,
    this.availableAt,
    this.claimDeadline,
    this.cancelledAt,
    this.linkedRequestId,
  });
  final String id, studentId, bookId, status;
  final int queueOrder;
  final String studentName, studentEmail, bookTitle, bookAuthor;
  final String? coverUrl, linkedRequestId;
  final DateTime? reservedAt, availableAt, claimDeadline, cancelledAt;
  factory ReservationModel.fromMap(String id, Map<String, dynamic> d) =>
      ReservationModel(
        id: id,
        studentId: d['studentId'] as String? ?? '',
        bookId: d['bookId'] as String? ?? '',
        status: d['status'] as String? ?? 'waiting',
        queueOrder: d['queueOrder'] as int? ?? 0,
        studentName: d['studentName'] as String? ?? '',
        studentEmail: d['studentEmail'] as String? ?? '',
        bookTitle: d['bookTitle'] as String? ?? '',
        bookAuthor: d['bookAuthor'] as String? ?? '',
        coverUrl: d['coverUrl'] as String?,
        reservedAt: _date(d['reservedAt']),
        availableAt: _date(d['availableAt']),
        claimDeadline: _date(d['claimDeadline']),
        cancelledAt: _date(d['cancelledAt']),
        linkedRequestId: d['linkedRequestId'] as String?,
      );
}

class ExtensionRequestModel {
  const ExtensionRequestModel({
    required this.id,
    required this.loanId,
    required this.studentId,
    required this.bookId,
    required this.status,
    required this.currentDueAt,
    required this.durationDays,
    this.studentName = '',
    this.bookTitle = '',
    this.reason,
    this.rejectionReason,
    this.requestedAt,
    this.processedAt,
    this.processedBy,
    this.approvedDueAt,
  });
  final String id, loanId, studentId, bookId, status, studentName, bookTitle;
  final int durationDays;
  final String? reason, rejectionReason, processedBy;
  final DateTime? currentDueAt, requestedAt, processedAt, approvedDueAt;
  factory ExtensionRequestModel.fromMap(String id, Map<String, dynamic> d) =>
      ExtensionRequestModel(
        id: id,
        loanId: d['loanId'] as String? ?? '',
        studentId: d['studentId'] as String? ?? '',
        bookId: d['bookId'] as String? ?? '',
        status: d['status'] as String? ?? 'pending',
        currentDueAt: _date(d['currentDueAt']),
        durationDays: d['durationDays'] as int? ?? 0,
        studentName: d['studentName'] as String? ?? '',
        bookTitle: d['bookTitle'] as String? ?? '',
        reason: d['reason'] as String?,
        rejectionReason: d['rejectionReason'] as String?,
        requestedAt: _date(d['requestedAt']),
        processedAt: _date(d['processedAt']),
        processedBy: d['processedBy'] as String?,
        approvedDueAt: _date(d['approvedDueAt']),
      );
}

class LibraryNotificationModel {
  const LibraryNotificationModel({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.isRead,
    this.studentId = '',
    this.eventId,
    this.createdAt,
  });
  final String id, type, title, body;
  final bool isRead;
  final String studentId;
  final String? eventId;
  final DateTime? createdAt;
  factory LibraryNotificationModel.fromMap(String id, Map<String, dynamic> d) =>
      LibraryNotificationModel(
        id: id,
        type: d['type'] as String? ?? '',
        title: d['title'] as String? ?? '',
        body: d['body'] as String? ?? '',
        isRead: d['isRead'] as bool? ?? false,
        studentId: d['studentId'] as String? ?? '',
        eventId: d['eventId'] as String?,
        createdAt: _date(d['createdAt']),
      );
}

class LibrarySettingsModel {
  const LibrarySettingsModel({
    this.maxActiveLoans = 3,
    this.loanDurationDays = 14,
    this.adminApprovalRequired = true,
    this.maxActiveReservations = 3,
    this.reservationClaimHours = 24,
    this.extensionDurationDays = 7,
    this.maxExtensionsPerLoan = 1,
    this.allowOverdueExtensions = false,
    this.blockExtensionWhenReserved = true,
    this.finePerDay = 10,
    this.fineCurrency = 'PKR',
    this.fineGraceDays = 0,
    this.finesEnabled = true,
    this.blockBorrowingWithUnpaidFines = false,
  });
  final int maxActiveLoans, loanDurationDays;
  final bool adminApprovalRequired;
  final int maxActiveReservations, reservationClaimHours;
  final int extensionDurationDays, maxExtensionsPerLoan;
  final bool allowOverdueExtensions, blockExtensionWhenReserved;
  final int finePerDay, fineGraceDays;
  final String fineCurrency;
  final bool finesEnabled, blockBorrowingWithUnpaidFines;
  factory LibrarySettingsModel.fromMap(Map<String, dynamic>? d) =>
      LibrarySettingsModel(
        maxActiveLoans: d?['maxActiveLoans'] as int? ?? 3,
        loanDurationDays: d?['loanDurationDays'] as int? ?? 14,
        adminApprovalRequired: d?['adminApprovalRequired'] as bool? ?? true,
        maxActiveReservations: d?['maxActiveReservations'] as int? ?? 3,
        reservationClaimHours: d?['reservationClaimHours'] as int? ?? 24,
        extensionDurationDays: d?['extensionDurationDays'] as int? ?? 7,
        maxExtensionsPerLoan: d?['maxExtensionsPerLoan'] as int? ?? 1,
        allowOverdueExtensions: d?['allowOverdueExtensions'] as bool? ?? false,
        blockExtensionWhenReserved:
            d?['blockExtensionWhenReserved'] as bool? ?? true,
        finePerDay: d?['finePerDay'] as int? ?? 10,
        fineCurrency: d?['fineCurrency'] as String? ?? 'PKR',
        fineGraceDays: d?['fineGraceDays'] as int? ?? 0,
        finesEnabled: d?['finesEnabled'] as bool? ?? true,
        blockBorrowingWithUnpaidFines:
            d?['blockBorrowingWithUnpaidFines'] as bool? ?? false,
      );
  Map<String, dynamic> toMap() => {
    'maxActiveLoans': maxActiveLoans,
    'loanDurationDays': loanDurationDays,
    'adminApprovalRequired': adminApprovalRequired,
    'maxActiveReservations': maxActiveReservations,
    'reservationClaimHours': reservationClaimHours,
    'extensionDurationDays': extensionDurationDays,
    'maxExtensionsPerLoan': maxExtensionsPerLoan,
    'allowOverdueExtensions': allowOverdueExtensions,
    'blockExtensionWhenReserved': blockExtensionWhenReserved,
    'finePerDay': finePerDay,
    'fineCurrency': fineCurrency,
    'fineGraceDays': fineGraceDays,
    'finesEnabled': finesEnabled,
    'blockBorrowingWithUnpaidFines': blockBorrowingWithUnpaidFines,
    'updatedAt': FieldValue.serverTimestamp(),
  };
}
