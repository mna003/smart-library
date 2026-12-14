import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:smart_library/models/book_model.dart';
import 'package:smart_library/models/user_model.dart';
import 'package:smart_library/providers/book_provider.dart';
import 'package:smart_library/providers/borrowing_provider.dart';
import 'package:smart_library/screens/admin/admin_dashboard_screen.dart';
import 'package:smart_library/screens/student/student_dashboard_screen.dart';
import 'package:smart_library/services/book_service.dart';
import 'package:smart_library/services/library_report_service.dart';
import 'package:smart_library/utils/app_theme.dart';
import 'package:smart_library/widgets/liquid_navigation_bar.dart';

import '../support/fake_borrowing_services.dart';

void main() {
  setUpAll(() async {
    final materialIcons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await materialIcons.load();
    final loader = FontLoader(AppTheme.fontFamily)
      ..addFont(rootBundle.load('assets/fonts/inter/Inter-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/inter/Inter-Medium.ttf'))
      ..addFont(rootBundle.load('assets/fonts/inter/Inter-SemiBold.ttf'))
      ..addFont(rootBundle.load('assets/fonts/inter/Inter-Bold.ttf'));
    await loader.load();
  });
  const viewport = Size(390, 844);
  const student = UserModel(
    uid: 'golden-student',
    name: 'Amina Rahman',
    email: 'amina@example.edu',
    registrationNumber: 'REG-2048',
    department: 'Computer Science',
    role: 'student',
    isActive: true,
  );
  const admin = UserModel(
    uid: 'golden-admin',
    name: 'Librarian Rahman',
    email: 'library@example.edu',
    registrationNumber: 'LIB-01',
    department: 'Library',
    role: 'admin',
    isActive: true,
  );
  const featuredBook = BookModel(
    id: 'golden-book',
    title: 'The Design of Everyday Things',
    author: 'Don Norman',
    category: 'Design',
    description: 'How thoughtful design makes products easier to use.',
    totalCopies: 4,
    availableCopies: 3,
  );

  testWidgets('Student Home and Profile light/dark visual goldens', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = viewport;
    for (final entry in [
      ('light', AppTheme.lightTheme),
      ('dark', AppTheme.darkTheme),
    ]) {
      final books = BookProvider(service: _GoldenBooks([featuredBook]))
        ..watchBooks(administrator: false);
      final borrowingService = FakeBorrowingService(emitLoanStream: false);
      final reservations = FakeReservationService();
      final extensions = FakeExtensionService();
      final fines = FakeFineService();
      final borrowing = BorrowingProvider(
        service: borrowingService,
        reservations: reservations,
        extensions: extensions,
        fineService: fines,
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: books),
            ChangeNotifierProvider.value(value: borrowing),
          ],
          child: MaterialApp(
            theme: entry.$2,
            home: StudentDashboardScreen(
              key: ValueKey('student-${entry.$1}'),
              profile: student,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('FEATURED FROM THE CATALOG'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.text('FEATURED FROM THE CATALOG'))
            .style
            ?.color,
        entry.$1 == 'dark' ? AppTheme.darkGold : AppTheme.lightGoldForeground,
      );
      final bell = tester.widget<Icon>(
        find.byIcon(Icons.notifications_none_rounded),
      );
      expect(bell.color, entry.$2.colorScheme.primary);
      final allBooks = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'All books').first,
      );
      expect(
        allBooks.style!.foregroundColor!.resolve({}),
        entry.$2.colorScheme.primary,
      );
      final viewCatalog = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'View catalog'),
      );
      expect(
        viewCatalog.style!.foregroundColor!.resolve({}),
        entry.$2.colorScheme.primary,
      );
      for (final label in ['All books', 'View catalog']) {
        final textFinder = find.text(label).first;
        final renderedLabel = tester.renderObject<RenderParagraph>(textFinder);
        expect(renderedLabel.text.style?.color, entry.$2.colorScheme.primary);
      }
      final viewBookLabel = tester.widget<Text>(find.text('View book'));
      final bookActionColor = entry.$1 == 'dark'
          ? AppTheme.deepTeal
          : Colors.white;
      expect(viewBookLabel.style?.color, bookActionColor);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.arrow_forward_rounded)).color,
        bookActionColor,
      );
      await expectLater(
        find.byType(StudentDashboardScreen),
        matchesGoldenFile('goldens/student_home_${entry.$1}.png'),
      );

      await tester.tap(find.text('Profile'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await expectLater(
        find.byKey(const ValueKey('student-profile-list')),
        matchesGoldenFile('goldens/student_profile_${entry.$1}.png'),
      );
      expect(tester.takeException(), isNull);
      borrowing.dispose();
      await borrowingService.dispose();
      await reservations.dispose();
      await extensions.dispose();
      await fines.dispose();
      books.dispose();
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('Administrator Dashboard and More light/dark visual goldens', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = viewport;
    for (final entry in [
      ('light', AppTheme.lightTheme),
      ('dark', AppTheme.darkTheme),
    ]) {
      final books = BookProvider(service: _GoldenBooks([featuredBook]));
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: books,
          child: MaterialApp(
            theme: entry.$2,
            home: AdminDashboardScreen(
              key: ValueKey('admin-${entry.$1}'),
              profile: admin,
              reportRepository: _GoldenReports(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(AdminDashboardScreen),
        matchesGoldenFile('goldens/admin_dashboard_${entry.$1}.png'),
      );
      expect(find.text('Active titles · loaded'), findsOneWidget);
      expect(find.text('Available copies · loaded'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Library overview'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Circulation'), findsOneWidget);
      expect(find.text('Students'), findsOneWidget);
      expect(find.text('Fines'), findsOneWidget);
      expect(find.text('Physical copies · snapshot'), findsOneWidget);
      expect(find.text('Free to request · snapshot'), findsOneWidget);
      await expectLater(
        find.byType(AdminDashboardScreen),
        matchesGoldenFile('goldens/admin_dashboard_snapshot_${entry.$1}.png'),
      );

      await tester.tap(
        find
            .descendant(
              of: find.byType(LiquidNavigationBar),
              matching: find.text('More'),
            )
            .last,
      );
      await tester.pumpAndSettle();
      expect(find.text('Reservations & extensions'), findsOneWidget);
      expect(find.text('Fines'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('Library settings'), findsOneWidget);
      expect(find.text('Manage students'), findsOneWidget);
      expect(find.text('Reports & analytics'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
      final cards = find.byType(Card);
      expect(cards, findsNWidgets(3));
      expect(find.byType(Divider), findsNWidgets(4));
      final firstSurface = find.descendant(
        of: cards.at(0),
        matching: find.byType(Material),
      );
      final secondSurface = find.descendant(
        of: cards.at(1),
        matching: find.byType(Material),
      );
      final thirdSurface = find.descendant(
        of: cards.at(2),
        matching: find.byType(Material),
      );
      expect(
        tester.getTopLeft(secondSurface.first).dy -
            tester.getBottomLeft(firstSurface.first).dy,
        inInclusiveRange(16, 20),
      );
      expect(
        tester.getTopLeft(thirdSurface.first).dy -
            tester.getBottomLeft(secondSurface.first).dy,
        inInclusiveRange(16, 20),
      );
      await expectLater(
        find.byType(AdminDashboardScreen),
        matchesGoldenFile('goldens/admin_more_${entry.$1}.png'),
      );
      expect(tester.takeException(), isNull);
      books.dispose();
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  test('light surfaces coordinate while dark component colors stay fixed', () {
    expect(AppTheme.lightBackground, const Color(0xFFF5F0E8));
    expect(AppTheme.lightSurface, const Color(0xFFFFFDF8));
    expect(AppTheme.lightFeaturedSurface, const Color(0xFFEDE5D8));
    expect(AppTheme.lightSecondarySurface, const Color(0xFFE4DACB));
    expect(AppTheme.lightOutline, const Color(0xFFD8CDBF));
    expect(AppTheme.gold, const Color(0xFF98702D));
    expect(AppTheme.darkBackground, const Color(0xFF080808));
    expect(AppTheme.darkSurface, const Color(0xFF121212));
    expect(AppTheme.darkElevatedSurface, const Color(0xFF1C1C1C));
    expect(AppTheme.darkGold, const Color(0xFFDDBB77));
  });
}

class _GoldenBooks implements BookRepository {
  _GoldenBooks(this.books);
  final List<BookModel> books;

  @override
  Stream<BookPage> streamBooks({required bool includeArchived}) =>
      Stream.value(BookPage(books: books, lastDocument: null, hasMore: true));

  @override
  Future<BookPage> fetchMore({
    required bool includeArchived,
    DocumentSnapshot? after,
  }) async => const BookPage(books: [], lastDocument: null, hasMore: false);

  @override
  Future<BookModel?> fetchBook(String id) async => null;
  @override
  Future<List<BookModel>> findByIsbn(String isbn) async => const [];
  @override
  Future<String> createBook(BookModel book) async => book.id;
  @override
  Future<void> updateBook(BookModel book) async {}
  @override
  Future<void> setActive(String id, bool active) async {}
}

class _GoldenReports implements LibraryReportRepository {
  @override
  Future<LibraryReportSnapshot> load() async => LibraryReportSnapshot(
    books: const ReportCollection(
      rows: [
        {'isActive': true, 'totalCopies': 7, 'availableCopies': 3},
      ],
      complete: false,
      cap: 2000,
    ),
    students: const ReportCollection(
      rows: [
        {'isActive': true},
        {'isActive': false},
      ],
      complete: true,
      cap: 2000,
    ),
    loans: ReportCollection(
      rows: [
        {'status': 'active', 'dueAt': DateTime(2026, 1, 1)},
        {'status': 'returned', 'dueAt': DateTime(2025, 12, 1)},
      ],
      complete: true,
      cap: 2000,
    ),
    requests: const ReportCollection(
      rows: [
        {'status': 'pending'},
      ],
      complete: true,
      cap: 2000,
    ),
    reservations: const ReportCollection(
      rows: [
        {'status': 'waiting'},
        {'status': 'ready'},
      ],
      complete: true,
      cap: 2000,
    ),
    extensions: const ReportCollection(
      rows: [
        {'status': 'pending'},
      ],
      complete: true,
      cap: 2000,
    ),
    fines: const ReportCollection(
      rows: [
        {'status': 'unpaid', 'currency': 'PKR', 'amount': 100},
        {'status': 'paid', 'currency': 'PKR', 'amount': 50},
      ],
      complete: true,
      cap: 2000,
    ),
    queues: const ReportCollection(
      rows: [
        {'heldCount': 1},
      ],
      complete: true,
      cap: 2000,
    ),
    generatedAt: DateTime(2026, 1, 2, 10, 30),
  );
}
