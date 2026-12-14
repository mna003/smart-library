import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/book_model.dart';

abstract interface class BookRepository {
  Stream<BookPage> streamBooks({required bool includeArchived});
  Future<BookPage> fetchMore({
    required bool includeArchived,
    DocumentSnapshot? after,
  });
  Future<BookModel?> fetchBook(String id);
  Future<List<BookModel>> findByIsbn(String isbn);
  Future<String> createBook(BookModel book);
  Future<void> updateBook(BookModel book);
  Future<void> setActive(String id, bool active);
}

class BookService implements BookRepository {
  BookService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  CollectionReference<Map<String, dynamic>> get _books =>
      _firestore.collection('books');
  static const pageSize = 150;

  Query<Map<String, dynamic>> _query({required bool includeArchived}) {
    if (includeArchived) return _books.orderBy('title').limit(pageSize);
    // A simple equality query uses Firestore's built-in single-field index.
    return _books.where('isActive', isEqualTo: true).limit(pageSize);
  }

  @override
  Stream<BookPage> streamBooks({required bool includeArchived}) =>
      _query(includeArchived: includeArchived).snapshots().map(_page);

  @override
  Future<BookPage> fetchMore({
    required bool includeArchived,
    DocumentSnapshot? after,
  }) async {
    Query<Map<String, dynamic>> query = _query(
      includeArchived: includeArchived,
    );
    if (after != null) query = query.startAfterDocument(after);
    return _page(await query.get());
  }

  BookPage _page(QuerySnapshot<Map<String, dynamic>> snapshot) {
    final books = snapshot.docs
        .map((doc) => BookModel.fromMap(doc.id, doc.data()))
        .toList();
    books.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    return BookPage(
      books: books,
      lastDocument: snapshot.docs.isEmpty ? null : snapshot.docs.last,
      hasMore: snapshot.docs.length == pageSize,
    );
  }

  @override
  Future<BookModel?> fetchBook(String id) async {
    final doc = await _books.doc(id).get();
    return doc.exists && doc.data() != null
        ? BookModel.fromMap(doc.id, doc.data()!)
        : null;
  }

  @override
  Future<List<BookModel>> findByIsbn(String isbn) async {
    if (isbn.isEmpty) return const [];
    final snapshot = await _books
        .where('isbn', isEqualTo: isbn)
        .limit(20)
        .get();
    return snapshot.docs
        .map((doc) => BookModel.fromMap(doc.id, doc.data()))
        .toList(growable: false);
  }

  @override
  Future<String> createBook(BookModel book) async {
    book.availableAfterTotalChange(book.totalCopies);
    if (book.availableCopies != book.totalCopies) {
      throw StateError('New books must start with every copy available.');
    }
    final reference = _books.doc();
    final data = book.copyWith().toFirestore(creating: true)
      ..['id'] = reference.id;
    await reference.set(data);
    return reference.id;
  }

  @override
  Future<void> updateBook(BookModel book) async {
    final reference = _books.doc(book.id);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(reference);
      if (!snapshot.exists || snapshot.data() == null) {
        throw StateError('Book not found.');
      }
      final existing = BookModel.fromMap(snapshot.id, snapshot.data()!);
      final updated = book.copyWith(
        availableCopies: existing.availableAfterTotalChange(book.totalCopies),
      );
      final update = updated.toFirestore()
        ..remove('id')
        ..remove('createdAt');
      final existingData = snapshot.data()!;
      for (final marker in const [
        'lastBorrowRequestId',
        'lastBorrowLoanId',
        'lastReturnLoanId',
      ]) {
        if (existingData.containsKey(marker)) {
          update[marker] = existingData[marker];
        }
      }
      transaction.update(reference, update);
    });
  }

  @override
  Future<void> setActive(String id, bool active) async {
    await _books.doc(id).update({
      'isActive': active,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}

class BookPage {
  const BookPage({
    required this.books,
    required this.lastDocument,
    required this.hasMore,
  });
  final List<BookModel> books;
  final DocumentSnapshot? lastDocument;
  final bool hasMore;
}
