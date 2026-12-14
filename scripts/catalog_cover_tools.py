#!/usr/bin/env python3
"""Bounded, resumable read-only audit and recovery of catalog cover references."""
import argparse
import calendar
import importlib.util
import json
import re
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / 'data/enriched/catalog.json'
CACHE = ROOT / 'data/enriched/cover_audit_cache.json'
VERIFY_STATE = ROOT / 'data/enriched/verification_state.json'
SPEC = importlib.util.spec_from_file_location('catalog_enrich', ROOT / 'scripts/catalog_enrich.py')
ENRICH = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ENRICH)


def read_cache(path=CACHE):
    try:
        value = json.loads(Path(path).read_text(encoding='utf-8'))
        if value.get('version') != 1:
            return {'version': 1, 'covers': {}, 'recovery': {}, 'lookups': {}}
        return value
    except FileNotFoundError:
        return {'version': 1, 'covers': {}, 'recovery': {}, 'lookups': {}}


def write_cache(cache, path=CACHE):
    path = Path(path)
    temp = path.with_suffix(path.suffix + '.tmp')
    temp.write_text(json.dumps(cache, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    temp.replace(path)


def books_from(path=CATALOG):
    rows = json.loads(Path(path).read_text(encoding='utf-8'))['books']
    if not isinstance(rows, list):
        raise ValueError('Catalog books must be a list.')
    return rows


def audit(books, cache, *, limit, timeout, refresh, contact_email, cache_path=CACHE):
    targets = []
    now = time.time()
    for book in books:
        url = book.get('coverUrl')
        if not url:
            continue
        old = cache['covers'].get(url, {})
        checked = old.get('checkedAt')
        recent_error = old.get('status') == 'network_error' and checked and now - _timestamp(checked) < 3600
        if refresh or (old.get('status') not in ('valid', 'broken') and not recent_error):
            targets.append(book)
    if limit:
        targets = targets[:limit]
    done = 0
    for index, book in enumerate(targets, 1):
        url = book['coverUrl']
        print(f'Checking {index}/{len(targets)}: {book["id"]}', flush=True)
        try:
            valid = ENRICH.validate_cover(url, timeout=timeout, email=contact_email)
            cache['covers'][url] = {
                'status': 'valid' if valid else 'broken',
                'checkedAt': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()),
            }
        except Exception as error:
            cache['covers'][url] = {
                'status': 'network_error', 'error': str(error)[:300],
                'checkedAt': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()),
            }
        write_cache(cache, cache_path)
        done += 1
    counts = {'valid': 0, 'broken': 0, 'network_error': 0}
    for book in books:
        if book.get('coverUrl'):
            status = cache['covers'].get(book['coverUrl'], {}).get('status')
            if status in counts:
                counts[status] += 1
    print(f"Catalog records: {len(books)}; cover references: {sum(bool(b.get('coverUrl')) for b in books)}")
    print(f"Valid: {counts['valid']}; broken: {counts['broken']}; unresolved/network errors: {counts['network_error']}")
    print(f"Missing references: {sum(not b.get('coverUrl') for b in books)}; checked this run: {done}")
    for book in books:
        if book.get('coverUrl') and cache['covers'].get(book['coverUrl'], {}).get('status') == 'broken':
            print(f"BROKEN {book['id']} | {book['title']} | {book['coverUrl']}")


