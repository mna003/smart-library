import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:smart_library/models/book_model.dart';
import 'package:smart_library/models/library_models.dart';
import 'package:smart_library/models/user_model.dart';
import 'package:smart_library/providers/auth_provider.dart';
import 'package:smart_library/providers/borrowing_provider.dart';
import 'package:smart_library/screens/student/book_details_screen.dart';
import 'package:smart_library/services/auth_service.dart';
import 'package:smart_library/utils/app_theme.dart';
import 'package:smart_library/widgets/book_widgets.dart';

import '../support/fake_borrowing_services.dart';

const _student = UserModel(
  uid: 'student-1',
  name: 'Amina Rahman',
  email: 'amina@example.edu',
  registrationNumber: 'REG-1',
  department: 'Science',
  role: 'student',
  isActive: true,
);
const _book = BookModel(
  id: 'book-1',
  title: 'The Responsive Library Book',
  author: 'A. Writer',
  category: 'Other',
  totalCopies: 4,
  availableCopies: 2,
);

void main() {
  setUpAll(() async {
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    final inter = FontLoader(AppTheme.fontFamily)
      ..addFont(rootBundle.load('assets/fonts/inter/Inter-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/inter/Inter-Medium.ttf'))
      ..addFont(rootBundle.load('assets/fonts/inter/Inter-SemiBold.ttf'))
      ..addFont(rootBundle.load('assets/fonts/inter/Inter-Bold.ttf'));
    await inter.load();
  });
  testWidgets(
    'request opens preview without mutation; cancel leaves service untouched',
    (tester) async {
      final harness = await _mount(tester);
      await tester.tap(find.text('Request book'));
      await _pumpSheet(tester);
      expect(find.text('14 days after approval'), findsOneWidget);
      expect(find.text('Confirm request'), findsOneWidget);
      expect(find.text('Confirm borrowing request'), findsOneWidget);
      expect(find.byType(BookCoverPlaceholder), findsNWidgets(2));
      expect(find.text('Catalog availability'), findsOneWidget);
      expect(find.text('2 of 4 copies'), findsOneWidget);
      expect(find.text('14 days after approval'), findsOneWidget);
      expect(find.text('Up to 3 books'), findsOneWidget);
      expect(find.textContaining('begins only after approval'), findsOneWidget);
      expect(harness.borrowingService.requestCalls, 0);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(harness.borrowingService.requestCalls, 0);
      await harness.dispose();
    },
  );

  testWidgets(
    'confirmation calls secure request once and waits for completion',
    (tester) async {
      final harness = await _mount(tester, theme: AppTheme.darkTheme);
      final gate = Completer<void>();
      harness.borrowingService.onCreateRequest = () => gate.future;
      await tester.tap(find.text('Request book'));
      await _pumpSheet(tester);
      await tester.tap(find.text('Confirm request'));
      await tester.pump();
      expect(harness.borrowingService.requestCalls, 1);
      expect(find.text('Sending your request securely…'), findsOneWidget);
      expect(
        find.text('Request sent. A librarian will review it.'),
        findsNothing,
      );
      await tester.tap(find.text('Sending…'));
      await tester.pump();
      expect(harness.borrowingService.requestCalls, 1);
      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.text('Request sent. A librarian will review it.'),
        findsOneWidget,
      );
      expect(harness.reservationService.claimCalls, 0);
      await harness.dispose();
    },
  );

  testWidgets('recoverable error allows retry', (tester) async {
    final harness = await _mount(tester);
    var attempts = 0;
    harness.borrowingService.onCreateRequest = () async {
      attempts++;
      if (attempts == 1) throw StateError('Network unavailable. Try again.');
    };
    await tester.tap(find.text('Request book'));
    await _pumpSheet(tester);
    await tester.tap(find.text('Confirm request'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Network unavailable. Try again.'), findsOneWidget);
    await tester.tap(find.text('Confirm request'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(attempts, 2);
    expect(
      find.text('Request sent. A librarian will review it.'),
      findsOneWidget,
    );
    await harness.dispose();
  });

  testWidgets(
    'uses current policy and keeps both actions reachable on a narrow scaled screen',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      final harness = await _mount(tester, textScale: 1.3);
      harness.borrowingService.settingsValue.emit(
        const LibrarySettingsModel(loanDurationDays: 21, maxActiveLoans: 5),
      );
      await tester.tap(find.text('Request book'));
      await _pumpSheet(tester);
      expect(find.text('21 days after approval'), findsOneWidget);
      expect(find.text('Up to 5 books'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Confirm request'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await harness.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );

  testWidgets('long titles and fixed actions remain reachable in landscape', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 400);
    final harness = await _mount(tester);
    harness.book = const BookModel(
      id: 'long-title',
      title: 'An Exceptionally Long Catalog Title That Needs Several Lines in a Compact Borrowing Preview',
      author: 'A. Writer',
      category: 'Other',
      totalCopies: 3,
      availableCopies: 1,
    );
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Request book'));
    await tester.pump();
    await tester.tap(find.text('Request book'));
    await _pumpSheet(tester);
    expect(find.text('Confirm request'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(
      tester.getRect(find.text('Confirm request')).bottom,
      lessThanOrEqualTo(tester.view.physicalSize.height),
    );
    expect(tester.takeException(), isNull);
    await harness.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('reduced motion and reservation action remain independent', (
    tester,
  ) async {
    final harness = await _mount(tester, reducedMotion: true);
    await tester.tap(find.text('Request book'));
    await _pumpSheet(tester);
    expect(find.text('Confirm borrowing request'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpWidget(const SizedBox.shrink());
    harness.book = _book.copyWith(availableCopies: 0);
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reserve book'));
    await tester.pumpAndSettle();
    expect(find.text('Reserve this book?'), findsOneWidget);
    expect(harness.borrowingService.requestCalls, 0);
    expect(harness.reservationService.reserveCalls, 0);
    await harness.dispose();
  });

  testWidgets('confirmation sheet light and dark visual goldens', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    for (final (name, theme) in [
      ('light', AppTheme.lightTheme),
      ('dark', AppTheme.darkTheme),
    ]) {
      final harness = await _mount(tester, theme: theme);
      await tester.tap(find.text('Request book'));
      await _pumpSheet(tester);
      await expectLater(
        find.byType(Overlay).first,
        matchesGoldenFile('goldens/borrow_request_preview_$name.png'),
      );
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await harness.dispose();
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<_Harness> _mount(
  WidgetTester tester, {
  ThemeData? theme,
  double textScale = 1,
  bool reducedMotion = false,
}) async {
  final borrowingService = FakeBorrowingService(emitLoanStream: false);
  final reservationService = FakeReservationService();
  final extensionService = FakeExtensionService();
  final fineService = FakeFineService();
  final borrowing = BorrowingProvider(
    service: borrowingService,
    reservations: reservationService,
    extensions: extensionService,
    fineService: fineService,
  );
  final auth = AuthProvider(service: _FakeAuth());
  final harness = _Harness(
    tester,
    borrowing,
    auth,
    borrowingService,
    reservationService,
    extensionService,
    fineService,
    theme,
    textScale,
    reducedMotion,
  );
  await tester.pumpWidget(harness.app());
  await tester.pumpAndSettle();
  return harness;
}

class _Harness {
  _Harness(
    this.tester,
    this.borrowing,
    this.auth,
    this.borrowingService,
    this.reservationService,
    this.extensionService,
    this.fineService,
    this.theme,
    this.textScale,
    this.reducedMotion,
  );
  final WidgetTester tester;
  final BorrowingProvider borrowing;
  final AuthProvider auth;
  final FakeBorrowingService borrowingService;
  final FakeReservationService reservationService;
  final FakeExtensionService extensionService;
  final FakeFineService fineService;
  final ThemeData? theme;
  final double textScale;
  final bool reducedMotion;
  BookModel book = _book;
  Widget app() => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: borrowing),
      ChangeNotifierProvider.value(value: auth),
    ],
    child: MaterialApp(
      theme: theme ?? AppTheme.lightTheme,
      debugShowCheckedModeBanner: false,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reducedMotion,
        ),
        child: child!,
      ),
      home: BookDetailsScreen(book: book),
    ),
  );
  Future<void> dispose() async {
    borrowing.dispose();
    auth.dispose();
    await borrowingService.dispose();
    await reservationService.dispose();
    await extensionService.dispose();
    await fineService.dispose();
  }
}

class _FakeAuth implements AuthRepository {
  @override
  AuthIdentity? get currentUser =>
      const AuthIdentity(uid: 'student-1', email: 'amina@example.edu');
  @override
  Stream<AuthIdentity?> get authStateChanges => Stream.value(currentUser);
  @override
  Future<UserModel?> loadProfile(String uid) async => _student;
  @override
  Stream<UserModel?> watchProfile(String uid) => Stream.value(_student);
  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {}
  @override
  Future<void> signInWithGoogle() async {}
  @override
  Future<UserModel> registerStudent({
    required String name,
    required String registrationNumber,
    required String department,
    required String email,
    required String password,
  }) async => _student;
  @override
  Future<UserModel> completeStudentProfile({
    required String name,
    required String registrationNumber,
    required String department,
  }) async => _student;
  @override
  Future<void> sendPasswordReset(String email) async {}
  @override
  Future<void> signOut() async {}
}

Future<void> _pumpSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}
