import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/models/book_model.dart';
import 'package:smart_library/widgets/book_widgets.dart';

void main() {
  testWidgets(
    'renders a designed offline fallback with real title and author',
    (tester) async {
      const book = BookModel(
        id: 'placeholder',
        title: 'A book without a cover',
        author: 'Author',
        category: 'Computer Science',
        totalCopies: 1,
        availableCopies: 1,
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: BookCoverPlaceholder(book: book)),
        ),
      );
      expect(find.text('A book without a cover'), findsOneWidget);
      expect(find.text('Author'), findsOneWidget);
      expect(find.text('CUSTOM COVER'), findsOneWidget);
      expect(find.byIcon(Icons.computer_rounded), findsOneWidget);
      final title = tester.widget<Text>(find.text('A book without a cover'));
      expect(title.style?.fontSize, 12);
      expect(title.style?.fontWeight, FontWeight.w800);
      final coverSize = tester.getSize(find.byType(BookCoverImage));
      expect(coverSize.width / coverSize.height, closeTo(2 / 3, .002));
    },
  );

  testWidgets('unverified remote art uses a custom cover until reviewed', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: BookCoverImage(
            coverUrl: 'https://covers.openlibrary.org/b/id/999999-M.jpg?default=false',
            category: 'Physics',
            title: 'A Long Physics Book',
            author: 'A. Researcher',
            fallbackIcon: Icons.science_outlined,
            fallbackColor: Color(0xFF104B4C),
            bookId: 'physics-42',
          ),
        ),
      ),
    );
    expect(find.text('CUSTOM COVER'), findsOneWidget);
    expect(find.text('A Long Physics Book'), findsOneWidget);
    expect(find.text('A. Researcher'), findsOneWidget);
  });

  testWidgets('associated Open Library artwork is retained as remote imagery', (
    tester,
  ) async {
    const book = BookModel(
      id: 'edition-associated',
      title: 'Operating System Concepts',
      author: 'Abraham Silberschatz',
      category: 'Computer Science',
      coverUrl:
          'https://covers.openlibrary.org/b/id/8537535-M.jpg?default=false',
      totalCopies: 1,
      availableCopies: 1,
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: BookCoverPlaceholder(book: book)),
      ),
    );
    final image = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    expect(image.imageUrl, book.coverUrl);
    final coverSize = tester.getSize(find.byType(BookCoverImage));
    expect(coverSize.width / coverSize.height, closeTo(2 / 3, .002));
    expect(find.text('CUSTOM COVER'), findsOneWidget);
  });

  testWidgets('loading cover skeleton reserves the same portrait proportions', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 260,
              height: 390,
              child: BookCoverSkeleton(),
            ),
          ),
        ),
      ),
    );
    final frame = find.byWidgetPredicate(
      (widget) => widget is AspectRatio && widget.aspectRatio == 2 / 3,
    );
    expect(frame, findsOneWidget);
    final size = tester.getSize(frame);
    expect(size.width / size.height, closeTo(2 / 3, .002));
  });
}
