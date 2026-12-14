import 'package:flutter/foundation.dart';

import '../models/book_model.dart';
import '../models/library_models.dart';
import '../models/user_model.dart';
import '../services/borrowing_service.dart';
import '../services/reservation_service.dart';
import '../services/extension_service.dart';
import '../services/fine_service.dart';

class BorrowingProvider extends ChangeNotifier {
  BorrowingProvider({
    BorrowingServiceApi? service,
    ReservationServiceApi? reservations,
    ExtensionServiceApi? extensions,
    FineServiceApi? fineService,
  }) : _service = service ?? BorrowingService(),
       _fines = fineService,
       _reservations = reservations ?? ReservationService(),
       _extensions = extensions ?? ExtensionService();
  final BorrowingServiceApi _service;
  final ReservationServiceApi _reservations;
  final ExtensionServiceApi _extensions;
  FineServiceApi? _fines;
  FineServiceApi get _fineService => _fines ??= FineService();

  Stream<List<IssueRequestModel>> requestsFor(String uid) =>
      _service.requestsFor(uid);
  Stream<List<IssuedBookModel>> loansFor(String uid) => _service.loansFor(uid);
  Stream<List<IssueRequestModel>> allRequests() => _service.allRequests();
  Stream<List<IssuedBookModel>> allLoans() => _service.allLoans();
  Stream<IssuedBookModel?> loanById(String uid, String id) =>
      _service.loanById(uid, id);
  Stream<int> pendingCount() => _service.pendingCount();
  Future<LibrarySettingsModel> settings() => _service.settings();
  Stream<LibrarySettingsModel> settingsStream() => _service.settingsStream();
  Future<void> createRequest({
    required BookModel book,
    required UserModel student,
  }) => _service.createRequest(book: book, student: student);
  Future<void> cancelRequest(IssueRequestModel request, String uid) =>
      _service.cancelRequest(request, uid);
  Future<void> decide(
    IssueRequestModel request, {
    required String adminId,
    required bool approve,
    String? reason,
  }) => _service.decide(
    request,
    adminId: adminId,
    approve: approve,
    reason: reason,
  );
  Future<void> returnBook(IssuedBookModel loan, String adminId) =>
      _service.returnBook(loan, adminId);
  Future<void> syncPendingFineRecords() => _service.syncPendingFineRecords();
  Future<void> saveSettings(LibrarySettingsModel settings) =>
      _service.saveSettings(settings);

  Stream<List<FineModel>> finesFor(String uid) => _fineService.forStudent(uid);
  Stream<List<FineModel>> allFines({String? status}) =>
      _fineService.all(status: status);
  Stream<FineModel?> fineById(String uid, String id) =>
      _fineService.fineById(uid, id);
  Stream<Map<String, int>> fineBalanceFor(String uid) =>
      _fineService.outstandingByCurrency(uid);
  Future<void> recordFinePayment(
    FineModel fine,
    String adminId, {
    String? reference,
  }) => _fineService.recordPayment(fine, adminId, reference: reference);

  Stream<List<ReservationModel>> reservationsFor(String uid) =>
      _reservations.forStudent(uid);
  Stream<List<ReservationModel>> allReservations({String? status}) =>
      _reservations.all(status: status);
  Stream<ReservationModel?> reservationById(String uid, String id) =>
      _reservations.reservationById(uid, id);
  Future<void> reserve({required BookModel book, required UserModel student}) =>
      _reservations.reserve(book: book, student: student);
  Future<String> claimReservation(ReservationModel value, UserModel student) =>
      _reservations.claim(value, student);
  Future<void> cancelReservation(ReservationModel value, String uid) =>
      _reservations.cancel(value, uid);
  Future<void> adminCancelReservation(ReservationModel value, String adminId) =>
      _reservations.adminCancel(value, adminId);
  Future<void> processExpiredReservations(String adminId) =>
      _reservations.processExpired(adminId: adminId);
  Future<void> expireReservation(ReservationModel value) =>
      _reservations.expireClaim(value);
  Stream<List<ExtensionRequestModel>> extensionsFor(String uid) =>
      _extensions.forStudent(uid);
  Stream<List<ExtensionRequestModel>> allExtensions({String? status}) =>
      _extensions.all(status: status);
  Stream<ExtensionRequestModel?> extensionById(String uid, String id) =>
      _extensions.requestById(uid, id);
  Future<void> requestExtension({
    required IssuedBookModel loan,
    required UserModel student,
    String? reason,
  }) => _extensions.create(loan: loan, student: student, reason: reason);
  Future<void> cancelExtension(ExtensionRequestModel request, String uid) =>
      _extensions.cancel(request, uid);
  Future<void> decideExtension(
    ExtensionRequestModel request, {
    required String adminId,
    required bool approve,
    String? reason,
  }) => _extensions.decide(
    request,
    adminId: adminId,
    approve: approve,
    reason: reason,
  );
  Stream<List<LibraryNotificationModel>> notificationsFor(String uid) =>
      _reservations.notificationsFor(uid);
  Stream<int> unreadCount(String uid) => _reservations.unreadCount(uid);
  Future<void> markNotificationRead(
    LibraryNotificationModel item,
    String uid,
  ) => _reservations.markRead(item, uid);
  Future<void> markAllNotificationsRead(String uid) =>
      _reservations.markAllRead(uid);
  Future<void> syncDueNotifications(String uid) =>
      _reservations.syncDueNotifications(uid);
}
