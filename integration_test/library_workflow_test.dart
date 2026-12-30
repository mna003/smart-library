import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';

import '../test/support/auth_diagnostics.dart';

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
AuthProvider? _authProvider;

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
    debugPrint(
      '[integration] Firebase project=$_projectId; '
      'Auth emulator=$host:9099; Firestore emulator=$host:8080.',
    );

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
              lazy: false,
              create: (_) => _authProvider = AuthProvider(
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
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        _authProvider = null;
      });

      // runApp schedules the first frame; mount AuthGate before inspecting it.
      await tester.pump();
      await _waitForLogin(tester, 'initial signed-out state');
      await _signIn(tester, _studentEmail, _studentPassword);
      await _waitForDashboard(
        tester,
        role: 'student',
        expectedEmail: _studentEmail,
        expectedProfileName: 'Amina Lab',
      );

      await tester.tap(find.byKey(const ValueKey('liquid-tab-explore')));
      await _pumpUntil(
        tester,
        find.byKey(const ValueKey('student-catalog-heading')),
        description: 'student explore tab',
      );
      await _tapVisible(tester, find.text(_bookTitle));
      await _pumpUntil(
        tester,
        find.byKey(const ValueKey('book-details-heading')),
        description: 'book details route',
      );
      expect(find.text('About this book'), findsOneWidget);
      await tester.ensureVisible(find.text('Request book'));
      await tester.tap(find.text('Request book'));
      await _pumpUntil(
        tester,
        find.byKey(const ValueKey('borrow-confirmation-heading')),
        description: 'borrow confirmation sheet',
      );
      await tester.tap(find.text('Confirm request'));
      await _pumpUntil(
        tester,
        find.byKey(const ValueKey('borrow-request-success-message')),
        description: 'borrow request success feedback',
      );
      await tester.pageBack();
      await _pumpUntil(
        tester,
        find.byKey(const ValueKey('liquid-nav-capsule')),
      );
      await tester.tap(find.byKey(const ValueKey('liquid-tab-my-books')));
      await _pumpUntil(
        tester,
        find.text('Waiting for librarian approval'),
        description: 'pending request visible to student',
      );

      final studentUid = _auth.currentUser!.uid;
      final requestQuery = await _firestore
          .collection('issue_requests')
          .where('studentId', isEqualTo: studentUid)
          .get();
      expect(requestQuery.docs, hasLength(1));
      final requestId = requestQuery.docs.single.id;
      expect(requestQuery.docs.single.data()['status'], 'pending');

      await _auth.signOut();
      await _waitForLogin(tester, 'after student sign-out');
      await _signIn(tester, _librarianEmail, _librarianPassword);
      await _waitForDashboard(
        tester,
        role: 'admin',
        expectedEmail: _librarianEmail,
        expectedProfileName: 'Lab Librarian',
      );
      await tester.tap(find.byKey(const ValueKey('liquid-tab-requests')));
      await _pumpUntil(tester, find.text(_bookTitle));
      await tester.tap(find.byTooltip('Approve'));
      await _pumpUntil(
        tester,
        find.byKey(const ValueKey('admin-approve-request-dialog-title')),
        description: 'administrator approval dialog',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Approve'));
      await _pumpUntil(
        tester,
        find.byKey(const ValueKey('admin-requests-empty-pending')),
        description: 'approved request removed from pending list',
      );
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
      await _waitForLogin(tester, 'after librarian approval');
      await _signIn(tester, _studentEmail, _studentPassword);
      await _waitForDashboard(
        tester,
        role: 'student',
        expectedEmail: _studentEmail,
        expectedProfileName: 'Amina Lab',
      );
      await tester.tap(find.byKey(const ValueKey('liquid-tab-my-books')));
      await _pumpUntil(
        tester,
        find.byKey(const ValueKey('my-books-section-currently-borrowed')),
        description: 'student active loan section',
      );
      expect(find.text(_bookTitle), findsOneWidget);

      await _auth.signOut();
      await _waitForLogin(tester, 'after student loan visibility');
      await _signIn(tester, _librarianEmail, _librarianPassword);
      await _waitForDashboard(
        tester,
        role: 'admin',
        expectedEmail: _librarianEmail,
        expectedProfileName: 'Lab Librarian',
      );
      await tester.tap(find.byKey(const ValueKey('liquid-tab-requests')));
      await _pumpUntil(
        tester,
        find.byKey(const ValueKey('admin-requests-segment')),
        description: 'administrator requests tab',
      );
      await tester.tap(
        find.byKey(const ValueKey('admin-loans-returns-segment')),
      );
      await _pumpUntil(tester, find.text('Confirm return'));
      await tester.tap(find.widgetWithText(TextButton, 'Confirm return'));
      await _pumpUntil(
        tester,
        find.byKey(const ValueKey('admin-confirm-return-dialog-title')),
        description: 'administrator return confirmation dialog',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Confirm return'));
      await _waitForLoanStatus(tester, requestId, 'returned');

      final returnedLoan = await _firestore
          .collection('issued_books')
          .doc(requestId)
          .get();
      expect(returnedLoan.data()?['status'], 'returned');

      await _auth.signOut();
      await _waitForLogin(tester, 'after librarian return');
      await _signIn(tester, _studentEmail, _studentPassword);
      await _waitForDashboard(
        tester,
        role: 'student',
        expectedEmail: _studentEmail,
        expectedProfileName: 'Amina Lab',
      );
      await tester.tap(find.byKey(const ValueKey('liquid-tab-my-books')));
      await _pumpUntil(
        tester,
        find.byKey(const ValueKey('my-books-section-returned-history')),
        description: 'student returned history section',
      );
      expect(find.text(_bookTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

Future<void> _signIn(WidgetTester tester, String email, String password) async {
  await tester.enterText(
    find.byKey(const ValueKey('login-email-field')),
    email,
  );
  await tester.enterText(
    find.byKey(const ValueKey('login-password-field')),
    password,
  );
  await tester.ensureVisible(find.text('Sign in'));
  await tester.tap(find.text('Sign in'));
  debugPrint('[integration] Submitted email/password sign-in form.');
}

Future<void> _waitForLogin(WidgetTester tester, String phase) async {
  debugPrint('[integration] Waiting for login screen: $phase.');
  await _pumpUntil(
    tester,
    find.byKey(const ValueKey('auth-gate-login')),
    description: 'login screen ($phase)',
    requireSignedOut: true,
  );
}

Future<void> _waitForDashboard(
  WidgetTester tester, {
  required String role,
  required String expectedEmail,
  required String expectedProfileName,
}) async {
  final dashboardKey = ValueKey(
    role == 'student' ? 'student-dashboard' : 'admin-dashboard',
  );
  debugPrint('[integration] Waiting for $role dashboard after sign-in.');
  await _pumpUntil(
    tester,
    find.byKey(dashboardKey),
    description: '$role dashboard after authentication and profile load',
    expectedRole: role,
  );

  final firebaseUser = _auth.currentUser;
  final provider = _authProvider;
  if (provider == null) {
    fail(
      'AuthProvider was not initialized before reaching the $role dashboard.',
    );
  }
  final profile = provider.profile;
  expect(firebaseUser, isNotNull, reason: _authDiagnostics(tester));
  expect(firebaseUser!.email, expectedEmail);
  expect(provider.authUser, isNotNull, reason: _authDiagnostics(tester));
  expect(provider.isLoadingProfile, isFalse, reason: _authDiagnostics(tester));
  expect(profile, isNotNull, reason: _authDiagnostics(tester));
  expect(profile!.uid, firebaseUser.uid);
  expect(profile.role, role);
  expect(profile.name, expectedProfileName);
  expect(profile.isActive, isTrue);

  final greetingKey = ValueKey(
    role == 'student' ? 'student-home-greeting' : 'admin-dashboard-greeting',
  );
  final greetingFinder = find.byKey(greetingKey);
  expect(greetingFinder, findsOneWidget, reason: _authDiagnostics(tester));
  expect(
    tester.widget<Text>(greetingFinder).data,
    role == 'student' ? 'Welcome, Amina' : 'Good morning, Lab',
    reason: 'The rendered greeting must reflect the loaded $role profile.',
  );
  debugPrint(
    '[integration] Reached $role dashboard: Firebase identity authenticated; '
    'Firestore profile loaded, active, and matched the fixture; '
    'keyed greeting rendered.',
  );
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
}

Future<void> _pumpUntil(
  WidgetTester tester,
  Finder finder, {
  String description = 'expected UI state',
  String? expectedRole,
  bool requireSignedOut = false,
}) async {
  for (var attempt = 0; attempt < 120; attempt++) {
    if (finder.evaluate().isNotEmpty) {
      if (requireSignedOut &&
          (_auth.currentUser != null || _authProvider?.authUser != null)) {
        await tester.pump(const Duration(milliseconds: 250));
        continue;
      }
      await tester.pumpAndSettle();
      debugPrint(
        '[integration] Reached $description. ${_authDiagnostics(tester)}',
      );
      return;
    }
    if (attempt % 20 == 0) {
      debugPrint(
        '[integration] Waiting for $description '
        '(attempt ${attempt + 1}/120). ${_authDiagnostics(tester)}',
      );
    }
    final provider = _authProvider;
    if (expectedRole != null &&
        provider != null &&
        (provider.errorMessage != null ||
            provider.profileMissing ||
            (provider.profile != null &&
                (provider.profile!.role != expectedRole ||
                    !provider.profile!.isActive)))) {
      break;
    }
    await tester.pump(const Duration(milliseconds: 250));
  }
  fail(
    'Timed out waiting for $description; ${_authDiagnostics(tester)}; '
    'provider-error-present=${_authProvider?.errorMessage != null}.',
  );
}

String _authDiagnostics(WidgetTester tester) {
  try {
    final gate = tester.any(find.byKey(const ValueKey('student-dashboard')))
        ? 'student-dashboard'
        : tester.any(find.byKey(const ValueKey('admin-dashboard')))
        ? 'admin-dashboard'
        : tester.any(find.byKey(const ValueKey('auth-gate-profile-loading')))
        ? 'profile-loading'
        : tester.any(find.byKey(const ValueKey('auth-gate-profile-missing')))
        ? 'profile-missing'
        : tester.any(find.byKey(const ValueKey('auth-gate-login')))
        ? 'login'
        : 'other';
    bool firebaseUserPresent;
    try {
      firebaseUserPresent = _auth.currentUser != null;
    } catch (_) {
      firebaseUserPresent = false;
    }
    return formatAuthDiagnostics(
      firebaseUserPresent: firebaseUserPresent,
      gate: gate,
      provider: _authProvider,
    );
  } catch (_) {
    // Diagnostics must never replace the assertion or timeout that triggered them.
    return 'auth diagnostics unavailable';
  }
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
