import 'dart:async';

import 'package:smart_library/models/book_model.dart';
import 'package:smart_library/models/library_models.dart';
import 'package:smart_library/models/user_model.dart';
import 'package:smart_library/services/borrowing_service.dart';
import 'package:smart_library/services/extension_service.dart';
import 'package:smart_library/services/reservation_service.dart';
import 'package:smart_library/services/fine_service.dart';

import 'test_stream.dart';

class FakeBorrowingService implements BorrowingServiceApi {
  FakeBorrowingService({this.emitLoanStream = true});

  final bool emitLoanStream;
  final loans = TestValueStream<List<IssuedBookModel>>([]);
  final requests = TestValueStream<List<IssueRequestModel>>([]);
  final settingsValue = TestValueStream(const LibrarySettingsModel());
  int requestCalls = 0;
  int cancelRequestCalls = 0;
  Future<void> Function()? onCreateRequest;

  @override
  Stream<List<IssueRequestModel>> requestsFor(String uid) => requests.stream;
  @override
  Stream<List<IssuedBookModel>> loansFor(String uid) =>
      emitLoanStream ? loans.stream : const Stream.empty();
  @override
  Stream<List<IssueRequestModel>> allRequests() => requests.stream;
  @override
  Stream<List<IssuedBookModel>> allLoans() => loans.stream;
  @override
  Stream<IssuedBookModel?> loanById(String uid, String id) => Stream.value(
    loans.value
        .where((loan) => loan.id == id && loan.studentId == uid)
        .firstOrNull,
  );
  @override
  Stream<int> pendingCount() => Stream.value(
    requests.value.where((request) => request.status == 'pending').length,
  );
  @override
  Future<LibrarySettingsModel> settings() async => settingsValue.value;
  @override
  Stream<LibrarySettingsModel> settingsStream() => settingsValue.stream;
  @override
  Future<void> createRequest({
    required BookModel book,
    required UserModel student,
  }) async {
    requestCalls++;
    await onCreateRequest?.call();
  }

  @override
  Future<void> cancelRequest(IssueRequestModel request, String uid) async {
    cancelRequestCalls++;
  }

  @override
  Future<void> decide(
    IssueRequestModel request, {
    required String adminId,
    required bool approve,
    String? reason,
  }) async {}
  @override
  Future<void> returnBook(IssuedBookModel loan, String adminId) async {}
  @override
  Future<void> syncPendingFineRecords() async {}
  @override
  Future<void> saveSettings(LibrarySettingsModel value) async {}

  Future<void> dispose() async {
    await loans.dispose();
    await requests.dispose();
    await settingsValue.dispose();
  }
}

class FakeReservationService implements ReservationServiceApi {
  final reservations = TestValueStream<List<ReservationModel>>([]);
  final notifications = TestValueStream<List<LibraryNotificationModel>>([]);
  final Map<String, TestValueStream<int>> unreadCounts = {};
  final Map<String, TestValueStream<ReservationModel?>> reservationDetails = {};
  Future<void> Function(ReservationModel reservation)? onClaim;
  int reserveCalls = 0;
  int claimCalls = 0;
  int cancelCalls = 0;
  int markAllCalls = 0;

  @override
  Stream<List<ReservationModel>> forStudent(String uid) => reservations.stream;
  @override
  Stream<List<ReservationModel>> all({String? status}) => reservations.stream;
  @override
  Stream<ReservationModel?> reservationById(String uid, String id) =>
      reservationDetails
          .putIfAbsent(
            id,
            () => TestValueStream<ReservationModel?>(
              reservations.value
                  .where((item) => item.id == id && item.studentId == uid)
                  .firstOrNull,
            ),
          )
          .stream;
  @override
  Future<void> reserve({
    required BookModel book,
    required UserModel student,
  }) async {
    reserveCalls++;
  }

  @override
  Future<String> claim(ReservationModel reservation, UserModel student) async {
    claimCalls++;
    await onClaim?.call(reservation);
    return 'request-${reservation.id}';
  }

  @override
  Future<void> cancel(ReservationModel reservation, String uid) async {
    cancelCalls++;
  }

