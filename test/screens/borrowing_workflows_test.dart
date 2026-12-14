import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:smart_library/models/book_model.dart';
import 'package:smart_library/models/library_models.dart';
import 'package:smart_library/models/user_model.dart';
import 'package:smart_library/providers/auth_provider.dart';
import 'package:smart_library/providers/borrowing_provider.dart';
import 'package:smart_library/screens/student/book_details_screen.dart';
import 'package:smart_library/screens/student/my_books_screen.dart';
import 'package:smart_library/screens/student/notifications_screen.dart';
import 'package:smart_library/services/auth_service.dart';
import 'package:smart_library/widgets/student_notification_bell.dart';
import 'package:smart_library/utils/library_clock.dart';

import '../support/fake_borrowing_services.dart';
import '../support/test_stream.dart';

void main() {
  late FakeBorrowingService borrowing;
  late FakeReservationService reservations;
  late FakeExtensionService extensions;
  late BorrowingProvider provider;

  setUp(() {
    borrowing = FakeBorrowingService();
    reservations = FakeReservationService();
    extensions = FakeExtensionService();
    provider = BorrowingProvider(
      service: borrowing,
      reservations: reservations,
      extensions: extensions,
    );
  });

  tearDown(() async {
    provider.dispose();
    await borrowing.dispose();
    await reservations.dispose();
    await extensions.dispose();
  });

  testWidgets('empty My Books state offers catalog discovery', (tester) async {
    await _pumpMyBooks(tester, provider);
    expect(find.text('Your reading starts here'), findsOneWidget);
    expect(find.text('Browse catalog'), findsOneWidget);
    expect(find.byIcon(Icons.auto_stories_outlined), findsOneWidget);
  });

  testWidgets('returned history is compact, separated and uses returnedAt', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    borrowing.loans.emit([
      _loan(
        'history-1',
        'book-1',
        DateTime(2030, 12, 23),
        status: 'returned',
        returnedAt: DateTime(2030, 12, 10),
      ),
      _loan(
        'history-2',
        'book-2',
        DateTime(2030, 12, 24),
        status: 'returned',
        returnedAt: DateTime(2030, 12, 11),
      ),
    ]);
    await _pumpMyBooks(tester, provider);

    expect(find.text('Returned Tue, Dec 10'), findsOneWidget);
    expect(find.text('Returned Wed, Dec 11'), findsOneWidget);
    expect(find.textContaining('Dec 23'), findsNothing);
    expect(find.byTooltip('Request extension'), findsNothing);
    final cards = find.byType(Card);
    expect(cards, findsNWidgets(2));
    final firstSurface = find.descendant(
      of: cards.at(0),
      matching: find.byType(Material),
    );
    final secondSurface = find.descendant(
      of: cards.at(1),
      matching: find.byType(Material),
    );
    final firstRect = tester.getRect(firstSurface.first);
    final secondRect = tester.getRect(secondSurface.first);
    expect(secondRect.top - firstRect.bottom, greaterThanOrEqualTo(8));
    expect(firstRect.height, lessThan(120));
    expect(tester.takeException(), isNull);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('empty notifications state explains where updates appear', (
    tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<BorrowingProvider>.value(
        value: provider,
        child: MaterialApp(home: NotificationsScreen(profile: _student())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('You’re all caught up'), findsOneWidget);
    expect(
      find.textContaining('requests, reservations and fines'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
  });

  testWidgets('zero-copy eligible book offers reservation and submits it', (
    tester,
  ) async {
    final profile = _student();
    final auth = AuthProvider(service: _FakeAuthRepository(profile));
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: provider),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: BookDetailsScreen(
              book: BookModel(
                id: 'b1',
                title: 'Reserved title',
                author: 'Author',
                category: 'Other',
                totalCopies: 1,
                availableCopies: 0,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Reserve book'));
    expect(find.text('Reserve book'), findsOneWidget);
    await tester.tap(find.text('Reserve book'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reserve'));
    await tester.pumpAndSettle();
    expect(reservations.reserveCalls, 1);
    expect(find.text('Reservation added to the queue.'), findsOneWidget);
  });

  testWidgets(
    'request progress prevents duplicate submissions until confirmed',
    (tester) async {
      final profile = _student();
      final auth = AuthProvider(service: _FakeAuthRepository(profile));
      addTearDown(auth.dispose);
      final completion = Completer<void>();
      borrowing.onCreateRequest = () => completion.future;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: auth),
            ChangeNotifierProvider.value(value: provider),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: BookDetailsScreen(
                book: BookModel(
                  id: 'b-request',
                  title: 'Request title',
                  author: 'Author',
                  category: 'Other',
                  totalCopies: 1,
                  availableCopies: 1,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Request book'));
      await _pumpRequestSheet(tester);
      await tester.tap(find.text('Confirm request'));
      await tester.pump();
      expect(find.text('Sending your request securely…'), findsOneWidget);
      expect(borrowing.requestCalls, 1);
      final submittingButton = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Sending…'),
          matching: find.byType(FilledButton),
        ),
      );
      expect(submittingButton.onPressed, isNull);
      await tester.tap(find.text('Sending…'), warnIfMissed: false);
      await tester.pump();
      expect(borrowing.requestCalls, 1);

      completion.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.text('Request sent. A librarian will review it.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Done'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        find.text('Request sent. It will not reserve a copy until approved.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('reservation UI reacts waiting → ready → claimed → fulfilled', (
    tester,
  ) async {
    final waiting = _reservation('res-1', 'waiting');
    reservations.reservations.emit([waiting]);
    await _pumpMyBooks(tester, provider);
    expect(find.textContaining('WAITING'), findsOneWidget);
    expect(find.byTooltip('Cancel reservation'), findsOneWidget);
    expect(find.text('Claim Reservation'), findsNothing);

    final ready = _reservation(
      'res-1',
      'ready',
      deadline: DateTime.now().add(const Duration(hours: 8)),
    );
    reservations.reservations.emit([ready]);
    await tester.pumpAndSettle();
    expect(find.textContaining('READY'), findsOneWidget);
    expect(find.text('Claim Reservation'), findsOneWidget);
    expect(find.byTooltip('Cancel reservation'), findsOneWidget);
    expect(find.textContaining('Claim by'), findsOneWidget);

    reservations.onClaim = (_) async {
      reservations.reservations.emit([
        _reservation('res-1', 'claimed', linkedRequestId: 'request-res-1'),
      ]);
      borrowing.requests.emit([_request('request-res-1', 'pending', 'res-1')]);
    };
    await tester.tap(find.text('Claim Reservation'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 20));
    expect(reservations.claimCalls, 1);
    expect(find.textContaining('Request request-res-1'), findsOneWidget);
    expect(
      find.text('Reservation claim · waiting for librarian approval'),
      findsOneWidget,
    );

    borrowing.requests.emit([_request('request-res-1', 'approved', 'res-1')]);
    await tester.pumpAndSettle();
    expect(find.textContaining('FULFILLED'), findsOneWidget);
    expect(find.text('Claim Reservation'), findsNothing);
  });

  testWidgets('ready reservation action remains usable on a narrow screen', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    reservations.reservations.emit([
      ReservationModel(
        id: 'res-narrow',
        studentId: 's1',
        bookId: 'b1',
        bookTitle: 'A Very Long Book Title That Must Wrap Without Hiding the Claim Action',
        status: 'ready',
        queueOrder: 1,
        claimDeadline: DateTime.now().add(const Duration(hours: 8)),
      ),
    ]);
    await tester.pumpWidget(
      ChangeNotifierProvider<BorrowingProvider>.value(
        value: provider,
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.25)),
            child: child!,
          ),
          home: Scaffold(body: MyBooksScreen(profile: _student())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Claim Reservation'), findsOneWidget);
    expect(find.textContaining('A Very Long Book Title'), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
    'claim control disables repeat taps while transaction is running',
    (tester) async {
      reservations.reservations.emit([_reservation('res-busy', 'ready')]);
      final gate = Completer<void>();
      reservations.onClaim = (_) => gate.future;
      await _pumpMyBooks(tester, provider);
      await tester.tap(find.text('Claim Reservation'));
      await tester.pump();
      expect(reservations.claimCalls, 1);
      expect(find.text('Claim Reservation'), findsNothing);
      gate.complete();
      await tester.pumpAndSettle();
      expect(reservations.claimCalls, 1);
    },
  );

  testWidgets(
    'expired and cancelled reservations are visible but not claimable',
    (tester) async {
      reservations.reservations.emit([
        _reservation('res-expired', 'expired'),
        _reservation('res-cancelled', 'cancelled'),
      ]);
      await _pumpMyBooks(tester, provider);
      expect(find.textContaining('EXPIRED'), findsOneWidget);
      expect(find.textContaining('CANCELLED'), findsOneWidget);
      expect(find.text('Claim Reservation'), findsNothing);
      expect(find.byTooltip('Cancel reservation'), findsNothing);
    },
  );

  testWidgets('extension eligibility and decisions are reflected live', (
    tester,
  ) async {
    final dueSoon = DateTime.now().add(const Duration(days: 5));
    borrowing.loans.emit([
      _loan('loan-ok', 'b1', dueSoon),
      _loan(
        'loan-overdue',
        'b2',
        DateTime.now().subtract(const Duration(days: 1)),
      ),
      _loan('loan-waiting', 'b3', dueSoon),
      _loan('loan-limit', 'b4', dueSoon, approvedExtensions: 1),
    ]);
    reservations.reservations.emit([
      _reservation('res-waiting', 'waiting', bookId: 'b3'),
    ]);
    await _pumpMyBooks(tester, provider);
    expect(find.text('Loan loan-ok'), findsOneWidget);
    expect(find.byTooltip('Request extension'), findsOneWidget);
    expect(find.text('Loan loan-overdue'), findsOneWidget);
    expect(find.text('Loan loan-waiting'), findsOneWidget);
    expect(find.text('Loan loan-limit'), findsOneWidget);
    expect(find.byTooltip('Request extension'), findsOneWidget);

    await tester.tap(find.byTooltip('Request extension'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send request'));
    await tester.pumpAndSettle();
    expect(extensions.createCalls, 1);
    final pending = _extension('ext-1', 'loan-ok', 'pending');
    extensions.extensions.emit([pending]);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('Extension request pending'), findsOneWidget);
    expect(find.byTooltip('Request extension'), findsNothing);

    borrowing.loans.emit([
      _loan(
        'loan-ok',
        'b1',
        DateTime.now().add(const Duration(days: 12)),
        approvedExtensions: 1,
      ),
    ]);
    extensions.extensions.emit([
      _extension(
        'ext-1',
        'loan-ok',
        'approved',
        approvedDue: DateTime.now().add(const Duration(days: 12)),
      ),
    ]);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 20));
    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.textContaining('APPROVED'), findsOneWidget);
    expect(find.textContaining('New due date'), findsOneWidget);

    extensions.extensions.emit([
      _extension('ext-1', 'loan-ok', 'rejected', rejection: 'Policy limit'),
    ]);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.textContaining('REJECTED'), findsOneWidget);
    expect(find.textContaining('Policy limit'), findsOneWidget);
  });

  testWidgets('fixed clock drives due-soon and overdue extension eligibility', (
    tester,
  ) async {
    final fixedNow = DateTime(2030, 1, 10, 12);
    borrowing.loans.emit([
      _loan('loan-due-soon', 'b-soon', fixedNow.add(const Duration(days: 2))),
      _loan(
        'loan-overdue',
        'b-late',
        fixedNow.subtract(const Duration(days: 1)),
      ),
    ]);
    await _pumpMyBooks(tester, provider, clock: () => fixedNow);
    expect(find.textContaining('2 days remaining'), findsOneWidget);
    expect(find.textContaining('Overdue'), findsOneWidget);
    expect(find.byTooltip('Request extension'), findsOneWidget);
  });

  testWidgets(
    'bell count reacts, hides zero, switches account, and opens notifications',
    (tester) async {
      var opened = 0;
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            home: Scaffold(
              body: StudentNotificationBell(
                profile: _student(),
                onPressed: () => opened++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
      reservations.unreadFor('s1').emit(1);
      await tester.pumpAndSettle();
      expect(find.text('1'), findsOneWidget);
      reservations.unreadFor('s1').emit(4);
      await tester.pumpAndSettle();
      expect(find.text('4'), findsOneWidget);
      await tester.tap(find.byTooltip('4 unread notifications'));
      expect(opened, 1);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            home: Scaffold(
              body: StudentNotificationBell(
                profile: _student(uid: 's2'),
                onPressed: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
    },
  );

  testWidgets(
    'notification actions mark read and open live reservation details',
    (tester) async {
      final ready = _reservation('res-notify', 'ready');
      reservations.reservations.emit([ready]);
      reservations.reservationDetails['res-notify'] = TestValueStream(ready);
      reservations.notifications.emit([
        LibraryNotificationModel(
          id: 'notif-ready',
          studentId: 's1',
          type: 'reservation_ready',
          title: 'Book ready to claim',
          body: 'Your reservation can be claimed.',
          eventId: 'res-notify',
          isRead: false,
        ),
      ]);
      reservations.unreadFor('s1').emit(1);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(home: NotificationsScreen(profile: _student())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Book ready to claim'));
      await tester.pumpAndSettle();
      expect(find.text('Reservation details'), findsOneWidget);
      expect(find.text('Reservation status: READY'), findsOneWidget);
      expect(find.text('Claim Reservation'), findsOneWidget);
      expect(reservations.notifications.value.single.isRead, isTrue);
    },
  );

  testWidgets('mark all read clears notification list unread state', (
    tester,
  ) async {
    reservations.notifications.emit([
      _notification('n1', 'reservation_ready'),
      _notification('n2', 'extension_rejected'),
    ]);
    reservations.unreadFor('s1').emit(2);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(home: NotificationsScreen(profile: _student())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mark all as read'), findsOneWidget);
    await tester.tap(find.text('Mark all as read'));
    await tester.pumpAndSettle();
    expect(reservations.markAllCalls, 1);
    expect(reservations.unreadFor('s1').value, 0);
    expect(find.text('Mark all as read'), findsNothing);
  });

  testWidgets('notifications fit a narrow screen at larger text scale', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    reservations.notifications.emit([
      LibraryNotificationModel(
        id: 'n-responsive',
        studentId: 's1',
        type: 'borrowing_approved',
        title: 'A long library notification title that wraps safely',
        body: 'A longer notification body should remain readable and tappable on a narrow phone display.',
        eventId: 'loan-responsive',
        isRead: false,
      ),
    ]);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.4)),
            child: child!,
          ),
          home: NotificationsScreen(profile: _student()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mark all as read'), findsOneWidget);
    expect(find.textContaining('longer notification body'), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('expired reservation notification opens safe expired details', (
    tester,
  ) async {
    final expired = _reservation('res-old', 'expired');
    reservations.reservationDetails['res-old'] = TestValueStream(expired);
    reservations.notifications.emit([
      LibraryNotificationModel(
        id: 'notif-old',
        studentId: 's1',
        type: 'reservation_expired',
        title: 'Reservation expired',
        body: 'The claim window ended.',
        eventId: 'res-old',
        isRead: true,
      ),
    ]);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(home: NotificationsScreen(profile: _student())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reservation expired'));
    await tester.pumpAndSettle();
    expect(find.text('Reservation status: EXPIRED'), findsOneWidget);
    expect(find.textContaining('claim window has ended'), findsOneWidget);
    expect(find.text('Claim Reservation'), findsNothing);
  });

  testWidgets('extension notification opens actual request and loan state', (
    tester,
  ) async {
    final extension = _extension(
      'ext-route',
      'loan-route',
      'rejected',
      rejection: 'Not eligible',
    );
    extensions.extensions.emit([extension]);
    borrowing.loans.emit([
      _loan('loan-route', 'b1', DateTime.now().add(const Duration(days: 3))),
    ]);
    extensions.details['ext-route'] = TestValueStream(extension);
    reservations.notifications.emit([
      LibraryNotificationModel(
        id: 'notif-extension',
        studentId: 's1',
        type: 'extension_rejected',
        title: 'Extension declined',
        body: 'The request was declined.',
        eventId: 'ext-route',
        isRead: true,
      ),
    ]);
    await tester.pumpWidget(
      MultiProvider(
        providers: [ChangeNotifierProvider.value(value: provider)],
        child: MaterialApp(home: NotificationsScreen(profile: _student())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Extension declined'));
    await tester.pumpAndSettle();
    expect(find.text('Extension request: REJECTED'), findsOneWidget);
    expect(find.text('Loan status: ACTIVE'), findsOneWidget);
    expect(find.text('Decision: Not eligible'), findsOneWidget);
  });

  testWidgets('notification screen shows loading and stream errors', (
    tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(home: NotificationsScreen(profile: _student())),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    reservations.notifications.emitError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Notifications could not be loaded.'), findsOneWidget);
  });
}

Future<void> _pumpRequestSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

Future<void> _pumpMyBooks(
  WidgetTester tester,
  BorrowingProvider provider, {
  LibraryClock? clock,
}) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<BorrowingProvider>.value(
      value: provider,
      child: MaterialApp(
        home: Scaffold(
          body: MyBooksScreen(profile: _student(), clock: clock),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

UserModel _student({String uid = 's1'}) => UserModel(
  uid: uid,
  name: 'Student $uid',
  email: '$uid@example.edu',
  registrationNumber: 'REG-$uid',
  department: 'Computing',
  role: 'student',
  isActive: true,
);

ReservationModel _reservation(
  String id,
  String status, {
  String bookId = 'b1',
  DateTime? deadline,
  String? linkedRequestId,
}) => ReservationModel(
  id: id,
  studentId: 's1',
  bookId: bookId,
  bookTitle: 'Book $bookId',
  status: status,
  queueOrder: 1,
  claimDeadline: deadline,
  linkedRequestId: linkedRequestId,
);

IssueRequestModel _request(String id, String status, String reservationId) =>
    IssueRequestModel(
      id: id,
      studentId: 's1',
      bookId: 'b1',
      bookTitle: 'Book b1',
      status: status,
      createdAt: DateTime.now(),
      reservationId: reservationId,
    );

IssuedBookModel _loan(
  String id,
  String bookId,
  DateTime dueAt, {
  int approvedExtensions = 0,
  String status = 'active',
  DateTime? returnedAt,
}) => IssuedBookModel(
  id: id,
  studentId: 's1',
  bookId: bookId,
  bookTitle: 'Loan $id',
  status: status,
  issuedAt: DateTime.now().subtract(const Duration(days: 8)),
  dueAt: dueAt,
  returnedAt: returnedAt,
  approvedExtensions: approvedExtensions,
);

ExtensionRequestModel _extension(
  String id,
  String loanId,
  String status, {
  DateTime? approvedDue,
  String? rejection,
}) => ExtensionRequestModel(
  id: id,
  loanId: loanId,
  studentId: 's1',
  bookId: 'b1',
  bookTitle: 'Book b1',
  status: status,
  currentDueAt: DateTime.now().add(const Duration(days: 5)),
  durationDays: 7,
  approvedDueAt: approvedDue,
  rejectionReason: rejection,
);

LibraryNotificationModel _notification(String id, String type) =>
    LibraryNotificationModel(
      id: id,
      studentId: 's1',
      type: type,
      title: 'Notification $id',
      body: 'Message $id',
      isRead: false,
    );

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository(this.profile);
  final UserModel profile;
  @override
  AuthIdentity? get currentUser =>
      AuthIdentity(uid: profile.uid, email: profile.email);
  @override
  Stream<AuthIdentity?> get authStateChanges => Stream.value(currentUser);
  @override
  Future<UserModel?> loadProfile(String uid) async => profile;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
