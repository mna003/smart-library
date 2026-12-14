import 'package:cloud_firestore/cloud_firestore.dart';

import '../utils/library_clock.dart';

class ReportCollection {
  const ReportCollection({
    required this.rows,
    required this.complete,
    required this.cap,
  });
  final List<Map<String, dynamic>> rows;
  final bool complete;
  final int cap;
}

class LibraryReportSnapshot {
  const LibraryReportSnapshot({
    required this.books,
    required this.students,
    required this.loans,
    required this.requests,
    required this.reservations,
    required this.extensions,
    required this.fines,
    required this.queues,
    required this.generatedAt,
  });
  final ReportCollection books,
      students,
      loans,
      requests,
      reservations,
      extensions,
      fines,
      queues;
  final DateTime generatedAt;
  bool get complete => [
    books,
    students,
    loans,
    requests,
    reservations,
    extensions,
    fines,
    queues,
  ].every((collection) => collection.complete);
}

abstract interface class LibraryReportRepository {
  Future<LibraryReportSnapshot> load();
}

class LibraryReportService implements LibraryReportRepository {
  LibraryReportService({
    FirebaseFirestore? firestore,
    this.perCollectionCap = 2000,
    LibraryClock? clock,
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _clock = clock ?? systemLibraryClock;
  final FirebaseFirestore _db;
  final LibraryClock _clock;
  final int perCollectionCap;

  @override
  Future<LibraryReportSnapshot> load() async {
    final results = await Future.wait([
      _read('books'),
      _read('users', filters: {'role': 'student'}),
      _read('issued_books'),
      _read('issue_requests'),
      _read('reservations'),
      _read('extension_requests'),
      _read('fines'),
      _read('reservation_queues'),
    ]);
    return LibraryReportSnapshot(
      books: results[0],
      students: results[1],
      loans: results[2],
      requests: results[3],
      reservations: results[4],
      extensions: results[5],
      fines: results[6],
      queues: results[7],
      generatedAt: _clock(),
    );
  }

  Future<ReportCollection> _read(
    String collection, {
    Map<String, Object>? filters,
  }) async {
    Query<Map<String, dynamic>> query = _db.collection(collection);
    for (final filter
        in filters?.entries ?? const <MapEntry<String, Object>>[]) {
      query = query.where(filter.key, isEqualTo: filter.value);
    }
    query = query.orderBy(FieldPath.documentId);
    final rows = <Map<String, dynamic>>[];
    DocumentSnapshot<Map<String, dynamic>>? cursor;
    while (rows.length < perCollectionCap) {
      final requested = (perCollectionCap - rows.length).clamp(1, 300);
      var pageQuery = query.limit(requested);
      if (cursor != null) pageQuery = pageQuery.startAfterDocument(cursor);
      final page = await pageQuery.get();
      if (page.docs.isEmpty) {
        return ReportCollection(
          rows: rows,
          complete: true,
          cap: perCollectionCap,
        );
      }
      rows.addAll(
        page.docs.map((doc) => {...doc.data(), '_documentId': doc.id}),
      );
      cursor = page.docs.last;
      if (page.docs.length < requested) {
        return ReportCollection(
          rows: rows,
          complete: true,
          cap: perCollectionCap,
        );
      }
    }
    final probe = await query.startAfterDocument(cursor!).limit(1).get();
    return ReportCollection(
      rows: rows,
      complete: probe.docs.isEmpty,
      cap: perCollectionCap,
    );
  }
}

enum ReportPeriod { today, last7Days, last30Days, allTime, custom }

class ReportDateRange {
  const ReportDateRange(this.start, this.endExclusive);
  final DateTime? start;
  final DateTime? endExclusive;
  bool contains(Object? value) {
    final date = switch (value) {
      Timestamp t => t.toDate(),
      DateTime d => d,
      _ => null,
    };
    if (date == null) return false;
    return (start == null || !date.isBefore(start!)) &&
        (endExclusive == null || date.isBefore(endExclusive!));
  }

  static ReportDateRange forPeriod(
    ReportPeriod period,
    DateTime now, {
    DateTime? customStart,
    DateTime? customEnd,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    return switch (period) {
      ReportPeriod.today => ReportDateRange(
        today,
        today.add(const Duration(days: 1)),
      ),
      ReportPeriod.last7Days => ReportDateRange(
        today.subtract(const Duration(days: 6)),
        today.add(const Duration(days: 1)),
      ),
      ReportPeriod.last30Days => ReportDateRange(
        today.subtract(const Duration(days: 29)),
        today.add(const Duration(days: 1)),
      ),
      ReportPeriod.allTime => const ReportDateRange(null, null),
      ReportPeriod.custom => ReportDateRange(
        customStart == null
            ? null
            : DateTime(customStart.year, customStart.month, customStart.day),
        customEnd == null
            ? null
            : DateTime(
                customEnd.year,
                customEnd.month,
                customEnd.day,
              ).add(const Duration(days: 1)),
      ),
    };
  }
}

String recordsToCsv(
  List<String> headers,
  Iterable<List<Object?>> rows, {
  required DateTime generatedAt,
  String? filterLabel,
}) {
  final output = StringBuffer();
  output.writeln('Report generated,${_csv(generatedAt.toIso8601String())}');
  if (filterLabel != null) output.writeln('Filters,${_csv(filterLabel)}');
  output.writeln(headers.map(_csv).join(','));
  for (final row in rows) {
    output.writeln(row.map((value) => _csv(_safeCell(value))).join(','));
  }
  return '\uFEFF$output';
}

Object? _safeCell(Object? value) {
  if (value is num && value.isFinite) return value;
  final text = value?.toString() ?? '';
  if (RegExp(r'^[\s\u0000-\u001f]*[=+\-@]').hasMatch(text)) return "'$text";
  return text;
}

String _csv(Object? value) {
  final text = value?.toString() ?? '';
  return '"${text.replaceAll('"', '""')}"';
}
