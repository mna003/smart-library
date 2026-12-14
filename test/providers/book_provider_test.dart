import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/models/book_model.dart';
import 'package:smart_library/providers/book_provider.dart';
import 'package:smart_library/services/book_service.dart';

void main() {
  late _FakeBookRepository repository;
  late BookProvider provider;
  setUp(() {
    repository = _FakeBookRepository();
    provider = BookProvider(service: repository);
    provider.watchBooks(administrator: true);
  });
  tearDown(() {
    provider.dispose();
    repository.dispose();
  });

  test('search is case insensitive across title author and ISBN', () async {
    await _settle();
    provider.setSearch('GRACE');
    expect(provider.filteredBooks.map((book) => book.id), ['1']);
    provider.setSearch('978-1');
    expect(provider.filteredBooks.map((book) => book.id), ['1']);
  });

  test('category and availability filters combine locally', () async {
    await _settle();
    provider.setCategory('Computer Science');
    provider.setAvailableOnly(true);
    expect(provider.filteredBooks.map((book) => book.id), ['1']);
  });

  test('students cannot see archived records', () async {
    final student = BookProvider(service: repository)
      ..watchBooks(administrator: false);
    await _settle();
    student.setSearch('Archived');
    expect(student.filteredBooks, isEmpty);
    student.dispose();
  });
}

Future<void> _settle() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

const _books = [
  BookModel(
    id: '1',
    title: 'Dart Guide',
    author: 'Grace Hopper',
    isbn: '978-1-1',
    category: 'Computer Science',
    totalCopies: 3,
    availableCopies: 2,
  ),
  BookModel(
    id: '2',
    title: 'Old Novel',
    author: 'Writer',
    category: 'English and Literature',
    totalCopies: 1,
    availableCopies: 0,
  ),
  BookModel(
    id: '3',
    title: 'Archived manual',
    author: 'Writer',
    category: 'Computer Science',
    totalCopies: 2,
    availableCopies: 2,
    isActive: false,
  ),
];

class _FakeBookRepository implements BookRepository {
  final _pages = StreamController<BookPage>.broadcast();
  @override
  Stream<BookPage> streamBooks({required bool includeArchived}) {
    final list = _books.where((b) => includeArchived || b.isActive).toList();
    return Stream<BookPage>.multi((sink) {
      sink.add(BookPage(books: list, lastDocument: null, hasMore: false));
      final sub = _pages.stream.listen(sink.add, onError: sink.addError);
      sink.onCancel = sub.cancel;
    });
  }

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
  Future<String> createBook(BookModel book) async => 'new-id';
  @override
  Future<void> updateBook(BookModel book) async {}
  @override
  Future<void> setActive(String id, bool active) async {}
  void dispose() => _pages.close();
}
