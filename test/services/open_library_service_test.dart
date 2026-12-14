import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_library/models/open_library_book.dart';
import 'package:smart_library/services/open_library_service.dart';
import 'package:smart_library/utils/isbn_utils.dart';

void main() {
  group('OpenLibraryService', () {
    test(
      'parses edition metadata, identifiers, and verified cover ID',
      () async {
        late Uri requestedUri;
        final service = OpenLibraryService(
          minimumInterval: Duration.zero,
          client: MockClient((request) async {
            requestedUri = request.url;
            return http.Response(
              jsonEncode({
                'docs': [
                  {
                    'key': '/works/OL123W',
                    'title': 'Example Book',
                    'author_name': ['A. Author'],
                    'first_publish_year': 1984,
                    'editions': {
                      'docs': [
                        {
                          'key': '/books/OL456M',
                          'title': 'Example Book: Second Edition',
                          'isbn': ['9780306406157'],
                          'publisher': ['Example Press'],
                          'publish_date': '1992',
                          'covers': [812345],
                          'description': {'value': 'An original summary.'},
                        },
                      ],
                    },
                  },
                ],
              }),
              200,
            );
          }),
        );
        final results = await service.searchBooks(title: 'Example Book');
        final result = results.single;

        expect(requestedUri.scheme, 'https');
        expect(requestedUri.host, 'openlibrary.org');
        expect(requestedUri.queryParameters['title'], 'Example Book');
        expect(result, isA<OpenLibraryBook>());
        expect(result.title, 'Example Book: Second Edition');
        expect(result.authorLabel, 'A. Author');
        expect(result.primaryIsbn, '9780306406157');
        expect(result.publicationYear, 1992);
        expect(result.publishers, ['Example Press']);
        expect(result.workId, 'OL123W');
        expect(result.editionId, 'OL456M');
        expect(result.description, 'An original summary.');
        expect(
          result.coverUrl,
          'https://covers.openlibrary.org/b/id/812345-M.jpg?default=false',
        );
        service.dispose();
      },
    );

    test(
      'does not invent optional metadata when the response omits it',
      () async {
        final service = OpenLibraryService(
          minimumInterval: Duration.zero,
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'docs': [
                  {
                    'key': '/works/OL123W',
                    'title': 'Title',
                    'author_name': ['Writer'],
                  },
                ],
              }),
              200,
            ),
          ),
        );
        final result = (await service.searchBooks(title: 'Title')).single;
        expect(result.isbns, isEmpty);
        expect(result.publishers, isEmpty);
        expect(result.publicationYear, isNull);
        expect(result.description, isEmpty);
        expect(result.coverUrl, isNull);
        expect(result.editionId, isNull);
        service.dispose();
      },
    );

    test(
      'returns no match on 404, caches repeats, and reports network failures',
      () async {
        var calls = 0;
        final service = OpenLibraryService(
          minimumInterval: Duration.zero,
          client: MockClient((_) async {
            calls++;
            return http.Response('', 404);
          }),
        );
        expect(await service.searchBooks(author: 'Nobody'), isEmpty);
        expect(await service.searchBooks(author: 'Nobody'), isEmpty);
        expect(calls, 1);
        service.dispose();

        final broken = OpenLibraryService(
          minimumInterval: Duration.zero,
          client: MockClient((_) async => throw Exception('offline')),
        );
        await expectLater(
          broken.searchBooks(title: 'Title'),
          throwsA(isA<OpenLibraryException>()),
        );
        broken.dispose();
      },
    );

    test('validates ISBN before contacting Open Library', () async {
      var calls = 0;
      final service = OpenLibraryService(
        minimumInterval: Duration.zero,
        client: MockClient((_) async {
          calls++;
          return http.Response('{}', 200);
        }),
      );
      expect(IsbnUtils.isValid('0306406152'), isTrue);
      expect(IsbnUtils.isValid('9780306406157'), isTrue);
      expect(IsbnUtils.isValid('9780306406158'), isFalse);
      await expectLater(
        service.findByIsbn('9780306406158'),
        throwsA(isA<OpenLibraryException>()),
      );
      expect(calls, 0);
      service.dispose();
    });
  });
}