def recover(books, cache, verification, *, limit, timeout, refresh, contact_email, cache_path=CACHE):
    targets = []
    now = time.time()
    for book in books:
        if book.get('coverUrl'):
            continue
        prior = cache['recovery'].get(book['id'], {})
        checked = prior.get('checkedAt')
        recent_error = prior.get('status') == 'network_error' and checked and now - _timestamp(checked) < 3600
        if refresh or (prior.get('status') not in ('candidate', 'not_found') and not recent_error):
            targets.append(book)
    if limit:
        targets = targets[:limit]
    for index, book in enumerate(targets, 1):
        prior = cache['recovery'].get(book['id'])
        print(f'Resolving {index}/{len(targets)}: {book["title"]}', flush=True)
        result = {'status': 'not_found', 'candidates': []}
        try:
            candidate = None
            isbn = book.get('isbn', '')
            if isbn and ENRICH.valid_isbn(isbn):
                edition = ENRICH.request_json(
                    f"https://openlibrary.org/isbn/{re.sub(r'[\s-]', '', isbn)}.json",
                    email=contact_email,
                    timeout=timeout,
                    max_attempts=1,
                )
                edition_key = (edition.get('key') or '').split('/')[-1]
                work_keys = [w.get('key', '').split('/')[-1] for w in edition.get('works', [])]
                returned_isbns = []
                for field in ('isbn_10', 'isbn_13'):
                    values = edition.get(field, [])
                    if isinstance(values, str):
                        values = [values]
                    if isinstance(values, list):
                        returned_isbns.extend(re.sub(r'[\s-]', '', value) for value in values if isinstance(value, str))
                cover_id = next((value for value in edition.get('covers', [])
                                 if isinstance(value, int) and value > 0), None)
                if (re.fullmatch(r'OL\d+M', edition_key) and
                        any(re.fullmatch(r'OL\d+W', key) for key in work_keys) and
                        ENRICH.re.sub(r'[\s-]', '', isbn) in returned_isbns and cover_id):
                    candidate = {
                        'title': edition.get('title') or book['title'],
                        'author': book['author'], 'isbn': isbn,
                        'openLibraryWorkId': next(key for key in work_keys if re.fullmatch(r'OL\d+W', key)),
                        'openLibraryEditionId': edition_key,
                        'coverId': cover_id,
                        'coverUrl': f'https://covers.openlibrary.org/b/id/{cover_id}-M.jpg?default=false',
                        'evidence': 'catalog ISBN matched the returned edition and linked work',
                    }
            if candidate is None:
                trusted = verification.get('verified', {}).get(book['id'], {})
                work_id, edition_id = book.get('openLibraryWorkId'), book.get('openLibraryEditionId')
                if (trusted.get('workVerified') and trusted.get('editionVerified') and
                        trusted.get('authorVerified') and re.fullmatch(r'OL\d+W', work_id or '') and
                        re.fullmatch(r'OL\d+M', edition_id or '')):
                    edition = ENRICH.request_json(
                        f'https://openlibrary.org/books/{edition_id}.json',
                        email=contact_email, timeout=timeout, max_attempts=1,
                    )
                    linked_works = [w.get('key', '').split('/')[-1] for w in edition.get('works', [])]
                    same_title = ENRICH.normalize_match_text(edition.get('title')) == ENRICH.normalize_match_text(book['title'])
                    cover_id = next((value for value in edition.get('covers', [])
                                     if isinstance(value, int) and value > 0), None)
                    if edition.get('key', '').split('/')[-1] == edition_id and work_id in linked_works and same_title and cover_id:
                        candidate = {
                            'title': edition['title'], 'author': book['author'],
                            'isbn': isbn, 'openLibraryWorkId': work_id,
                            'openLibraryEditionId': edition_id, 'coverId': cover_id,
                            'coverUrl': f'https://covers.openlibrary.org/b/id/{cover_id}-M.jpg?default=false',
                            'evidence': 'previously verified catalog work and edition IDs matched the edition response',
                        }
            if candidate and candidate.get('coverUrl'):
                valid = ENRICH.validate_cover(candidate['coverUrl'], timeout=timeout, email=contact_email)
                if valid:
                    result = {'status': 'candidate', 'candidates': [candidate]}
                    cache['covers'][candidate['coverUrl']] = {
                        'status': 'valid',
                        'checkedAt': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()),
                    }
                else:
                    result = {'status': 'not_found', 'candidates': [], 'reason': 'candidate cover did not validate'}
        except Exception as error:
            result = {'status': 'network_error', 'candidates': [], 'error': str(error)[:300]}
        result['checkedAt'] = time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())
        cache['recovery'][book['id']] = result
        write_cache(cache, cache_path)
        if result['candidates']:
            row = result['candidates'][0]
            print(f"  verified cover candidate: {row['coverUrl']} ({row['evidence']})", flush=True)
        else:
            print(f"  {result['status']}: {result.get('error', result.get('reason', 'no exact edition cover found'))}", flush=True)
    for book in books:
        result = cache['recovery'].get(book['id'], {})
        for candidate in result.get('candidates', []):
            print(f"CANDIDATE {book['id']} | {book['title']} | {candidate['coverUrl']} | {candidate.get('evidence')}")


