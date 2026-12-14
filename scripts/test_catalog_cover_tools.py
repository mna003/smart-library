import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from scripts import catalog_cover_tools as tools


class CoverToolsTests(unittest.TestCase):
    def test_audit_persists_verified_urls_and_skips_them_on_resume(self):
        with tempfile.TemporaryDirectory() as directory:
            cache_path = Path(directory) / 'cache.json'
            cache = tools.read_cache(cache_path)
            books = [{'id': 'one', 'title': 'One', 'coverUrl': 'https://covers.openlibrary.org/b/id/1-M.jpg?default=false'}]
            with patch.object(tools.ENRICH, 'validate_cover', return_value=True) as validate:
                tools.audit(books, cache, limit=1, timeout=2, refresh=False, contact_email=None, cache_path=cache_path)
                tools.audit(books, cache, limit=1, timeout=2, refresh=False, contact_email=None, cache_path=cache_path)
                self.assertEqual(validate.call_count, 1)
            self.assertEqual(tools.read_cache(cache_path)['covers'][books[0]['coverUrl']]['status'], 'valid')

    def test_recovery_requires_exact_isbn_and_a_valid_image_before_staging(self):
        with tempfile.TemporaryDirectory() as directory:
            cache_path = Path(directory) / 'cache.json'
            cache = tools.read_cache(cache_path)
            book = {'id': 'one', 'title': 'Example Book', 'author': 'Author', 'isbn': '9780306406157', 'coverUrl': None}
            edition = {
                'key': '/books/OL456M', 'works': [{'key': '/works/OL123W'}],
                'isbn_13': ['9780306406157'], 'covers': [654321], 'title': 'Example Book',
            }
            verification = {'verified': {}}
            with patch.object(tools.ENRICH, 'request_json', return_value=edition), patch.object(tools.ENRICH, 'validate_cover', return_value=True):
                tools.recover([book], cache, verification, limit=1, timeout=2, refresh=False, contact_email=None, cache_path=cache_path)
            result = tools.read_cache(cache_path)['recovery']['one']
            self.assertEqual(result['status'], 'candidate')
            self.assertEqual(result['candidates'][0]['openLibraryEditionId'], 'OL456M')
            self.assertEqual(result['candidates'][0]['coverUrl'], 'https://covers.openlibrary.org/b/id/654321-M.jpg?default=false')

    def test_missing_work_cover_discovery_requires_title_author_and_resumes(self):
        with tempfile.TemporaryDirectory() as directory:
            cache_path = Path(directory) / 'cache.json'
            cache = tools.read_cache(cache_path)
            book = {'id': 'one', 'title': 'Example Book', 'author': 'A. Author', 'coverUrl': None}
            matches = {'candidates': [
                {'key': '/works/OL123W', 'title': 'Example Book', 'author_name': ['A. Author'], 'cover_i': 654321},
                {'key': '/works/OL999W', 'title': 'Example Book', 'author_name': ['Different Person'], 'cover_i': 654322},
            ]}
            with patch.object(tools.ENRICH, 'lookup', return_value=matches) as lookup, \
                    patch.object(tools.ENRICH, 'validate_cover', return_value=True):
                tools.discover_missing([book], cache, {'verified': {}}, limit=1, timeout=2,
                                       contact_email=None, cache_path=cache_path)
                tools.discover_missing([book], cache, {'verified': {}}, limit=1, timeout=2,
                                       contact_email=None, cache_path=cache_path)
                self.assertEqual(lookup.call_count, 1)
            result = tools.read_cache(cache_path)['discoveries']['one']
            self.assertEqual(result['status'], 'candidate')
            self.assertEqual(result['candidates'][0]['openLibraryWorkId'], 'OL123W')
            self.assertEqual(result['candidates'][0]['referenceLevel'], 'work')

    def test_discovery_checks_a_bounded_alternate_edition_of_verified_work(self):
        with tempfile.TemporaryDirectory() as directory:
            cache_path = Path(directory) / 'cache.json'
            cache = tools.read_cache(cache_path)
            book = {
                'id': 'one', 'title': 'Example Book', 'author': 'A. Author',
                'openLibraryWorkId': 'OL123W', 'openLibraryEditionId': 'OL111M',
                'coverUrl': None,
            }
            def fetch(url, **kwargs):
                if url.endswith('/editions.json?limit=12'):
                    return {'entries': [{'key': '/books/OL456M'}]}
                return {
                    'key': '/books/OL456M', 'title': 'Example Book',
                    'works': [{'key': '/works/OL123W'}], 'covers': [654321],
                    'languages': [{'key': '/languages/eng'}],
                }
            with patch.object(tools.ENRICH, 'lookup', return_value={'candidates': []}), \
                    patch.object(tools.ENRICH, 'request_json', side_effect=fetch), \
                    patch.object(tools.ENRICH, 'validate_cover', return_value=True):
                tools.discover_missing(
                    [book], cache, {'verified': {'one': {
                        'workVerified': True, 'authorVerified': True,
                    }}}, limit=1, timeout=2, contact_email=None, cache_path=cache_path,
                )
            candidate = tools.read_cache(cache_path)['discoveries']['one']['candidates'][0]
            self.assertEqual(candidate['openLibraryEditionId'], 'OL456M')
            self.assertEqual(candidate['referenceLevel'], 'edition')


if __name__ == '__main__':
    unittest.main()
