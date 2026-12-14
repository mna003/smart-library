import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:smart_library/models/book_model.dart';
import 'package:smart_library/models/user_model.dart';
import 'package:smart_library/providers/book_provider.dart';
import 'package:smart_library/providers/borrowing_provider.dart';
import 'package:smart_library/screens/admin/book_management_screen.dart';
import 'package:smart_library/screens/student/book_catalog_screen.dart';
import 'package:smart_library/screens/student/book_details_screen.dart';
import 'package:smart_library/screens/student/student_dashboard_screen.dart';
import 'package:smart_library/services/book_service.dart';
import 'package:smart_library/utils/app_theme.dart';
import 'package:smart_library/widgets/book_widgets.dart';

import '../support/fake_borrowing_services.dart';

void main() {
  testWidgets('student catalog shows its Firestore empty state', (
    tester,
  ) async {
    final provider = BookProvider(service: _FakeBookRepository([]))
      ..watchBooks(administrator: false);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: Scaffold(body: BookCatalogScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No books available'), findsOneWidget);
    expect(find.text('Search books, authors, ISBN'), findsOneWidget);
    provider.dispose();
  });

  testWidgets('profile identity is visible at start and cards stay separated', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    final books = BookProvider(service: _FakeBookRepository([]));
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
          theme: AppTheme.darkTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.15)),
            child: child!,
          ),
          home: StudentDashboardScreen(
            profile: UserModel(
              uid: 'profile-test',
              name: 'Library Student',
              email: 'student@example.edu',
              registrationNumber: 'REG-123',
              department: 'Computer Science',
              role: 'student',
              isActive: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    await tester.tap(find.text('Profile'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();

    final profileList = find.byKey(const ValueKey('student-profile-list'));
    final listRect = tester.getRect(profileList);
    final avatarRect = tester.getRect(find.byType(CircleAvatar));
    expect(avatarRect.top, greaterThanOrEqualTo(listRect.top));
    expect(avatarRect.bottom, lessThan(listRect.bottom));
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Loan reminders'), findsOneWidget);
    final cards = find.descendant(of: profileList, matching: find.byType(Card));
    expect(cards, findsNWidgets(3));
    expect(
      tester.getTopLeft(cards.at(2)).dy - tester.getBottomLeft(cards.at(1)).dy,
      greaterThanOrEqualTo(9),
    );
    expect(tester.takeException(), isNull);

    borrowing.dispose();
    await borrowingService.dispose();
    await reservations.dispose();
    await extensions.dispose();
    await fines.dispose();
    books.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
    'admin inventory stacks metrics at phone width and keeps actions visible',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      final provider = BookProvider(service: _FakeBookRepository([]))
        ..watchBooks(administrator: true);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.25)),
              child: child!,
            ),
            home: const BookManagementScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Add book'), findsOneWidget);
      expect(find.text('Active titles'), findsOneWidget);
      expect(find.text('No books found'), findsOneWidget);
      provider.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );

  testWidgets(
    'student catalog renders active titles but omits archived titles',
    (tester) async {
      final provider = BookProvider(
        service: _FakeBookRepository([
          const BookModel(
            id: 'active',
            title: 'Active title',
            author: 'Author',
            category: 'Other',
            totalCopies: 2,
            availableCopies: 1,
          ),
          const BookModel(
            id: 'archived',
            title: 'Archived title',
            author: 'Author',
            category: 'Other',
            totalCopies: 1,
            availableCopies: 1,
            isActive: false,
          ),
        ]),
      )..watchBooks(administrator: false);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: const MaterialApp(home: Scaffold(body: BookCatalogScreen())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Active title'), findsNWidgets(2));
      expect(find.text('Archived title'), findsNothing);
      provider.dispose();
    },
  );

  testWidgets('student catalog switches between grid and compact list', (
    tester,
  ) async {
    final provider = BookProvider(
      service: _FakeBookRepository([
        const BookModel(
          id: 'one',
          title: 'One',
          author: 'Author',
          category: 'Other',
          totalCopies: 1,
          availableCopies: 1,
        ),
      ]),
    )..watchBooks(administrator: false);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: Scaffold(body: BookCatalogScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('catalog-grid-view')), findsOneWidget);
    await tester.tap(find.byIcon(Icons.view_agenda_outlined));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('catalog-list-view')), findsOneWidget);
    provider.dispose();
  });

  testWidgets('book details remain readable at phone and tablet widths', (
    tester,
  ) async {
    const book = BookModel(
      id: 'details',
      title: 'A Responsive Book Title',
      author: 'A Long Author Name',
      isbn: '9780132350884',
      category: 'Computer Science',
      description: 'A short description that explains what the book covers.',
      publisher: 'Prentice Hall',
      publicationYear: 2008,
      shelfLocation: 'CS-A-01',
      totalCopies: 4,
      availableCopies: 2,
    );
    for (final size in [
      const Size(320, 640),
      const Size(360, 740),
      const Size(390, 844),
      const Size(430, 932),
      const Size(600, 800),
      const Size(800, 1024),
      const Size(800, 400),
    ]) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        const MaterialApp(home: BookDetailsScreen(book: book)),
      );
      await tester.pumpAndSettle();
      expect(find.text('A Responsive Book Title'), findsWidgets);
      expect(find.text('About this book'), findsOneWidget);
      expect(find.text('Shelf location'), findsOneWidget);
      expect(find.text('Request book'), findsOneWidget);
      final coverSize = tester.getSize(find.byType(BookCoverImage).first);
      expect(coverSize.width / coverSize.height, closeTo(2 / 3, .002));
      expect(tester.takeException(), isNull);
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
    'book details expand descriptions and omit absent optional fields',
    (tester) async {
      const description =
          'This long description explains the subject, central ideas, historical context, intended readers, and ways the book can support study. '
          'It includes enough detail to provide a useful introduction without replacing the book itself.';
      const book = BookModel(
        id: 'optional-details',
        title: 'Optional Details',
        author: 'A. Reader',
        category: 'General Knowledge',
        description: description,
        totalCopies: 0,
        availableCopies: 0,
      );
      await tester.pumpWidget(
        const MaterialApp(home: BookDetailsScreen(book: book)),
      );
      await tester.pumpAndSettle();
      expect(find.text('About this book'), findsOneWidget);
      expect(find.text('ISBN'), findsNothing);
      expect(find.text('Publisher'), findsNothing);
      expect(find.text('Published'), findsNothing);
      expect(find.text('Shelf location'), findsNothing);
      expect(find.text('Read full description'), findsOneWidget);
      await tester.tap(find.text('Read full description'));
      await tester.pumpAndSettle();
      expect(find.text('Show less'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: BookDetailsScreen(
            book: BookModel(
              id: 'empty-description',
              title: 'No Description',
              author: 'A. Reader',
              category: 'General Knowledge',
              totalCopies: 0,
              availableCopies: 0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('About this book'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'catalog grid adapts to phone and tablet widths with larger text',
    (tester) async {
      for (final size in [
        const Size(320, 640),
        const Size(360, 740),
        const Size(390, 844),
        const Size(430, 932),
        const Size(600, 800),
        const Size(800, 1024),
        const Size(800, 400),
      ]) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        final provider = BookProvider(
          service: _FakeBookRepository(
            List.generate(
              8,
              (index) => BookModel(
                id: 'book-$index',
                title: 'Responsive Catalog Title $index',
                author: 'Library Author',
                category: 'Other',
                totalCopies: 3,
                availableCopies: 2,
              ),
            ),
          ),
        )..watchBooks(administrator: false);
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: provider,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.25)),
                child: child!,
              ),
              home: const Scaffold(body: BookCatalogScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final grid = tester.widget<GridView>(
          find.byKey(const ValueKey('catalog-grid-view')),
        );
        final delegate =
            grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
        final expectedColumns = size.width < 370
            ? 1
            : size.width < 560
            ? 2
            : size.width < 760
            ? 3
            : 4;
        expect(delegate.crossAxisCount, expectedColumns);
        final gridRect = tester.getRect(
          find.byKey(const ValueKey('catalog-grid-view')),
        );
        final resultCountRect = tester.getRect(
          find.byKey(const ValueKey('catalog-result-count')),
        );
        expect(gridRect.top, greaterThanOrEqualTo(resultCountRect.bottom));
        final coverSize = tester.getSize(find.byType(BookCoverImage).first);
        expect(coverSize.width / coverSize.height, closeTo(2 / 3, .002));
        final searchTop = tester.getTopLeft(find.byType(TextField)).dy;
        await tester.drag(
          find.byKey(const ValueKey('catalog-grid-view')),
          const Offset(0, -250),
        );
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(find.byType(TextField)).dy, searchTop);
        expect(tester.takeException(), isNull);
        provider.dispose();
      }
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}

class _FakeBookRepository implements BookRepository {
  _FakeBookRepository(this.books);
  final List<BookModel> books;
  @override
  Stream<BookPage> streamBooks({required bool includeArchived}) => Stream.value(
    BookPage(
      books: books.where((book) => includeArchived || book.isActive).toList(),
      lastDocument: null,
      hasMore: false,
    ),
  );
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
  Future<String> createBook(BookModel book) async => 'created';
  @override
  Future<void> updateBook(BookModel book) async {}
  @override
  Future<void> setActive(String id, bool active) async {}
}