  @override
  Future<void> adminCancel(ReservationModel value, String adminId) async {}
  @override
  Future<void> expireClaim(ReservationModel value) async {}
  @override
  Future<void> processExpired({required String adminId}) async {}
  @override
  Stream<List<LibraryNotificationModel>> notificationsFor(String uid) =>
      notifications.stream;
  TestValueStream<int> unreadFor(String uid) =>
      unreadCounts.putIfAbsent(uid, () => TestValueStream(0));
  @override
  Stream<int> unreadCount(String uid) => unreadFor(uid).stream;
  @override
  Future<void> markRead(
    LibraryNotificationModel notification,
    String uid,
  ) async {
    notifications.emit(
      notifications.value
          .map(
            (item) => item.id == notification.id
                ? LibraryNotificationModel(
                    id: item.id,
                    type: item.type,
                    title: item.title,
                    body: item.body,
                    isRead: true,
                    studentId: item.studentId,
                    eventId: item.eventId,
                    createdAt: item.createdAt,
                  )
                : item,
          )
          .toList(),
    );
    unreadFor(uid)
        .emit(notifications.value.where((item) => !item.isRead).length);
  }

  @override
  Future<void> markAllRead(String uid) async {
    markAllCalls++;
    notifications.emit(
      notifications.value
          .map(
            (item) => LibraryNotificationModel(
              id: item.id,
              type: item.type,
              title: item.title,
              body: item.body,
              isRead: true,
              studentId: item.studentId,
              eventId: item.eventId,
              createdAt: item.createdAt,
            ),
          )
          .toList(),
    );
    unreadFor(uid).emit(0);
  }

  @override
  Future<void> syncDueNotifications(String uid) async {}

  Future<void> dispose() async {
    await reservations.dispose();
    await notifications.dispose();
    for (final value in unreadCounts.values) {
      await value.dispose();
    }
    for (final value in reservationDetails.values) {
      await value.dispose();
    }
  }
}

class FakeExtensionService implements ExtensionServiceApi {
  final extensions = TestValueStream<List<ExtensionRequestModel>>([]);
  final Map<String, TestValueStream<ExtensionRequestModel?>> details = {};
  int createCalls = 0;
  int cancelCalls = 0;

  @override
  Stream<List<ExtensionRequestModel>> forStudent(String uid) =>
      extensions.stream;
  @override
  Stream<List<ExtensionRequestModel>> all({String? status}) =>
      extensions.stream;
  @override
  Stream<ExtensionRequestModel?> requestById(String uid, String id) => details
      .putIfAbsent(
        id,
        () => TestValueStream<ExtensionRequestModel?>(
          extensions.value
              .where((item) => item.id == id && item.studentId == uid)
              .firstOrNull,
        ),
      )
      .stream;
  @override
  Future<void> create({
    required IssuedBookModel loan,
    required UserModel student,
    String? reason,
  }) async {
    createCalls++;
  }

  @override
  Future<void> cancel(ExtensionRequestModel request, String uid) async {
    cancelCalls++;
  }

  @override
  Future<void> decide(
    ExtensionRequestModel request, {
    required String adminId,
    required bool approve,
    String? reason,
  }) async {}

  Future<void> dispose() async {
    await extensions.dispose();
    for (final value in details.values) {
      await value.dispose();
    }
  }
}

class FakeFineService implements FineServiceApi {
  final values = TestValueStream<List<FineModel>>([]);
  final balances = <String, TestValueStream<Map<String, int>>>{};
  int payments = 0;
  Object? paymentError;
  @override
  Stream<List<FineModel>> forStudent(String uid) => values.stream.map(
    (items) => items.where((fine) => fine.studentId == uid).toList(),
  );
  @override
  Stream<List<FineModel>> all({String? status}) => values.stream.map(
    (items) =>
        items.where((fine) => status == null || fine.status == status).toList(),
  );
  @override
  Stream<FineModel?> fineById(String uid, String id) => values.stream.map(
    (items) => items
        .where((fine) => fine.id == id && fine.studentId == uid)
        .firstOrNull,
  );
  TestValueStream<Map<String, int>> balanceFor(String uid) =>
      balances.putIfAbsent(uid, () => TestValueStream(const {}));
  @override
  Stream<Map<String, int>> outstandingByCurrency(String uid) =>
      balanceFor(uid).stream;
  @override
  Future<void> recordPayment(
    FineModel fine,
    String adminId, {
    String? reference,
  }) async {
    payments++;
    if (paymentError != null) throw paymentError!;
  }

  Future<void> dispose() async {
    await values.dispose();
    for (final value in balances.values) {
      await value.dispose();
    }
  }
}
