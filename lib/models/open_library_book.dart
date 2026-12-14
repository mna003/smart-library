import 'book_model.dart';

class OpenLibraryBook {
  const OpenLibraryBook({
    required this.title,
    required this.authors,
    required this.isbns,
    required this.publishers,
    required this.publicationYear,
    required this.description,
    required this.coverUrl,
    required this.workId,
    required this.editionId,
  });

  final String title;
  final List<String> authors;
  final List<String> isbns;
  final List<String> publishers;
  final int? publicationYear;
  final String description;
  final String? coverUrl;
  final String? workId;
  final String? editionId;

  String get authorLabel => authors.join(', ');
  String get primaryIsbn => isbns.firstOrNull ?? '';

  factory OpenLibraryBook.fromSearchDocument(Map<String, dynamic> json) {
    final editions = json['editions'];
    final editionDocs = editions is Map ? editions['docs'] : null;
    final edition =
        editionDocs is List &&
            editionDocs.isNotEmpty &&
            editionDocs.first is Map
        ? Map<String, dynamic>.from(editionDocs.first as Map)
        : <String, dynamic>{};

    final workId = _idFromKey(json['key'], 'works');
    final editionId =
        _idFromKey(edition['key'], 'books') ??
        _idFromKey(
          (json['editions'] is Map &&
                  editionDocs is List &&
                  editionDocs.isNotEmpty)
              ? (editionDocs.first as Map)['key']
              : null,
          'books',
        );
    final authors = _strings(json['author_name']);
    final isbns = _strings(edition['isbn']).isNotEmpty
        ? _strings(edition['isbn'])
        : _strings(json['isbn']);
    final publishers = _strings(edition['publisher']).isNotEmpty
        ? _strings(edition['publisher'])
        : _strings(json['publisher']);
    final rawYear = edition['publish_date'] ?? json['first_publish_year'];
    final year = rawYear is int ? rawYear : _year(rawYear?.toString());
    final coverIds = edition['covers'];
    final coverId = coverIds is List && coverIds.isNotEmpty
        ? coverIds.first
        : json['cover_i'];
    String? coverUrl;
    if (coverId is int && coverId > 0) {
      coverUrl =
          'https://covers.openlibrary.org/b/id/$coverId-M.jpg?default=false';
    } else if (editionId != null) {
      coverUrl =
          'https://covers.openlibrary.org/b/olid/$editionId-M.jpg?default=false';
    }
    final description =
        _description(edition['description']) ??
        _description(json['first_sentence']) ??
        _description(json['description']) ??
        '';

    return OpenLibraryBook(
      title: _string(edition['title']).isNotEmpty
          ? _string(edition['title'])
          : _string(json['title']),
      authors: authors,
      isbns: isbns,
      publishers: publishers,
      publicationYear: year,
      description: description,
      coverUrl: coverUrl,
      workId: workId,
      editionId: editionId,
    );
  }

  BookModel toBookModel() => BookModel(
    id: '',
    title: title,
    author: authorLabel,
    isbn: primaryIsbn,
    category: 'Other',
    description: description,
    publisher: publishers.firstOrNull ?? '',
    publicationYear: publicationYear,
    shelfLocation: '',
    totalCopies: 1,
    availableCopies: 1,
    coverUrl: coverUrl,
    openLibraryWorkId: workId,
    openLibraryEditionId: editionId,
    metadataSource: 'openlibrary',
  );

  static String? _idFromKey(Object? value, String collection) {
    if (value is! String) return null;
    final match = RegExp(
      '(?:^|/)$collection/'
      r'(OL[0-9]+[WM])(?:\.json)?$',
    ).firstMatch(value);
    return match?.group(1);
  }

  static List<String> _strings(Object? value) {
    if (value is String) return value.trim().isEmpty ? [] : [value.trim()];
    if (value is! List) return [];
    return value
        .whereType<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toSet()
        .toList();
  }

  static String _string(Object? value) => value is String ? value.trim() : '';

  static String? _description(Object? value) {
    if (value is String) return value.trim().isEmpty ? null : value.trim();
    if (value is Map && value['value'] is String) {
      return (value['value'] as String).trim();
    }
    if (value is List && value.isNotEmpty) return _description(value.first);
    return null;
  }

  static int? _year(String? value) {
    if (value == null) return null;
    final match = RegExp(r'\b(1[0-9]{3}|20[0-9]{2})\b').firstMatch(value);
    return match == null ? null : int.tryParse(match.group(1)!);
  }
}
