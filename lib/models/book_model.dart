import 'package:cloud_firestore/cloud_firestore.dart';

class BookModel {
  const BookModel({
    required this.id,
    required this.title,
    required this.author,
    this.isbn = '',
    required this.category,
    this.description = '',
    this.publisher = '',
    this.publicationYear,
    this.coverUrl,
    this.openLibraryWorkId,
    this.openLibraryEditionId,
    this.metadataSource = 'manual',
    this.shelfLocation = '',
    required this.totalCopies,
    required this.availableCopies,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
  }) : assert(totalCopies >= 0),
       assert(availableCopies >= 0),
       assert(availableCopies <= totalCopies);

  final String id;
  final String title;
  final String author;
  final String isbn;
  final String category;
  final String description;
  final String publisher;
  final int? publicationYear;
  final String? coverUrl;
  final String? openLibraryWorkId;
  final String? openLibraryEditionId;
  final String metadataSource;
  final String shelfLocation;
  final int totalCopies;
  final int availableCopies;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  int get allocatedCopies => totalCopies - availableCopies;
  bool get isAvailable => isActive && availableCopies > 0;

  static String normalizeIsbn(String value) =>
      value.replaceAll(RegExp(r'[-\s]'), '').toUpperCase();

  void validateInventory() {
    if (totalCopies < 0 ||
        totalCopies > 100000 ||
        availableCopies < 0 ||
        availableCopies > totalCopies) {
      throw const FormatException('Book inventory values are invalid.');
    }
  }

  void validateMetadata() {
    if (!isSupportedCoverUrl(coverUrl)) {
      throw const FormatException(
        'Only Open Library cover URLs are supported.',
      );
    }
    if (openLibraryWorkId != null &&
        !RegExp(r'^OL[0-9]+W$').hasMatch(openLibraryWorkId!)) {
      throw const FormatException('Open Library work ID is invalid.');
    }
    if (openLibraryEditionId != null &&
        !RegExp(r'^OL[0-9]+M$').hasMatch(openLibraryEditionId!)) {
      throw const FormatException('Open Library edition ID is invalid.');
    }
    if (metadataSource != 'manual' && metadataSource != 'openlibrary') {
      throw const FormatException('Book metadata source is invalid.');
    }
  }

  static bool isSupportedCoverUrl(String? value) {
    if (value == null || value.isEmpty) return true;
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host == 'covers.openlibrary.org' &&
        RegExp(r'^/b/(id|olid|isbn)/[A-Za-z0-9-]+-[SML]\.jpg$')
            .hasMatch(uri.path) &&
        (uri.query.isEmpty || uri.query == 'default=false');
  }

  int availableAfterTotalChange(int newTotal) {
    validateInventory();
    if (newTotal < allocatedCopies) {
      throw StateError(
        'Total copies cannot be lower than $allocatedCopies allocated copies.',
      );
    }
    if (newTotal < 0 || newTotal > 100000) {
      throw ArgumentError.value(
        newTotal,
        'newTotal',
        'Must be between 0 and 100000.',
      );
    }
    return newTotal - allocatedCopies;
  }

  factory BookModel.fromMap(String id, Map<String, dynamic> data) {
    final total = _integer(data['totalCopies']);
    final available = _integer(data['availableCopies']);
    final rawYear = data['publicationYear'];
    final year = rawYear == null ? null : _integer(rawYear);
    if (total < 0 || total > 100000 || available < 0 || available > total) {
      throw const FormatException('Book inventory values are invalid.');
    }
    if (year != null && (year < 1000 || year > 2100)) {
      throw const FormatException('Book publication year is invalid.');
    }
    final book = BookModel(
      id: id,
      title: data['title'] as String? ?? '',
      author: data['author'] as String? ?? '',
      isbn: data['isbn'] as String? ?? '',
      category: data['category'] as String? ?? 'Other',
      description: data['description'] as String? ?? '',
      publisher: data['publisher'] as String? ?? '',
      publicationYear: year,
      coverUrl: data['coverUrl'] as String?,
      openLibraryWorkId: data['openLibraryWorkId'] as String?,
      openLibraryEditionId: data['openLibraryEditionId'] as String?,
      metadataSource: data['metadataSource'] as String? ?? 'manual',
      shelfLocation: data['shelfLocation'] as String? ?? '',
      totalCopies: total,
      availableCopies: available,
      isActive: data['isActive'] as bool? ?? false,
      createdAt: _date(data['createdAt']),
      updatedAt: _date(data['updatedAt']),
    );
    book.validateMetadata();
    return book;
  }

  BookModel copyWith({
    String? title,
    String? author,
    String? isbn,
    String? category,
    String? description,
    String? publisher,
    int? publicationYear,
    bool clearPublicationYear = false,
    String? coverUrl,
    bool clearCoverUrl = false,
    String? openLibraryWorkId,
    bool clearOpenLibraryWorkId = false,
    String? openLibraryEditionId,
    bool clearOpenLibraryEditionId = false,
    String? metadataSource,
    String? shelfLocation,
    int? totalCopies,
    int? availableCopies,
    bool? isActive,
  }) => BookModel(
    id: id,
    title: title ?? this.title,
    author: author ?? this.author,
    isbn: isbn ?? this.isbn,
    category: category ?? this.category,
    description: description ?? this.description,
    publisher: publisher ?? this.publisher,
    publicationYear: clearPublicationYear
        ? null
        : publicationYear ?? this.publicationYear,
    coverUrl: clearCoverUrl ? null : coverUrl ?? this.coverUrl,
    openLibraryWorkId: clearOpenLibraryWorkId
        ? null
        : openLibraryWorkId ?? this.openLibraryWorkId,
    openLibraryEditionId: clearOpenLibraryEditionId
        ? null
        : openLibraryEditionId ?? this.openLibraryEditionId,
    metadataSource: metadataSource ?? this.metadataSource,
    shelfLocation: shelfLocation ?? this.shelfLocation,
    totalCopies: totalCopies ?? this.totalCopies,
    availableCopies: availableCopies ?? this.availableCopies,
    isActive: isActive ?? this.isActive,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  Map<String, dynamic> toFirestore({bool creating = false}) {
    validateInventory();
    validateMetadata();
    return {
      'id': id,
      'title': title.trim(),
      'author': author.trim(),
      'isbn': isbn.trim(),
      'category': category,
      'description': description.trim(),
      'publisher': publisher.trim(),
      'publicationYear': publicationYear,
      'coverUrl': coverUrl,
      'openLibraryWorkId': openLibraryWorkId,
      'openLibraryEditionId': openLibraryEditionId,
      'metadataSource': metadataSource,
      'shelfLocation': shelfLocation.trim(),
      'totalCopies': totalCopies,
      'availableCopies': availableCopies,
      'isActive': isActive,
      if (creating) 'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  static int _integer(Object? value) {
    if (value is int) return value;
    throw const FormatException(
      'Book inventory and year fields must be integers.',
    );
  }

  static DateTime? _date(Object? value) => switch (value) {
    Timestamp stamp => stamp.toDate(),
    DateTime date => date,
    _ => null,
  };
}
