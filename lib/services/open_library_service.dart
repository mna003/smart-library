import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/open_library_book.dart';
import '../utils/isbn_utils.dart';

class OpenLibraryException implements Exception {
  const OpenLibraryException(this.message);
  final String message;
  @override
  String toString() => message;
}

class OpenLibraryService {
  OpenLibraryService({
    http.Client? client,
    this.minimumInterval = const Duration(milliseconds: 1100),
    String? contactEmail,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _contactEmail =
           contactEmail ??
           const String.fromEnvironment('OPEN_LIBRARY_CONTACT_EMAIL');

  final http.Client _client;
  final bool _ownsClient;
  final String _contactEmail;
  final Duration minimumInterval;
  final Map<String, List<OpenLibraryBook>> _cache = {};
  Future<void> _requestQueue = Future<void>.value();
  DateTime? _lastRequestAt;
  static const _fields =
      'key,title,author_name,first_publish_year,first_sentence,isbn,publisher,cover_i,editions,editions.key,editions.title,editions.isbn,editions.publisher,editions.publish_date,editions.covers,editions.description';

  Future<OpenLibraryBook?> findByIsbn(String isbn) async {
    final normalized = IsbnUtils.normalize(isbn);
    if (!IsbnUtils.isValid(normalized)) {
      throw const OpenLibraryException('Enter a valid ISBN-10 or ISBN-13.');
    }
    final results = await _search(
      {'isbn': normalized},
      cacheKey: 'isbn:$normalized',
      limit: 5,
    );
    if (results.isEmpty) return null;
    return results.firstWhere(
      (book) => book.isbns.any(
        (candidate) => IsbnUtils.normalize(candidate) == normalized,
      ),
      orElse: () => results.first,
    );
  }

  Future<List<OpenLibraryBook>> searchBooks({
    String? title,
    String? author,
  }) async {
    final cleanTitle = title?.trim() ?? '';
    final cleanAuthor = author?.trim() ?? '';
    if (cleanTitle.isEmpty && cleanAuthor.isEmpty) {
      throw const OpenLibraryException('Enter a title or author to search.');
    }
    final params = <String, String>{
      if (cleanTitle.isNotEmpty) 'title': cleanTitle,
      if (cleanAuthor.isNotEmpty) 'author': cleanAuthor,
    };
    return _search(
      params,
      cacheKey:
          'search:${cleanTitle.toLowerCase()}|${cleanAuthor.toLowerCase()}',
      limit: 10,
    );
  }

  Future<List<OpenLibraryBook>> _search(
    Map<String, String> params, {
    required String cacheKey,
    required int limit,
  }) async {
    final cached = _cache[cacheKey];
    if (cached != null) return cached;
    final uri = Uri.https('openlibrary.org', '/search.json', {
      ...params,
      'fields': _fields,
      'limit': '$limit',
      'lang': 'en',
    });
    final decoded = await _getJson(uri);
    if (decoded == null) {
      _cache[cacheKey] = const [];
      if (_cache.length > 100) _cache.remove(_cache.keys.first);
      return const [];
    }
    final docs = decoded['docs'];
    if (docs is! List) {
      throw const OpenLibraryException(
        'Open Library returned an unexpected response.',
      );
    }
    final results = docs
        .whereType<Map>()
        .map(
          (doc) => OpenLibraryBook.fromSearchDocument(
            Map<String, dynamic>.from(doc),
          ),
        )
        .where((book) => book.title.isNotEmpty && book.authorLabel.isNotEmpty)
        .toList(growable: false);
    _cache[cacheKey] = results;
    if (_cache.length > 100) _cache.remove(_cache.keys.first);
    return results;
  }

  Future<Map<String, dynamic>?> _getJson(Uri uri) async {
    final completer = Completer<Map<String, dynamic>?>();
    _requestQueue = _requestQueue
        .then((_) async {
          final previous = _lastRequestAt;
          if (previous != null) {
            final remaining =
                minimumInterval - DateTime.now().difference(previous);
            if (remaining > Duration.zero) {
              await Future<void>.delayed(remaining);
            }
          }
          try {
            final headers = <String, String>{
              'Accept': 'application/json',
              'User-Agent': _contactEmail.trim().isEmpty
                  ? 'SmartLibrary/1.0 (human-initiated catalog lookup)'
                  : 'SmartLibrary/1.0 ($_contactEmail)',
            };
            final response = await _client
                .get(uri, headers: headers)
                .timeout(const Duration(seconds: 12));
            _lastRequestAt = DateTime.now();
            if (response.statusCode == 404) {
              completer.complete(null);
              return;
            }
            if (response.statusCode == 429) {
              throw const OpenLibraryException(
                'Open Library is rate limiting requests. Wait a moment and try again.',
              );
            }
            if (response.statusCode < 200 || response.statusCode >= 300) {
              throw OpenLibraryException(
                'Open Library returned HTTP ${response.statusCode}. Try again later.',
              );
            }
            final decoded = jsonDecode(response.body);
            if (decoded is! Map) {
              throw const OpenLibraryException(
                'Open Library returned invalid JSON.',
              );
            }
            completer.complete(Map<String, dynamic>.from(decoded));
          } on TimeoutException {
            completer.completeError(
              const OpenLibraryException(
                'Open Library took too long to respond. Check your connection and retry.',
              ),
            );
          } on FormatException {
            completer.completeError(
              const OpenLibraryException('Open Library returned invalid JSON.'),
            );
          } on OpenLibraryException catch (error) {
            completer.completeError(error);
          } catch (_) {
            completer.completeError(
              const OpenLibraryException(
                'Could not reach Open Library. Check your connection and retry.',
              ),
            );
          }
        })
        .catchError((Object error) {
          if (!completer.isCompleted) completer.completeError(error);
        });
    return completer.future;
  }

  static String normalizeIsbn(String value) => IsbnUtils.normalize(value);
  static bool isValidIsbn(String value) => IsbnUtils.isValid(value);

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
