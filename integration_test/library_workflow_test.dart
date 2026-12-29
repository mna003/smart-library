import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:smart_library/main.dart';
import 'package:smart_library/providers/auth_provider.dart';
import 'package:smart_library/providers/book_provider.dart';
import 'package:smart_library/providers/borrowing_provider.dart';
import 'package:smart_library/providers/theme_preference_provider.dart';
import 'package:smart_library/services/auth_service.dart';
import 'package:smart_library/services/book_service.dart';
import 'package:smart_library/services/borrowing_service.dart';
import 'package:smart_library/services/extension_service.dart';
import 'package:smart_library/services/fine_service.dart';
import 'package:smart_library/services/library_report_service.dart';
import 'package:smart_library/services/reservation_service.dart';

const _projectId = 'demo-smart-library';
const _bookTitle = 'Emulator Verified Systems';
const _studentEmail = 'student.lab@university.test';
const _studentPassword = 'LabStudent!234';
const _librarianEmail = 'librarian.lab@university.test';
const _librarianPassword = 'LabAdmin!234';

late FirebaseApp _firebaseApp;
late FirebaseAuth _auth;
late FirebaseFirestore _firestore;
late ThemePreferenceController _themePreferences;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    if (!const bool.fromEnvironment('FIREBASE_EMULATOR_TEST')) {
      throw StateError(
        'Integration tests require --dart-define=FIREBASE_EMULATOR_TEST=true.',
      );
    }
    const selectedProject = String.fromEnvironment('FIREBASE_EMULATOR_PROJECT');
    if (selectedProject != _projectId) {
      throw StateError(
        'Refusing Firebase integration tests outside $_projectId.',
      );
    }
    const host = String.fromEnvironment(
      'FIREBASE_EMULATOR_HOST',
      defaultValue: '10.0.2.2',
    );

    _firebaseApp = await Firebase.initializeApp(
      name: 'smart-library-integration-test',
      options: const FirebaseOptions(
        apiKey: 'demo-api-key',
        appId: '1:123456789000:android:smartlibraryintegrationtest',
        messagingSenderId: '123456789000',
        projectId: _projectId,
      ),
    );
    if (_firebaseApp.options.projectId != _projectId) {
      throw StateError('The initialized Firebase app is not the test project.');
    }
    _auth = FirebaseAuth.instanceFor(app: _firebaseApp);
    await _auth.useAuthEmulator(host, 9099);
    _firestore = FirebaseFirestore.instanceFor(app: _firebaseApp);
    _firestore.useFirestoreEmulator(host, 8080);

    _themePreferences = ThemePreferenceController();
    await _themePreferences.load();
    await _themePreferences.setThemeMode(ThemeMode.light);
  });

  tearDownAll(() async {
    if (_auth.currentUser != null) await _auth.signOut();
    await _firestore.terminate();
    await _firebaseApp.delete();
    _themePreferences.dispose();
  });

  testWidgets(
    'student request, librarian approval and return use real emulator services',
    (tester) async {
      await _auth.signOut();
      runApp(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(
              create: (_) => AuthProvider(
                service: AuthService(auth: _auth, firestore: _firestore),
              ),
            ),
            ChangeNotifierProvider<BookProvider>(
              create: (_) =>
                  BookProvider(service: BookService(firestore: _firestore)),
            ),
            ChangeNotifierProvider<BorrowingProvider>(
              create: (_) => BorrowingProvider(
                service: BorrowingService(firestore: _firestore),
                reservations: ReservationService(firestore: _firestore),
                extensions: ExtensionService(firestore: _firestore),
                fineService: FineService(firestore: _firestore),
              ),
            ),
            ChangeNotifierProvider<ThemePreferenceController>.value(
              value: _themePreferences,
            ),
          ],
          child: SmartLibraryApp(
            reportRepository: LibraryReportService(firestore: _firestore),
          ),
        ),
      );

      await _pumpUntil(tester, find.text('Welcome back'));
      await _signIn(tester, _studentEmail, _studentPassword);
      await _pumpUntil(tester, find.text('Welcome, Amina'));

      await tester.tap(find.byKey(const ValueKey('liquid-tab-explore')));
      await _pumpUntil(tester, find.text('Explore catalog'));
      await _tapVisible(tester, find.text(_bookTitle));
      await _pumpUntil(tester, find.text('Book details'));
      expect(find.text('About this book'), findsOneWidget);
      await tester.ensureVisible(find.text('Request book'));
      await tester.tap(find.text('Request book'));
      await _pumpUntil(tester, find.text('Confirm borrowing request'));
      await tester.tap(find.text('Confirm request'));
      await _pumpUntil(
        tester,
        find.text('Request sent. It will not reserve a copy until approved.'),
      );
      await tester.pageBack();
      await _pumpUntil(
        tester,
        find.byKey(const ValueKey('liquid-nav-capsule')),
      );
      await tester.tap(find.byKey(const ValueKey('liquid-tab-my-books')));
      await _pumpUntil(tester, find.text('Waiting for librarian approval'));

      final studentUid = _auth.currentUser!.uid;
      final requestQuery = await _firestore
          .collection('issue_requests')
          .where('studentId', isEqualTo: studentUid)
          .get();
      expect(requestQuery.docs, hasLength(1));
      final requestId = requestQuery.docs.single.id;
      expect(requestQuery.docs.single.data()['status'], 'pending');

      await _auth.signOut();
      await _pumpUntil(tester, find.text('Welcome back'));
      await _signIn(tester, _librarianEmail, _librarianPassword);
      await _pumpUntil(tester, find.text('Good morning, Lab'));
      await tester.tap(find.byKey(const ValueKey('liquid-tab-requests')));
      await _pumpUntil(tester, find.text(_bookTitle));
      await tester.tap(find.byTooltip('Approve'));
      await _pumpUntil(tester, find.text('Approve request?'));
      await tester.tap(find.widgetWithText(FilledButton, 'Approve'));
      await _pumpUntil(tester, find.text('No pending requests.'));
      await tester.tap(find.text('Approved'));
      await _pumpUntil(tester, find.text(_bookTitle));

      final approvedRequest = await _firestore
          .collection('issue_requests')
          .doc(requestId)
          .get();
      expect(approvedRequest.data()?['status'], 'approved');
      final activeLoan = await _firestore
          .collection('issued_books')
          .doc(requestId)
          .get();
      expect(activeLoan.data()?['status'], 'active');

      await _auth.signOut();
      await _pumpUntil(tester, find.text('Welcome back'));
      await _signIn(tester, _studentEmail, _studentPassword);
      await _pumpUntil(tester, find.text('Welcome, Amina'));
      await tester.tap(find.byKey(const ValueKey('liquid-tab-my-books')));
      await _pumpUntil(tester, find.text('Currently borrowed'));
      expect(find.text(_bookTitle), findsOneWidget);

      await _auth.signOut();
      await _pumpUntil(tester, find.text('Welcome back'));
      await _signIn(tester, _librarianEmail, _librarianPassword);
      await _pumpUntil(tester, find.text('Good morning, Lab'));
      await tester.tap(find.byKey(const ValueKey('liquid-tab-requests')));
      await _pumpUntil(tester, find.text('Requests'));
      await tester.tap(find.text('Loans & returns'));
      await _pumpUntil(tester, find.text('Confirm return'));
      await tester.tap(find.widgetWithText(TextButton, 'Confirm return'));
      await _pumpUntil(tester, find.text('Confirm return?'));
      await tester.tap(find.widgetWithText(FilledButton, 'Confirm return'));
      await _waitForLoanStatus(tester, requestId, 'returned');

      final returnedLoan = await _firestore
          .collection('issued_books')
          .doc(requestId)
          .get();
      expect(returnedLoan.data()?['status'], 'returned');

      await _auth.signOut();
      await _pumpUntil(tester, find.text('Welcome back'));
      await _signIn(tester, _studentEmail, _studentPassword);
      await _pumpUntil(tester, find.text('Welcome, Amina'));
      await tester.tap(find.byKey(const ValueKey('liquid-tab-my-books')));
      await _pumpUntil(tester, find.text('Returned history'));
      expect(find.text(_bookTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

Future<void> _signIn(WidgetTester tester, String email, String password) async {
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), email);
  await tester.enterText(fields.at(1), password);
  await tester.ensureVisible(find.text('Sign in'));
  await tester.tap(find.text('Sign in'));
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
}

Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 60; attempt++) {
    if (finder.evaluate().isNotEmpty) {
      await tester.pumpAndSettle();
      return;
    }
    await tester.pump(const Duration(milliseconds: 250));
  }
  expect(finder, findsOneWidget);
}

Future<void> _waitForLoanStatus(
  WidgetTester tester,
  String loanId,
  String expectedStatus,
) async {
  for (var attempt = 0; attempt < 60; attempt++) {
    final snapshot = await tester.runAsync(
      () => _firestore.collection('issued_books').doc(loanId).get(),
    );
    if (snapshot?.data()?['status'] == expectedStatus) {
      await tester.pumpAndSettle();
      return;
    }
    await tester.pump(const Duration(milliseconds: 250));
  }
  fail('Loan $loanId did not reach status $expectedStatus in the emulator.');
}