def discover_missing(books, cache, verification, *, limit, timeout, contact_email,
                     cache_path=CACHE, start=0, refresh=False):
    """Search exact title/author Open Library works, caching each bounded result."""
    cache.setdefault('discoveries', {})
    cache.setdefault('lookups', {})
    pending = [
        book for book in books
        if not book.get('coverUrl') and
        (refresh or book['id'] not in cache['discoveries'])
    ]
    targets = pending[start:start + limit]
    for index, book in enumerate(targets, 1):
        print(f"Searching missing cover {index}/{len(targets)}: {book['title']}", flush=True)
        result = {'status': 'not_found', 'candidates': []}
        try:
            fetcher = lambda url, email=None: ENRICH.request_json(
                url, email=contact_email, timeout=timeout, max_attempts=1,
            )
            matches = ENRICH.lookup(
                title=book['title'], author=book['author'], cache=cache['lookups'],
                fetcher=fetcher, pause=None,
            )
            prior = verification.get('verified', {}).get(book['id'], {})
            trusted_work = book.get('openLibraryWorkId') if prior.get('workVerified') else None
            for doc in matches.get('candidates', []):
                title_score, _ = ENRICH.title_relevance(
                    book['title'], doc.get('title'), book['author'],
                )
                author_score, _ = ENRICH.author_relevance(
                    book['author'], doc.get('author_name') or [],
                )
                work_id = (doc.get('key') or '').split('/')[-1]
                cover_id = doc.get('cover_i')
                if (title_score < 3 or author_score < 2 or
                        not re.fullmatch(r'OL\d+W', work_id) or
                        (trusted_work and work_id != trusted_work) or
                        not isinstance(cover_id, int) or cover_id <= 0):
                    continue
                url = f'https://covers.openlibrary.org/b/id/{cover_id}-M.jpg?default=false'
                if not ENRICH.validate_cover(url, timeout=timeout, email=contact_email):
                    continue
                candidate = {
                    'title': doc.get('title'), 'author': ', '.join(doc.get('author_name') or []),
                    'isbn': book.get('isbn') or '', 'openLibraryWorkId': work_id,
                    'coverId': cover_id, 'coverUrl': url,
                    'referenceLevel': 'work',
                    'evidence': 'exact normalized title and matching author on the same Open Library work record',
                }
                result = {'status': 'candidate', 'candidates': [candidate]}
                cache['covers'][url] = {
                    'status': 'valid',
                    'checkedAt': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()),
                }
                break
            # If the work page itself has no image, inspect only a small prefix
            # of editions linked from the previously verified catalog work.
            if not result['candidates']:
                prior = verification.get('verified', {}).get(book['id'], {})
                work_id = book.get('openLibraryWorkId')
                if (prior.get('workVerified') and prior.get('authorVerified') and
                        re.fullmatch(r'OL\d+W', work_id or '')):
                    listing = ENRICH.request_json(
                        f'https://openlibrary.org/works/{work_id}/editions.json?limit=12',
                        email=contact_email, timeout=timeout, max_attempts=1,
                    )
                    checked = 0
                    for entry in listing.get('entries', []):
                        edition_id = (entry.get('key') or '').split('/')[-1]
                        if (not re.fullmatch(r'OL\d+M', edition_id) or
                                edition_id == book.get('openLibraryEditionId')):
                            continue
                        if checked >= 5:
                            break
                        checked += 1
                        edition = ENRICH.request_json(
                            f'https://openlibrary.org/books/{edition_id}.json',
                            email=contact_email, timeout=timeout, max_attempts=1,
                        )
                        linked_works = [w.get('key', '').split('/')[-1]
                                        for w in edition.get('works', [])]
                        title_score, _ = ENRICH.title_relevance(
                            book['title'], edition.get('title'), book['author'],
                        )
                        languages = [v.get('key', '').split('/')[-1]
                                     for v in edition.get('languages', [])
                                     if isinstance(v, dict)]
                        covers = edition.get('covers', [])
                        cover_id = next((v for v in covers
                                         if isinstance(v, int) and v > 0), None)
                        if (edition.get('key', '').split('/')[-1] != edition_id or
                                work_id not in linked_works or title_score < 3 or
                                (languages and 'eng' not in languages) or not cover_id):
                            continue
                        url = f'https://covers.openlibrary.org/b/id/{cover_id}-M.jpg?default=false'
                        if not ENRICH.validate_cover(url, timeout=timeout, email=contact_email):
                            continue
                        candidate = {
                            'title': edition.get('title'), 'author': book['author'],
                            'isbn': next((value for field in ('isbn_13', 'isbn_10')
                                          for value in ENRICH.as_list(edition.get(field))
                                          if isinstance(value, str) and ENRICH.valid_isbn(value)), ''),
                            'openLibraryWorkId': work_id,
                            'openLibraryEditionId': edition_id, 'coverId': cover_id,
                            'coverUrl': url, 'referenceLevel': 'edition',
                            'evidence': 'alternate edition linked to the verified catalog work with an exact title match',
                        }
                        result = {'status': 'candidate', 'candidates': [candidate]}
                        cache['covers'][url] = {
                            'status': 'valid',
                            'checkedAt': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()),
                        }
                        break
        except Exception as error:
            result = {'status': 'network_error', 'candidates': [], 'error': str(error)[:300]}
        result['checkedAt'] = time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())
        cache['discoveries'][book['id']] = result
        write_cache(cache, cache_path)
        if result['candidates']:
            candidate = result['candidates'][0]
            print(f"  candidate: {candidate['coverUrl']} ({candidate['evidence']})", flush=True)
        else:
            print(f"  {result['status']}", flush=True)
    print(f"Missing records searched this run: {len(targets)}; cached total: {len(cache['discoveries'])}")
    for book in books:
        for candidate in cache['discoveries'].get(book['id'], {}).get('candidates', []):
            print(f"WORK CANDIDATE {book['id']} | {book['title']} | {candidate['coverUrl']}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', choices=('audit', 'recover', 'discover'))
    parser.add_argument('--catalog', default=str(CATALOG))
    parser.add_argument('--cache', default=str(CACHE))
    parser.add_argument('--limit', type=int, default=12, help='Maximum records processed this run; default 12')
    parser.add_argument('--timeout', type=int, default=6, help='Per-request timeout in seconds; maximum 15')
    parser.add_argument('--refresh', action='store_true', help='Recheck cached results')
    parser.add_argument('--start', type=int, default=0, help='Starting offset for bounded discovery batches')
    parser.add_argument('--contact-email', default=None)
    parser.add_argument('--verification-state', default=str(VERIFY_STATE))
    args = parser.parse_args()
    if args.limit < 0 or args.start < 0 or args.timeout < 1 or args.timeout > 15:
        parser.error('--limit and --start must be nonnegative; --timeout must be between 1 and 15.')
    books = books_from(args.catalog)
    cache = read_cache(args.cache)
    if args.command == 'audit':
        audit(books, cache, limit=args.limit, timeout=args.timeout,
              refresh=args.refresh, contact_email=args.contact_email, cache_path=args.cache)
    elif args.command == 'recover':
        verification = json.loads(Path(args.verification_state).read_text(encoding='utf-8'))
        recover(books, cache, verification, limit=args.limit, timeout=args.timeout,
                refresh=args.refresh, contact_email=args.contact_email, cache_path=args.cache)
    else:
        verification = json.loads(Path(args.verification_state).read_text(encoding='utf-8'))
        discover_missing(books, cache, verification, limit=args.limit, timeout=args.timeout,
                         contact_email=args.contact_email, cache_path=args.cache,
                         start=args.start, refresh=args.refresh)


def _timestamp(value):
    try:
        return calendar.timegm(time.strptime(value, '%Y-%m-%dT%H:%M:%SZ'))
    except (TypeError, ValueError):
        return 0


if __name__ == '__main__':
    main()
