import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/models/book_model.dart';

void main() {
  test(
    'serializes schema with canonical document id and server timestamps',
    () {
      const book = BookModel(
        id: 'canonical-id',
        title: 'Dart Basics',
        author: 'A. Author',
        category: 'Computer Science',
        totalCopies: 4,
        availableCopies: 4,
      );
      final data = book.toFirestore(creating: true);
      expect(data['id'], 'canonical-id');
      expect(data['isbn'], '');
      expect(data['totalCopies'], 4);
      expect(data['availableCopies'], 4);
      expect(data['coverUrl'], isNull);
      expect(data['openLibraryWorkId'], isNull);
      expect(data['openLibraryEditionId'], isNull);
      expect(data['metadataSource'], 'manual');
      expect(data['createdAt'], isA<FieldValue>());
      expect(data['updatedAt'], isA<FieldValue>());
    },
  );

  test('reads optional fields and timestamps safely', () {
    final createdAt = DateTime(2024, 1, 2);
    final book = BookModel.fromMap('doc-1', {
      'title': 'A book',
      'author': 'An author',
      'category': 'Other',
      'totalCopies': 5,
      'availableCopies': 3,
      'createdAt': Timestamp.fromDate(createdAt),
      'isActive': true,
    });
    expect(book.id, 'doc-1');
    expect(book.isbn, isEmpty);
    expect(book.publicationYear, isNull);
    expect(book.allocatedCopies, 2);
    expect(book.createdAt, createdAt);
  });

  test('reads and serializes optional Open Library metadata', () {
    const cover = 'https://covers.openlibrary.org/b/id/123-M.jpg?default=false';
    final book = BookModel.fromMap('book-1', {
      'title': 'A book',
      'author': 'An author',
      'category': 'Other',
      'totalCopies': 2,
      'availableCopies': 2,
      'isActive': true,
      'coverUrl': cover,
      'openLibraryWorkId': 'OL123W',
      'openLibraryEditionId': 'OL456M',
      'metadataSource': 'openlibrary',
    });
    expect(book.coverUrl, cover);
    expect(book.openLibraryWorkId, 'OL123W');
    expect(book.openLibraryEditionId, 'OL456M');
    expect(book.toFirestore()['metadataSource'], 'openlibrary');
  });

  test('rejects unsupported cover hosts and malformed Open Library IDs', () {
    expect(
      () => BookModel.fromMap('bad-cover', {
        'totalCopies': 1,
        'availableCopies': 1,
        'coverUrl': 'https://example.com/book.jpg',
      }),
      throwsFormatException,
    );
    expect(
      () => BookModel.fromMap('bad-id', {
        'totalCopies': 1,
        'availableCopies': 1,
        'openLibraryWorkId': 'OL123M',
      }),
      throwsFormatException,
    );
  });

  test('rejects invalid inventory and preserves allocated copies', () {
    expect(
      () => BookModel.fromMap('x', {'totalCopies': 2, 'availableCopies': 3}),
      throwsFormatException,
    );
    const book = BookModel(
      id: 'x',
      title: 'T',
      author: 'A',
      category: 'Other',
      totalCopies: 5,
      availableCopies: 2,
    );
    expect(book.availableAfterTotalChange(3), 0);
    expect(() => book.availableAfterTotalChange(2), throwsStateError);
  });
}
