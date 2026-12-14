import 'package:cloud_firestore/cloud_firestore.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/book_model.dart';
import '../services/book_service.dart';
import '../utils/isbn_utils.dart';

class BookProvider extends ChangeNotifier {
  BookProvider({BookRepository? service}) : _service = service ?? BookService();
  final BookRepository _service;
  StreamSubscription<BookPage>? _subscription;
  Object? _watchHandle;
  List<BookModel> _books = [];
  List<BookModel> _firstPageBooks = [];
  final List<BookModel> _additionalBooks = [];
  bool _isAdmin = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  DocumentSnapshot? _lastDocument;
  String? _error;
  String _search = '';
  String? _category;
  bool _availableOnly = false;
  bool? _activeFilter = true;

  List<BookModel> get books => List.unmodifiable(_books);
  bool get isLoading => _loading;
  bool get isLoadingMore => _loadingMore;
  bool get hasMore => _hasMore;
  String? get error => _error;
  String get search => _search;
  String? get category => _category;
  bool get availableOnly => _availableOnly;
  bool? get activeFilter => _activeFilter;
  int get loadedCount => _books.length;

  List<BookModel> get filteredBooks {
    final term = _search.trim().toLowerCase();
    return _books
        .where((book) {
          if (!_isAdmin && !book.isActive) return false;
          if (_activeFilter == true && !book.isActive) return false;
          if (_activeFilter == false && book.isActive) return false;
          if (_category != null && book.category != _category) return false;
          if (_availableOnly && book.availableCopies == 0) return false;
          if (term.isEmpty) return true;
          return book.title.toLowerCase().contains(term) ||
              book.author.toLowerCase().contains(term) ||
              book.isbn.toLowerCase().contains(term);
        })
        .toList(growable: false);
  }

  List<BookModel> get availablePreview => _books
      .where((book) => book.isActive && book.availableCopies > 0)
      .take(4)
      .toList(growable: false);

  Object watchBooks({required bool administrator}) {
    if (_subscription != null && administrator == _isAdmin) {
      return _watchHandle!;
    }
    _isAdmin = administrator;
    _watchHandle = Object();
    _subscription?.cancel();
    _books = [];
    _firstPageBooks = [];
    _additionalBooks.clear();
    _loading = true;
    _error = null;
    _lastDocument = null;
    _hasMore = false;
    _listen();
    return _watchHandle!;
  }

  void _listen() {
    _subscription = _service
        .streamBooks(includeArchived: _isAdmin)
        .listen(
          (page) {
            _firstPageBooks = page.books;
            _rebuildBooks();
            _lastDocument = page.lastDocument;
            _hasMore = page.hasMore;
            _loading = false;
            _error = null;
            notifyListeners();
          },
          onError: (Object error) {
            _loading = false;
            _error = 'Could not load books. Check your connection and access, then retry.';
            notifyListeners();
          },
        );
  }

  void _rebuildBooks() {
    final seen = <String>{};
    _books =
        [
          ..._firstPageBooks,
          ..._additionalBooks,
        ].where((book) => seen.add(book.id)).toList()..sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
  }

  void setSearch(String value) {
    _search = value;
    notifyListeners();
  }

  void setCategory(String? value) {
    _category = value;
    notifyListeners();
  }

  void setAvailableOnly(bool value) {
    _availableOnly = value;
    notifyListeners();
  }

  void setActiveFilter(bool? value) {
    _activeFilter = value;
    notifyListeners();
  }

  void clearFilters() {
    _search = '';
    _category = null;
    _availableOnly = false;
    _activeFilter = true;
    notifyListeners();
  }

  Future<void> loadMore() async {
    if (!_hasMore || _loadingMore || _lastDocument == null) return;
    _loadingMore = true;
    _error = null;
    notifyListeners();
    try {
      final page = await _service.fetchMore(
        includeArchived: _isAdmin,
        after: _lastDocument,
      );
      final known = _books.map((book) => book.id).toSet();
      _additionalBooks.addAll(
        page.books.where((book) => !known.contains(book.id)),
      );
      _rebuildBooks();
      _lastDocument = page.lastDocument;
      _hasMore = page.hasMore;
    } catch (_) {
      _error = 'Could not load more books. Please try again.';
    } finally {
      _loadingMore = false;
      notifyListeners();
    }
  }

  Future<String?> save(BookModel book, {required bool isNew}) async {
    try {
      if (isNew) {
        await _service.createBook(book);
      } else {
        await _service.updateBook(book);
      }
      return null;
    } catch (error) {
      return error is StateError
          ? error.message
          : 'Could not save the book. Check your connection and permissions.';
    }
  }

  Future<List<BookModel>> findByIsbn(String isbn) async {
    final normalized = IsbnUtils.normalize(isbn);
    if (normalized.isEmpty) return const [];
    final fromFirestore = await _service.findByIsbn(normalized);
    final matches = <String, BookModel>{
      for (final book in [..._books, ...fromFirestore])
        if (IsbnUtils.normalize(book.isbn) == normalized) book.id: book,
    };
    return matches.values.toList(growable: false);
  }

  Future<String?> setArchived(BookModel book, {required bool archived}) async {
    try {
      await _service.setActive(book.id, !archived);
      return null;
    } catch (_) {
      return 'Could not update this book. Check your connection and permissions.';
    }
  }

  Future<void> retry() async {
    _subscription?.cancel();
    _subscription = null;
    _loading = true;
    _error = null;
    notifyListeners();
    _listen();
  }

  void stopWatching([Object? handle]) {
    if (handle != null && !identical(handle, _watchHandle)) return;
    _subscription?.cancel();
    _subscription = null;
    _watchHandle = null;
    _books = [];
    _firstPageBooks = [];
    _additionalBooks.clear();
    _lastDocument = null;
    _hasMore = false;
    _loading = true;
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
