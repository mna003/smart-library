#!/usr/bin/env python3
"""Human-reviewed Open Library metadata enrichment for the Smart Library seed catalog.

No catalog record is accepted from a search automatically. Every update needs an
explicit `confirm` command referencing a cached candidate index.
"""
import argparse
import csv
import copy
import difflib
import gzip
import hashlib
import json
import webbrowser
import os
import re
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_JSON = ROOT / 'data/seed/initial_catalog.json'
DEFAULT_CSV = ROOT / 'data/seed/initial_catalog.csv'
OUTPUT_JSON = ROOT / 'data/enriched/catalog.json'
OUTPUT_CSV = ROOT / 'data/enriched/catalog.csv'
STATE = ROOT / 'data/enriched/verification_state.json'
REPORT = ROOT / 'data/enriched/verification_report.json'
AUTO_REPORT = ROOT / 'data/enriched/auto_report.json'
_last_request_at = 0.0
HEADERS = ['id','title','author','isbn','category','description','publisher','publicationYear','shelfLocation','totalCopies','availableCopies','isActive','coverUrl','openLibraryWorkId','openLibraryEditionId','metadataSource']
EXPECTED = {'Computer Science':10,'Engineering':15,'Mathematics':10,'Physics':10,'Business and Management':10,'English and Literature':20,'Islamic Studies':5,'Chemistry':5,'Biology':5,'General Knowledge':10}


def valid_isbn(value):
    value = re.sub(r'[\s-]', '', str(value or '')).upper()
    if re.fullmatch(r'\d{9}[\dX]', value):
        return sum((10 if c == 'X' else int(c)) * (10-i) for i,c in enumerate(value)) % 11 == 0
    if re.fullmatch(r'\d{13}', value):
        return sum(int(c) * (1 if i % 2 == 0 else 3) for i,c in enumerate(value)) % 10 == 0
    return False


def read_catalog(path):
    path = Path(path)
    if path.suffix.lower() == '.csv':
        with path.open(newline='', encoding='utf-8-sig') as f:
            rows = list(csv.DictReader(f))
        for row in rows:
            for key in ('publicationYear','totalCopies','availableCopies'):
                row[key] = int(row[key]) if row.get(key) else None
            row['isActive'] = str(row.get('isActive','')).lower() == 'true'
            for key in ('coverUrl','openLibraryWorkId','openLibraryEditionId'):
                row[key] = row.get(key) or None
        return rows
    value = json.loads(path.read_text(encoding='utf-8'))
    return value['books']


def write_outputs(books, out_json=OUTPUT_JSON, out_csv=OUTPUT_CSV):
    Path(out_json).parent.mkdir(parents=True, exist_ok=True)
    payload = {'catalogVersion': 1, 'metadataNote': 'Separately generated catalog; only records explicitly confirmed by a human are verified.', 'books': books}
    Path(out_json).write_text(json.dumps(payload, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    with Path(out_csv).open('w', newline='', encoding='utf-8') as f:
        writer = csv.DictWriter(f, fieldnames=HEADERS, extrasaction='ignore')
        writer.writeheader()
        for book in books:
            writer.writerow({k: ('' if book.get(k) is None else str(book[k]).lower() if isinstance(book.get(k), bool) else book.get(k)) for k in HEADERS})


def state_read(path=STATE):
    try: return json.loads(Path(path).read_text(encoding='utf-8'))
    except FileNotFoundError: return {'cache': {}, 'verified': {}, 'candidates': {}}


def state_write(state, path=STATE):
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(json.dumps(state, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')


def request_json(url, email=None, timeout=15, opener=urllib.request.urlopen, sleep=time.sleep, max_attempts=4):
    global _last_request_at
    agent = 'SmartLibraryCatalogVerifier/1.0' + (f' (mailto:{email})' if email else '')
    if max_attempts < 1 or max_attempts > 4:
        raise ValueError('max_attempts must be between 1 and 4.')
    for attempt in range(max_attempts):
        gap=max(0.0,1.0-(time.monotonic()-_last_request_at))
        if gap: sleep(gap)
        req = urllib.request.Request(url, headers={'User-Agent': agent, 'Accept': 'application/json'})
        try:
            with opener(req, timeout=timeout) as response:
                _last_request_at=time.monotonic()
                return json.loads(response.read().decode('utf-8'))
        except urllib.error.HTTPError as exc:
            if exc.code == 429 or 500 <= exc.code < 600:
                delay = exc.headers.get('Retry-After')
                try: delay = max(1, min(60, int(delay))) if delay else min(2 ** attempt, 30)
                except ValueError: delay = min(2 ** attempt, 30)
                if attempt < max_attempts - 1: sleep(delay); continue
            raise
        except (TimeoutError, urllib.error.URLError):
            if attempt == max_attempts - 1: raise
            sleep(min(2 ** attempt, 30))
    raise RuntimeError('Open Library request failed after retries')


def validate_cover(url, opener=None, timeout=15, email=None):
    """Validate a cover response's status, declared image type and image signature."""
    global _last_request_at
    if not url or not url.startswith('https://covers.openlibrary.org/b/id/'):
        return False
    gap=max(0.0,1.0-(time.monotonic()-_last_request_at))
    if gap: time.sleep(gap)
    agent='SmartLibraryCatalogVerifier/1.0'+(f' (mailto:{email})' if email else '')
    req = urllib.request.Request(url, headers={'User-Agent':agent})
    opener = opener or urllib.request.urlopen
    with opener(req, timeout=timeout) as response:
        _last_request_at=time.monotonic()
        data = response.read(2_000_000)
        content_type = response.headers.get('Content-Type','').split(';')[0].lower()
        if response.status != 200 or len(data) < 128: return False
        if content_type == 'image/jpeg':
            if not (data.startswith(b'\xff\xd8') and data.endswith(b'\xff\xd9')): return False
            pos = 2
            while pos + 4 <= len(data) - 2:
                if data[pos] != 0xff: return False
                marker = data[pos+1]; pos += 2
                if marker in (0xd8,0xd9) or 0xd0 <= marker <= 0xd7: continue
                size = int.from_bytes(data[pos:pos+2], 'big')
                if size < 2 or pos + size > len(data): return False
                if marker in (0xc0,0xc1,0xc2,0xc3,0xc5,0xc6,0xc7,0xc9,0xca,0xcb,0xcd,0xce,0xcf):
                    height = int.from_bytes(data[pos+3:pos+5], 'big'); width = int.from_bytes(data[pos+5:pos+7], 'big')
                    return width >= 50 and height >= 50
                pos += size
            return False
        if content_type == 'image/png':
            if not (data.startswith(b'\x89PNG\r\n\x1a\n') and data[12:16] == b'IHDR'): return False
            return int.from_bytes(data[16:20],'big') >= 50 and int.from_bytes(data[20:24],'big') >= 50
        return False


def lookup(title=None, author=None, isbn=None, cache=None, email=None, fetcher=request_json, pause=time.sleep, refresh=False):
    if isbn and not valid_isbn(isbn): raise ValueError('ISBN checksum is invalid.')
    if not isbn and not (title and author): raise ValueError('Provide ISBN or both title and author.')
    query = {'isbn': re.sub(r'[\s-]', '', isbn)} if isbn else {'title': title, 'author': author}
    key = hashlib.sha256(json.dumps(query, sort_keys=True).encode()).hexdigest()
    if cache is not None and key in cache and not refresh and cache[key].get('status') in ('candidates','incomplete','not_found'): return cache[key]
    if isbn:
        candidate=lookup_isbn(isbn,fetcher)
        output={'query':query,'candidates':[candidate] if candidate else [],'status':'candidates' if candidate else 'not_found'}
        if cache is not None: cache[key]=output
        return output
    url = 'https://openlibrary.org/search.json?' + urllib.parse.urlencode(query)
    result = fetcher(url, email=email)
    candidates = []
    for doc in result.get('docs', []):
        editions = doc.get('edition_key') or []
        candidate = {'title': doc.get('title'), 'author': ', '.join(doc.get('author_name', [])), 'isbn': next((i for i in doc.get('isbn', []) if valid_isbn(i)), None), 'publisher': (doc.get('publisher') or [None])[0], 'publicationYear': (doc.get('first_publish_year')), 'openLibraryWorkId': (doc.get('key','').split('/')[-1] or None), 'openLibraryEditionId': None, 'editionCandidates': editions, 'coverId':doc.get('cover_i'), 'coverUrl': f"https://covers.openlibrary.org/b/id/{doc['cover_i']}-M.jpg?default=false" if doc.get('cover_i') else None, 'verificationLevel':'work', 'metadataSource': 'openlibrary'}
        candidates.append(candidate)
    output = {'query': query, 'candidates': candidates, 'status': 'incomplete' if candidates else 'not_found'}
    if cache is not None: cache[key] = output
    if pause and fetcher is request_json: pause(1)
    return output


def lookup_isbn(isbn, fetcher=request_json):
    """Resolve ISBN directly to its edition and the work explicitly linked to it."""
    if not valid_isbn(isbn): raise ValueError('ISBN checksum is invalid.')
    edition=fetcher('https://openlibrary.org/isbn/'+urllib.parse.quote(re.sub(r'[\s-]','',isbn))+'.json')
    edition_id=(edition.get('key','').split('/')[-1])
    works=edition.get('works',[])
    if not re.fullmatch(r'OL\d+M',edition_id) or not works: return None
    work_id=works[0].get('key','').split('/')[-1]
    if not re.fullmatch(r'OL\d+W',work_id): return None
    work=fetcher('https://openlibrary.org/works/'+work_id+'.json')
    author=resolve_work_author(work,fetcher)
    candidates=resolve_work_editions({'openLibraryWorkId':work_id,'title':work.get('title'),'author':author}, fetcher)
    return next((edition_candidate for edition_candidate in candidates if edition_candidate['openLibraryEditionId']==edition_id),None)


def parse_publication_year(value):
    """Return a year only for recognized, unambiguous Open Library date strings."""
    if not isinstance(value,str): return None
    value=value.strip()
    if re.fullmatch(r'\d{4}',value): return int(value)
    if re.fullmatch(r'\d{4}-\d{2}-\d{2}',value):
        year,month,day=map(int,value.split('-'))
        import datetime
        try: datetime.date(year,month,day)
        except ValueError: return None
        return year
    month=r'(?:January|February|March|April|May|June|July|August|September|October|November|December|Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)'
    if re.fullmatch(month+r'\s+\d{4}',value,re.IGNORECASE): return int(value[-4:])
    match=re.fullmatch(month+r'\s+\d{1,2},?\s+(\d{4})',value,re.IGNORECASE)
    return int(match.group(1)) if match else None


def normalize_match_text(value):
    value=unicodedata.normalize('NFKD',str(value or '')).casefold()
    value=''.join(ch for ch in value if not unicodedata.combining(ch))
    value=value.replace('&',' and ')
    return ' '.join(re.findall(r'[a-z0-9]+',value))


def normalize_author(value):
    tokens=normalize_match_text(value).split()
    return tuple(sorted(token for token in tokens if token!='and'))


def as_list(value):
    if value is None: return []
    return value if isinstance(value,list) else [value]


_EDITION_SUFFIX = re.compile(r'\b(?:\d+(?:st|nd|rd|th)\s+(?:edition|ed)|(?:revised|international|global|student|brief|custom|annotated)\s+edition|edition\s+\d+|volume\s+\d+|vol\s+\d+|unabridged|illustrated|large\s+print)\b.*$',re.I)
_UNSUITABLE_EDITION = re.compile(r'\b(?:solution\s+manual|solutions\s+manual|study\s+guide|access\s+code|access\s+card|test\s+bank|instructor(?:\'s)?\s+manual|workbook)\b',re.I)
_MATERIAL_TITLE_VARIANT = re.compile(r'\b(?:graphic\s+novel|comic|adaptation|retold|abridged|study\s+guide|workbook|for\s+managers)\b',re.I)


def _title_forms(value, author=None):
    raw=unicodedata.normalize('NFKC',str(value or '')).casefold().replace('’',"'").replace('‘',"'")
    variants={normalize_match_text(raw)}
    versionless=_EDITION_SUFFIX.sub('',raw).strip()
    variants.add(normalize_match_text(versionless))
    for part in re.split(r'\s*:\s*|\s+[—–]\s+',versionless):
        normalized=normalize_match_text(part)
        if normalized: variants.add(normalized)
    for variant in list(variants):
        if variant.startswith('the '): variants.add(variant[4:])
        elif variant.startswith('a '): variants.add(variant[2:])
        elif variant.startswith('an '): variants.add(variant[3:])
    # Some records prepend an author possessive to the title (e.g. "Atkins' Physical Chemistry").
    if author:
        author_tokens=[]
        for name in _split_contributors(author):
            tokens=normalize_match_text(name).split()
            if tokens:
                author_tokens.extend(tokens)
                prefix=tokens[-1]
                for variant in list(variants):
                    for lead in (prefix, prefix+'s'):
                        if variant.startswith(lead+' '): variants.add(variant[len(lead):].strip())
        author_phrase=' '.join(author_tokens)
        if author_phrase:
            for variant in list(variants):
                suffix=' by '+author_phrase
                if variant.endswith(suffix): variants.add(variant[:-len(suffix)].strip())
    return {x for x in variants if x}


def title_relevance(expected, found, author=None):
    expected_forms=_title_forms(expected,author); found_forms=_title_forms(found,author)
    if expected_forms & found_forms:
        # Keep a distinct label for punctuation/case-insensitive full-title matches.
        if normalize_match_text(expected)==normalize_match_text(found): return 4,'exact'
        if _MATERIAL_TITLE_VARIANT.search(str(found or '')) and not _MATERIAL_TITLE_VARIANT.search(str(expected or '')): return 1,'material title variation'
        return 3,'normalized'
    a=normalize_match_text(expected); b=normalize_match_text(found)
    ratio=difflib.SequenceMatcher(None,a,b).ratio() if a and b else 0
    return (1 if ratio>=0.62 else 0),('similar title; review required' if ratio>=0.62 else '')


def _split_contributors(value):
    pieces=re.split(r'\s+and\s+|\s*&\s*|\s*;\s*|\s*,\s*',str(value or ''),flags=re.I)
    return [re.sub(r'\b(?:editor|editors|translator|translators|ed\.?|eds\.?)\b','',p,flags=re.I).strip() for p in pieces if p.strip()]


def _author_tokens(value):
    words=normalize_match_text(value).split()
    return [w for w in words if w not in {'and','editor','editors','translator','translators','ed','eds'}]


def _token_equivalent(a,b):
    return a==b or (len(a)==1 and b.startswith(a)) or (len(b)==1 and a.startswith(b))


def _person_match(expected,candidate):
    exp=_author_tokens(expected); cand=_author_tokens(candidate)
    suffixes={'jr','sr','ii','iii','iv'}
    exp=[t for t in exp if t not in suffixes]; cand=[t for t in cand if t not in suffixes]
    if not exp or not cand: return 0
    # Surname agreement is required; then match given and middle initials without requiring their order.
    surname=exp[-1]
    if not any(c==surname for c in cand): return 0
    given=exp[:-1]
    if not given: return 1
    available=list(cand)
    available.remove(surname)
    matched=0
    for token in given:
        found=next((i for i,other in enumerate(available) if _token_equivalent(token,other)),None)
        if found is not None:
            matched+=1; available.pop(found)
    coverage=(matched+1)/max(len(exp),min(len(cand),len(exp)))
    if matched==0: return 0
    return 3 if coverage>=0.9 else 2 if coverage>=0.65 else 0


def author_relevance(expected,found):
    expected_people=_split_contributors(expected)
    names=as_list(found)
    names=[n for n in names if isinstance(n,str) and n.strip()]
    if not expected_people or not names: return 0,0
    matched=[]
    for person in expected_people:
        score=max((_person_match(person,name) for name in names),default=0)
        matched.append(score)
    if not matched[0]: return 0,0
    count=sum(1 for score in matched if score)
    if len(expected_people)==1 and len(names)>1:
        leading_score=_person_match(expected_people[0],names[0])
        if not leading_score: return 1,count
        return (3 if leading_score==3 else 2),count
    return (3 if count==len(matched) and all(s==3 for s in matched) else 2),count


def exact_work_matches(book, docs):
    compatible=[]; conflicts=[]
    for doc in docs:
        level,_=title_relevance(book.get('title'),doc.get('title'),book.get('author'))
        if level<2: continue
        names=doc.get('author_name') or doc.get('author_names') or []
        relevance,_=author_relevance(book.get('author'),names)
        (compatible if relevance else conflicts).append(doc)
    return compatible,bool(conflicts and not compatible)


def candidate_from_search_work(doc, book):
    editions=doc.get('editions',{})
    edition_docs=editions.get('docs',[]) if isinstance(editions,dict) else []
    if not edition_docs and isinstance(doc.get('edition_candidates'),list): edition_docs=doc['edition_candidates']
    valid_editions=[]
    for entry in edition_docs:
        edition_id=(entry.get('key') or '').split('/')[-1]
        if not re.fullmatch(r'OL\d+M',edition_id): continue
        title=entry.get('title') or doc.get('title')
        title_score,_=title_relevance(book.get('title'),title,book.get('author'))
        if title_score<2 or _UNSUITABLE_EDITION.search(title): continue
        langs=as_list(entry.get('language') or entry.get('languages'))
        langs=[x.split('/')[-1] if isinstance(x,str) else x.get('key','').split('/')[-1] for x in langs]
        has_isbn=any(valid_isbn(isbn) for field in ('isbn','isbn_10','isbn_13') for isbn in as_list(entry.get(field)))
        cover=entry.get('cover_i') or next((c for c in entry.get('covers',[]) if isinstance(c,int) and c>0),None)
        publishers=as_list(entry.get('publisher') or entry.get('publishers'))
        isbn_values=[isbn for field in ('isbn_13','isbn_10','isbn') for isbn in as_list(entry.get(field))]
        year=parse_publication_year((entry.get('publish_date') or [None])[0] if isinstance(entry.get('publish_date'),list) else entry.get('publish_date'))
        metadata=sum(bool(x) for x in (next((i for i in isbn_values if valid_isbn(i)),None),next((p for p in publishers if p),None),year,cover))
        lang_score=2 if 'eng' in langs else 1 if not langs else 0
        valid_editions.append(((title_score,lang_score,bool(has_isbn),bool(cover),metadata),entry,langs,cover,isbn_values,publishers,year))
    edition_info=sorted(valid_editions,key=lambda value:(value[0],value[1].get('key','')),reverse=True)[0] if valid_editions else None
    edition=edition_info[1] if edition_info else None
    author_names=doc.get('author_name') or []
    author=', '.join(author_names) if isinstance(author_names,list) else str(author_names)
    work_id=(doc.get('key') or '').split('/')[-1]
    candidate={'title':doc.get('title'),'author':author or None,'openLibraryWorkId':work_id or None,
      'verificationLevel':'work','metadataSource':'openlibrary','coverReferenceLevel':None,
      'editionCount':doc.get('edition_count') or (editions.get('numFound') if isinstance(editions,dict) else None)}
    if doc.get('first_publish_year'): candidate['publicationYear']=parse_publication_year(str(doc['first_publish_year']))
    if edition:
        _,_,languages,edition_cover,isbn_values,publishers,edition_year=edition_info
        candidate.update({'verificationLevel':'edition','openLibraryEditionId':(edition.get('key') or '').split('/')[-1] or None,
          'isbn':next((x for x in isbn_values if valid_isbn(x)),None),
          'publisher':next((x for x in publishers if x),None),
          'publicationYear':edition_year,'languages':languages,'languagePreference':'English' if 'eng' in languages else 'Other/unspecified'})
        if edition_cover: candidate.update({'coverId':edition_cover,'coverReferenceLevel':'edition'})
    if not candidate.get('coverId') and doc.get('cover_i'):
        candidate.update({'coverId':doc['cover_i'],'coverReferenceLevel':'work'})
    if candidate.get('coverId'):
        candidate['coverUrl']=f"https://covers.openlibrary.org/b/id/{candidate['coverId']}-M.jpg?default=false"
        candidate['coverValidated']=False
        candidate['coverValidationStatus']='reference only; image not validated'
    if candidate.get('coverId'):
        candidate['coverUrl']=f"https://covers.openlibrary.org/b/id/{candidate['coverId']}-M.jpg?default=false"
        candidate['coverValidated']=False
        candidate['coverValidationStatus']='reference only; image not validated'
    return candidate


def legacy_batch_search_url(books):
    def quote(value): return str(value).replace('\\','\\\\').replace('"','\\"')
    clauses=[f'(title_suggest:"{quote(b["title"])}" AND author:"{quote(b["author"])}")' for b in books]
    query=' OR '.join(clauses)
    fields='key,title,author_name,first_publish_year,cover_i,editions,editions.key,editions.title,editions.language,editions.isbn,editions.isbn_10,editions.isbn_13,editions.publisher,editions.publish_date,editions.cover_i,editions.covers'
    return 'https://openlibrary.org/search.json?'+urllib.parse.urlencode({'q':query,'fields':fields,'limit':1000,'lang':'en'})


def batch_search_url(books):
    def quote(value): return str(value).replace('\\','\\\\').replace('"','\\"')
    clauses=[f'title_suggest:"{quote(b["title"])}"' for b in books]
    query=' OR '.join(clauses)
    fields='key,title,author_name,first_publish_year,edition_count,cover_i,editions,editions.key,editions.title,editions.language,editions.isbn,editions.isbn_10,editions.isbn_13,editions.publisher,editions.publish_date,editions.cover_i,editions.covers'
    return 'https://openlibrary.org/search.json?'+urllib.parse.urlencode({'q':query,'fields':fields,'limit':1000,'lang':'en'})


def iter_dump_records(path):
    opener=gzip.open if str(path).endswith('.gz') else open
    with opener(path,'rt',encoding='utf-8') as stream:
        for line in stream:
            line=line.strip()
            if not line: continue
            try: yield json.loads(line); continue
            except json.JSONDecodeError: pass
            parts=line.split('\t')
            if len(parts)>=5:
                try: yield json.loads(parts[-1])
                except json.JSONDecodeError: continue


def local_dump_search(books,works_path,editions_path=None,authors_path=None):
    """Create search-shaped rows by scanning official JSON/JSONL Open Library dumps."""
    wanted={normalize_match_text(b['title']) for b in books}
    works=[]
    for record in iter_dump_records(works_path):
        if normalize_match_text(record.get('title')) not in wanted: continue
        key=(record.get('key') or '').split('/')[-1]
        if re.fullmatch(r'OL\d+W',key): works.append(record)
    wanted_author_ids=set()
    for work in works:
        for ref in work.get('authors',[]):
            aid=(ref.get('author',{}).get('key') or '').split('/')[-1]
            if aid: wanted_author_ids.add(aid)
    author_names={}
    if authors_path:
        for author in iter_dump_records(authors_path):
            aid=(author.get('key') or '').split('/')[-1]
            if aid in wanted_author_ids and author.get('name'): author_names[aid]=author['name']
    by_id={}
    for work in works:
        wid=(work.get('key') or '').split('/')[-1]
        names=[]
        for ref in work.get('authors',[]):
            a=ref.get('author',{}); aid=(a.get('key') or '').split('/')[-1]
            name=a.get('name') or author_names.get(aid)
            if name: names.append(name)
        by_id[wid]={'key':f'/works/{wid}','title':work.get('title'),'author_name':names,'cover_i':next((c for c in work.get('covers',[]) if isinstance(c,int) and c>0),None),'editions':{'docs':[]}}
    if editions_path and by_id:
        for edition in iter_dump_records(editions_path):
            for rel in edition.get('works',[]):
                wid=(rel.get('key') or '').split('/')[-1]
                if wid in by_id: by_id[wid]['editions']['docs'].append(edition)
    return list(by_id.values())


def apply_auto_candidate(book,candidate):
    """Return an enriched copy without replacing any existing nonempty metadata."""
    updated=copy.deepcopy(book)
    keys=('isbn','publisher','publicationYear','openLibraryWorkId','openLibraryEditionId','coverUrl')
    added=False
    for key in keys:
        if updated.get(key) in (None,'') and candidate.get(key) not in (None,''):
            updated[key]=candidate[key]; added=True
    if added: updated['metadataSource']='openlibrary'
    return updated


def auto_match_books(books,docs):
    results={}
    for book in books:
        plausible=[]; title_candidates=[]; similar=[]
        seen={}
        for doc in docs:
            title_score,title_kind=title_relevance(book.get('title'),doc.get('title'),book.get('author'))
            if title_score<=0: continue
            author_score,matched_people=author_relevance(book.get('author'),doc.get('author_name') or doc.get('author_names') or [])
            candidate=candidate_from_search_work(doc,book)
            work_id=candidate.get('openLibraryWorkId')
            identity=work_id or hashlib.sha1((str(doc.get('title'))+'|'+json.dumps(doc.get('author_name'),ensure_ascii=False)).encode()).hexdigest()
            entry={'doc':doc,'candidate':candidate,'titleScore':title_score,'titleKind':title_kind,'authorScore':author_score,'matchedPeople':matched_people}
            previous=seen.get(identity)
            if previous:
                old_rank=(previous['titleScore'],previous['authorScore'],bool(previous['candidate'].get('openLibraryEditionId')),bool(previous['candidate'].get('isbn')),bool(previous['candidate'].get('coverUrl')))
                new_rank=(title_score,author_score,bool(candidate.get('openLibraryEditionId')),bool(candidate.get('isbn')),bool(candidate.get('coverUrl')))
                if new_rank>old_rank: seen[identity]=entry
            else: seen[identity]=entry
        for entry in seen.values():
            if entry['titleScore']>=2:
                title_candidates.append(entry)
                if entry['authorScore']: plausible.append(entry)
            elif entry['authorScore']:
                similar.append(entry)
        def ranking(entry):
            c=entry['candidate']; docs_ed=c.get('editionCount') or 0
            langs=c.get('languages') or []
            english=2 if 'eng' in langs else 1 if not c.get('openLibraryEditionId') else 0
            completeness=sum(bool(c.get(k)) for k in ('isbn','publisher','publicationYear','openLibraryEditionId','coverUrl'))
            return (entry['titleScore'],entry['authorScore'],english,bool(c.get('openLibraryEditionId')),bool(c.get('isbn')),bool(c.get('coverUrl')),completeness,docs_ed)
        plausible.sort(key=lambda e:(ranking(e),e['candidate'].get('openLibraryWorkId') or ''),reverse=True)
        if plausible:
            selected=plausible[0]; candidate=selected['candidate']
            if not candidate.get('openLibraryWorkId') or not candidate.get('author'):
                results[book['id']]={'status':'uncertain','reason':'selected work identity or author is incomplete','candidates':[x['candidate'] for x in plausible[:10]],'needsSearch':True}
                continue
            duplicate=len(plausible)>1
            match_type='duplicate-work-resolution' if duplicate else ('exact' if selected['titleKind']=='exact' else 'normalized')
            rationale=('Resolved duplicate Open Library work records by matching the catalog title and author, then preferring English-language editions, edition availability, ISBN, cover reference, metadata completeness, and edition count.' if duplicate else
                ('Exact normalized title and reliable author match.' if match_type=='exact' else f"Normalized title match ({selected['titleKind']}) and reliable author match."))
            if len(title_candidates)>len(plausible): rationale+=' Other same-title works had incompatible authors and were not selected.'
            candidate['matchRationale']=rationale
            results[book['id']]={'status':'matched','candidate':candidate,'matchType':match_type,'rationale':rationale,'needsSearch':False,'alternativesConsidered':len(plausible),'updated':apply_auto_candidate(book,candidate)}
        elif title_candidates:
            candidates=sorted(title_candidates,key=lambda e:(e['titleScore'],e['candidate'].get('editionCount') or 0),reverse=True)
            results[book['id']]={'status':'uncertain','reason':'matching title candidate(s) lack a reliable author match','rationale':'Title evidence exists, but the cached author metadata does not support a safe automatic match.','candidates':[e['candidate'] for e in candidates[:10]],'needsSearch':True}
        elif similar:
            similar.sort(key=lambda e:(e['titleScore'],e['authorScore']),reverse=True)
            results[book['id']]={'status':'uncertain','reason':'author matches but title is only partially similar','rationale':'A similar title was found, but the title difference is too large for automatic acceptance.','candidates':[e['candidate'] for e in similar[:5]],'needsSearch':True}
        else:
            results[book['id']]={'status':'unmatched','reason':'no sufficiently similar title and reliable author match in cached search results','rationale':'No suitable candidate was found in this batch; broader title-only batch search may help.','candidates':[],'needsSearch':True}
    return results


def merge_existing_enriched(seed_books,path=OUTPUT_JSON):
    if not Path(path).exists(): return seed_books
    try: existing=read_catalog(path)
    except (OSError,ValueError,KeyError,json.JSONDecodeError): return seed_books
    by_id={b['id']:b for b in existing}
    metadata=('isbn','publisher','publicationYear','openLibraryWorkId','openLibraryEditionId','coverUrl','metadataSource')
    for book in seed_books:
        old=by_id.get(book['id'])
        if not old: continue
        for key in metadata:
            if book.get(key) in (None,'') and old.get(key) not in (None,''): book[key]=old[key]
        if old.get('metadataSource') and any(old.get(k) not in (None,'') for k in metadata[:-1]): book['metadataSource']=old['metadataSource']
    return seed_books


def merge_confirmed_state(books,state):
    """Restore already human-confirmed metadata cached in progress state."""
    by_id={b['id']:b for b in books}
    for book_id,verification in state.get('verified',{}).items():
        book=by_id.get(book_id)
        if not book: continue
        slot=state.get('candidates',{}).get(book_id,{})
        candidate=slot.get('selectedEdition') or slot.get('selectedWork')
        if not candidate and state.get('autoProgress',{}).get(book_id,{}).get('status')=='approved':
            candidate=state['autoProgress'][book_id].get('candidate')
        if not candidate: continue
        for key in ('author','isbn','publisher','publicationYear','openLibraryWorkId','openLibraryEditionId','coverUrl'):
            if candidate.get(key) not in (None,'') and (key!='coverUrl' or verification.get('coverVerified') or book.get(key) in (None,'')):
                book[key]=candidate[key]
        if candidate.get('metadataSource'): book['metadataSource']=candidate['metadataSource']
    return books


def auto_summary(books,state):
    progress=state.get('autoProgress',{}); verified=state.get('verified',{})
    processed=sum(1 for b in books if b['id'] in verified or progress.get(b['id'],{}).get('status') in ('matched','uncertain','unmatched','approved'))
    matched=sum(1 for b in books if progress.get(b['id'],{}).get('status') in ('matched','approved') or b['id'] in verified and verified[b['id']].get('autoAccepted'))
    editions=sum(1 for b in books if progress.get(b['id'],{}).get('candidate',{}).get('verificationLevel')=='edition' and progress.get(b['id'],{}).get('status') in ('matched','approved'))
    cover_refs=sum(1 for b in books if (progress.get(b['id'],{}).get('candidate',{}).get('coverUrl') or any(c.get('coverUrl') for c in progress.get(b['id'],{}).get('candidates',[])) or b.get('coverUrl')))
    validated=sum(1 for b in books if verified.get(b['id'],{}).get('coverVerified'))
    uncertain=sum(1 for b in books if progress.get(b['id'],{}).get('status')=='uncertain')
    unmatched=sum(1 for b in books if progress.get(b['id'],{}).get('status')=='unmatched')
    pending=len(books)-processed
    exact=sum(1 for b in books if progress.get(b['id'],{}).get('matchType')=='exact')
    normalized=sum(1 for b in books if progress.get(b['id'],{}).get('matchType')=='normalized')
    duplicate=sum(1 for b in books if progress.get(b['id'],{}).get('matchType')=='duplicate-work-resolution')
    return {'totalRecords':len(books),'processed':processed,'automaticallyMatched':matched,'exactMatches':exact,'normalizedMatches':normalized,'duplicateWorkResolutions':duplicate,'editionLevelMatches':editions,'availableCoverReferences':cover_refs,'validatedCovers':validated,'manualReview':uncertain,'unmatched':unmatched,'pending':pending}


def auto_report(books,state,path=AUTO_REPORT):
    report=auto_summary(books,state)
    progress=state.get('autoProgress',{})
    report['networkError']=state.get('autoError')
    report['manualReviewRecords']=[{'id':b['id'],'title':b['title'],'reason':progress[b['id']].get('reason')} for b in books if progress.get(b['id'],{}).get('status')=='uncertain']
    report['unmatchedRecords']=[{'id':b['id'],'title':b['title'],'reason':progress[b['id']].get('reason')} for b in books if progress.get(b['id'],{}).get('status')=='unmatched']
    report['pendingRecords']=[{'id':b['id'],'title':b['title'],'reason':progress.get(b['id'],{}).get('reason')} for b in books if b['id'] not in state.get('verified',{}) and progress.get(b['id'],{}).get('status')=='pending']
    details=[]
    for book in books:
        result=progress.get(book['id'],{}); verification=state.get('verified',{}).get(book['id'],{})
        slot=state.get('candidates',{}).get(book['id'],{})
        candidate=result.get('candidate')
        if verification and not candidate:
            candidate=slot.get('selectedEdition') or slot.get('selectedWork')
            if not candidate and result.get('status')=='approved': candidate=result.get('candidate')
        selected=bool(verification or result.get('status') in ('matched','approved'))
        alternatives=result.get('candidates',[])
        available_candidate=candidate or next((c for c in alternatives if c.get('coverUrl')),None)
        details.append({'id':book['id'],'matchingOutcome':'previously-confirmed' if verification and result.get('status') not in ('approved',) else result.get('status','pending'),
            'matchingType':result.get('matchType') or ('previously-confirmed' if verification else None),
            'selectedTitle':(candidate or {}).get('title') if selected else None,
            'selectedAuthor':(candidate or {}).get('author') if selected else None,
            'matchingRationale':result.get('rationale') or ('Previously confirmed metadata was preserved.' if verification else result.get('reason')),
            'selectedWorkId':(candidate or {}).get('openLibraryWorkId') or book.get('openLibraryWorkId') if selected else None,
            'selectedEditionId':(candidate or {}).get('openLibraryEditionId') or book.get('openLibraryEditionId') if selected else None,
            'availableCoverReference':(available_candidate or {}).get('coverUrl') or book.get('coverUrl'),
            'coverReferenceLevel':(available_candidate or {}).get('coverReferenceLevel'),
            'coverValidated':bool(verification.get('coverVerified')),
            'unresolvedAmbiguity':result.get('reason') if result.get('status') in ('uncertain','unmatched','pending') else None,
            'alternativeCandidates':[{'title':c.get('title'),'author':c.get('author'),'workId':c.get('openLibraryWorkId'),'editionId':c.get('openLibraryEditionId')} for c in alternatives[:10]]})
    report['records']=details
    Path(path).parent.mkdir(parents=True,exist_ok=True)
    Path(path).write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    return report


def _legacy_cached_docs_by_book(books,state,confirmed):
    unresolved=[b for b in books if b['id'] not in confirmed]
    mapping={}; cache=state.get('autoCache',{})
    for offset in range(0,len(unresolved),10):
        group=unresolved[offset:offset+10]
        key=hashlib.sha256(legacy_batch_search_url(group).encode()).hexdigest()
        docs=cache.get(key,{}).get('docs',[])
        for book in group: mapping[book['id']]=docs
    return mapping


def _unique_search_docs(*groups):
    unique={}
    for docs in groups:
        for doc in docs or []:
            key=doc.get('key') or hashlib.sha1(json.dumps(doc,sort_keys=True,ensure_ascii=False).encode()).hexdigest()
            previous=unique.get(key)
            if not previous or len(json.dumps(doc))>len(json.dumps(previous)): unique[key]=doc
    return list(unique.values())


def _print_auto_progress(books,state):
    summary=auto_summary(books,state)
    print(f"Auto progress: {summary['processed']}/{summary['totalRecords']} processed; {summary['automaticallyMatched']} matched; {summary['editionLevelMatches']} edition-level; {summary['availableCoverReferences']} cover references; {summary['validatedCovers']} validated covers; {summary['manualReview']} manual review; {summary['unmatched']} unmatched; {summary['pending']} pending.")


def run_auto(books,state,*,fetcher=request_json,email=None,local_docs=None,refresh=False,report_path=AUTO_REPORT,batch_size=4,state_path=STATE):
    progress=state.setdefault('autoProgress',{})
    state.pop('autoError',None)
    confirmed=state.get('verified',{})
    pending=[b for b in books if b['id'] not in confirmed]
    if local_docs is not None:
        matches=auto_match_books(pending,local_docs)
        for book in pending:
            result=auto_check_conflicts(book,matches[book['id']])
            progress[book['id']]=result
            stage_auto_review_candidate(state,book['id'],result)
        state_write(state,state_path)
    else:
        legacy_docs={} if refresh else _legacy_cached_docs_by_book(books,state,confirmed)
        auto_cache=state.setdefault('autoCache',{})
        query_by_book=state.setdefault('autoQueryByBook',{})
        fresh=[]
        for book in pending:
            book_id=book['id']; cached_new=[]; has_new_cache=False
            if not refresh and query_by_book.get(book_id) in auto_cache:
                cached_new=auto_cache[query_by_book[book_id]].get('docs',[]); has_new_cache=True
            old=legacy_docs.get(book_id,[]) if not refresh else []
            if old or cached_new:
                result=auto_match_books([book],_unique_search_docs(old,cached_new))[book_id]
                result=auto_check_conflicts(book,result)
                if refresh or (result.get('needsSearch') and not has_new_cache):
                    result={'status':'pending','reason':result.get('reason') or 'awaiting broader grouped title search','rationale':result.get('rationale'),'candidates':result.get('candidates',[]),'needsSearch':True}
                    fresh.append(book)
                progress[book_id]=result
                stage_auto_review_candidate(state,book_id,result)
            else:
                progress[book_id]={'status':'pending','reason':'awaiting grouped title search','rationale':'No prior batch response was cached for this record.','candidates':[],'needsSearch':True}
                fresh.append(book)
        state_write(state,state_path)
        for offset in range(0,len(fresh),batch_size):
            batch=fresh[offset:offset+batch_size]
            url=batch_search_url(batch); cache_key=hashlib.sha256(url.encode()).hexdigest()
            batch_result=None if refresh else auto_cache.get(cache_key)
            try:
                if batch_result is None:
                    batch_result=fetcher(url,email=email)
                    auto_cache[cache_key]=batch_result
                for book in batch: query_by_book[book['id']]=cache_key
                docs=batch_result.get('docs',[])
                for book in batch:
                    combined=_unique_search_docs(legacy_docs.get(book['id'],[]) if not refresh else [],docs)
                    result=auto_match_books([book],combined)[book['id']]
                    progress[book['id']]=auto_check_conflicts(book,result)
                    stage_auto_review_candidate(state,book['id'],progress[book['id']])
            except (OSError,TimeoutError,urllib.error.URLError) as exc:
                state['autoError']=str(exc)
                state_write(state,state_path); auto_report(books,state,report_path)
                print(f'Batch stopped after a recoverable network error: {exc}. Rerun auto to resume using saved batch responses.')
                break
            state_write(state,state_path)
            _print_auto_progress(books,state)
    state_write(state,state_path)
    return auto_report(books,state,report_path)


def auto_check_conflicts(book,result):
    if result.get('status')!='matched': return result
    candidate=result['candidate']
    conflicts=[]
    for key in ('isbn','publisher','publicationYear','openLibraryWorkId','openLibraryEditionId'):
        old,new=book.get(key),candidate.get(key)
        if old not in (None,'') and new not in (None,'') and str(old).casefold()!=str(new).casefold(): conflicts.append(key)
    if conflicts: return {'status':'uncertain','reason':'existing catalog metadata conflicts: '+', '.join(conflicts),'rationale':'A reliable title and author match conflicts with existing populated metadata; values were preserved for manual review.','candidates':[candidate],'needsSearch':False}
    return result


def stage_auto_review_candidate(state,book_id,result):
    if result.get('status') in ('uncertain','unmatched'):
        candidates=result.get('candidates',[])
        state.setdefault('candidates',{})[book_id]={'status':result['status'],'candidates':candidates}


def read_local_dumps(books,works_path,editions_path=None,authors_path=None):
    return local_dump_search(books,works_path,editions_path,authors_path)


def approve_auto_matches(books,state,*,input_fn=input,output_json=OUTPUT_JSON,output_csv=OUTPUT_CSV,report_path=REPORT,state_path=STATE,auto_report_path=AUTO_REPORT):
    matched=[]
    by_id={b['id']:b for b in books}
    for book_id,result in state.get('autoProgress',{}).items():
        if result.get('status')=='matched' and book_id in by_id: matched.append((by_id[book_id],result['candidate']))
    if not matched:
        print('No automatically matched records are waiting to be saved.'); return 0
    if input_fn(f'Approve and save {len(matched)} automatically matched records? [y/N] ').strip().lower()!='y':
        print('No catalog changes saved.'); return 0
    for book,candidate in matched:
        updated=apply_auto_candidate(book,candidate)
        book.clear(); book.update(updated)
        state.setdefault('verified',{})[book['id']]={'source':'openlibrary','autoAccepted':True,'workVerified':True,'editionVerified':candidate.get('verificationLevel')=='edition','authorVerified':True,'coverVerified':False,'confirmedAt':time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime())}
        state['autoProgress'][book['id']]['status']='approved'
    validate_distribution(books)
    write_outputs(books,output_json,output_csv); state_write(state,state_path); export_report(books,state,report_path); auto_report(books,state,auto_report_path)
    return len(matched)


def resolve_work_author(work, fetcher=request_json):
    """Resolve linked author records for a work without substituting unrelated names."""
    names=[]
    for link in work.get('authors',[]):
        ref=link.get('author',{})
        author_id=(ref.get('key') or '').split('/')[-1]
        if ref.get('name'):
            names.append(ref['name']); continue
        if not re.fullmatch(r'OL\d+A',author_id): continue
        author=fetcher(f'https://openlibrary.org/authors/{author_id}.json')
        if author.get('name'): names.append(author['name'])
    return ', '.join(names) or None


def resolve_work_editions(work, fetcher=request_json):
    """Fetch only editions listed by the selected work, then retain matching editions."""
    work_id = work.get('openLibraryWorkId')
    if not work_id or not re.fullmatch(r'OL\d+W', work_id): return []
    author=work.get('author')
    if not author:
        work_record=fetcher(f'https://openlibrary.org/works/{work_id}.json')
        author=resolve_work_author(work_record,fetcher)
    listing = fetcher(f'https://openlibrary.org/works/{work_id}/editions.json?limit=100')
    editions=[]
    for entry in listing.get('entries',[]):
        edition_id=(entry.get('key') or '').split('/')[-1]
        if not re.fullmatch(r'OL\d+M',edition_id): continue
        # The endpoint is derived from this work's edition list; verify the edition's
        # explicit works relation before using any of its metadata.
        detail=fetcher(f'https://openlibrary.org/books/{edition_id}.json')
        works=detail.get('works',[])
        if work_id not in [w.get('key','').split('/')[-1] for w in works]: continue
        isbns=[x for x in (detail.get('isbn_13',[])+detail.get('isbn_10',[])) if valid_isbn(x)]
        languages=[x.get('key','').split('/')[-1] for x in detail.get('languages',[])]
        cover_ids=detail.get('covers',[])
        cover_id=next((c for c in cover_ids if isinstance(c,int) and c>0),None)
        editions.append({'title':detail.get('title') or work.get('title'), 'author':author,
            'isbn':next((x for x in isbns if x.startswith('978')), isbns[0] if isbns else None),
            'publisher':(detail.get('publishers') or [None])[0], 'publicationYear':parse_publication_year(detail.get('publish_date')),
            'openLibraryWorkId':work_id,'openLibraryEditionId':edition_id,'coverId':cover_id,
            'coverUrl':f'https://covers.openlibrary.org/b/id/{cover_id}-M.jpg?default=false' if cover_id else None,
            'languages':languages,'languagePreference':'English' if 'eng' in languages else 'Other/unspecified',
            'verificationLevel':'edition','metadataSource':'openlibrary'})
    editions.sort(key=lambda e: ('eng' not in e['languages'], not bool(e['isbn']), not bool(e['coverId'])))
    return editions


def validate_distribution(books):
    if len(books) != 100: raise ValueError(f'Expected 100 books, found {len(books)}')
    counts = {category: sum(b.get('category') == category for b in books) for category in EXPECTED}
    if counts != EXPECTED: raise ValueError(f'Category distribution mismatch: {counts}')


def stage_local_metadata(path, books, state):
    """Stage an obtained JSON export keyed by catalog id; confirmation remains per record."""
    records = json.loads(Path(path).read_text(encoding='utf-8'))
    if isinstance(records, dict): records = records.get('books', records)
    by_id = {b['id']: b for b in books}
    for entry in records:
        book_id = entry.get('id')
        if book_id not in by_id: continue
        candidate = {k: entry.get(k) for k in ('title','author','isbn','publisher','publicationYear','openLibraryWorkId','openLibraryEditionId','coverUrl','metadataSource')}
        candidate['metadataSource'] = candidate.get('metadataSource') or 'openlibrary'
        state.setdefault('candidates', {})[book_id] = {'status':'local_candidate','query':{'id':book_id},'candidates':[candidate]}
    return state


def export_report(books, state, report_path=REPORT):
    verified = state.get('verified', {})
    work_count=sum(1 for v in verified.values() if v.get('workVerified'))
    metadata_count=sum(1 for v in verified.values() if v.get('editionVerified'))
    cover_count=sum(1 for v in verified.values() if v.get('coverVerified'))
    author_count=sum(1 for v in verified.values() if v.get('authorVerified'))
    report = {'total':len(books), 'verifiedWorks':work_count,'verifiedEditions':metadata_count,'verifiedMetadata':metadata_count,'verifiedAuthors':author_count,'verifiedCovers':cover_count,
      'unresolved':[{'id':b['id'],'title':b['title'],'missing':[k for k in ('isbn','publisher','publicationYear','openLibraryWorkId','openLibraryEditionId') if not b.get(k)],'workVerified':bool(verified.get(b['id'],{}).get('workVerified')),'editionVerified':bool(verified.get(b['id'],{}).get('editionVerified')),'coverUnavailable':not bool(verified.get(b['id'],{}).get('coverVerified')),'coverUrlPresent':bool(b.get('coverUrl'))} for b in books if not verified.get(b['id'],{}).get('editionVerified')],
      'verifiedIds':sorted(verified)}
    Path(report_path).parent.mkdir(parents=True, exist_ok=True)
    Path(report_path).write_text(json.dumps(report, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    return report


def selected_record_text(candidate, level, verification=None):
    verification=verification or {}
    fields=(('Title','title'),('Author','author'),('ISBN','isbn'),('Publisher','publisher'),('Publication year','publicationYear'),('Work ID','openLibraryWorkId'),('Edition ID','openLibraryEditionId'),('Cover URL','coverUrl'))
    lines=[f'Selected {level}:']
    lines.extend(f'  {label}: {candidate.get(key) or "Missing"}' for label,key in fields)
    lines.append(f'  Cover validation: {candidate.get("coverValidationStatus", "not checked")}')
    missing=[label for label,key in fields[:7] if not candidate.get(key)]
    lines.append('  Missing fields: '+(', '.join(missing) if missing else 'none'))
    if verification:
        lines.append('  Metadata verification: work='+('confirmed' if verification.get('workVerified') else 'pending')+
            ', edition='+('confirmed' if verification.get('editionVerified') else 'pending')+
            ', author='+('confirmed' if verification.get('authorVerified') else 'unverified')+
            ', cover='+('verified' if verification.get('coverVerified') else 'unverified'))
    else:
        lines.append('  Metadata verification: pending human confirmation')
    return '\n'.join(lines)


def preview_record(book, work, edition):
    proposed=dict(book); selected=edition or work
    for key,source in (('openLibraryWorkId',work),('openLibraryEditionId',selected),('isbn',selected),('publisher',selected),('publicationYear',selected)):
        if source.get(key) not in (None,''): proposed[key]=source[key]
    author=next((s.get('author') for s in (edition,work) if s and isinstance(s.get('author'),str) and s['author'].strip()),None)
    if author: proposed['author']=author
    if selected.get('coverValidated') and selected.get('coverUrl'): proposed['coverUrl']=selected['coverUrl']
    proposed['metadataSource']='openlibrary'
    return proposed


def accept_record(book, work, edition, state, book_id):
    """Merge nonempty provider values and enforce stable catalog/inventory fields."""
    proposed=dict(book)
    protected={k:book.get(k) for k in ('id','category','shelfLocation','totalCopies','availableCopies','isActive','description')}
    selected=edition or work
    for key,source in (('openLibraryWorkId',work),('openLibraryEditionId',selected),('isbn',selected),('publisher',selected),('publicationYear',selected)):
        value=source.get(key)
        if value not in (None,''): proposed[key]=value
    resolved_author=next((source.get('author') for source in (edition,work) if source and isinstance(source.get('author'),str) and source['author'].strip()),None)
    author_verified=bool(resolved_author)
    if resolved_author: proposed['author']=resolved_author
    cover_verified=bool(selected.get('coverValidated') and selected.get('coverUrl'))
    if cover_verified: proposed['coverUrl']=selected['coverUrl']
    proposed['metadataSource']='openlibrary'
    errors=[]
    for key in ('id','title','author','category','shelfLocation'):
        if not isinstance(proposed.get(key),str) or not proposed[key].strip(): errors.append(key)
    if not isinstance(proposed.get('totalCopies'),int) or not isinstance(proposed.get('availableCopies'),int) or not 0 <= proposed['availableCopies'] <= proposed['totalCopies']: errors.append('inventory quantities')
    changed=[k for k,v in protected.items() if proposed.get(k)!=v]
    if changed: errors.extend('protected field '+k for k in changed)
    if errors: raise ValueError('Record cannot be accepted; invalid fields: '+', '.join(errors))
    book.clear(); book.update(proposed)
    state.setdefault('verified',{})[book_id]={'source':'openlibrary','confirmedAt':time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime()),'workVerified':bool(work.get('openLibraryWorkId')),'editionVerified':bool(edition and edition.get('openLibraryEditionId')),'authorVerified':author_verified,'coverVerified':cover_verified}
    return state['verified'][book_id]


def review_session(books,state,*,input_fn=input,print_fn=print,fetcher=request_json,cover_checker=validate_cover,browser=webbrowser.open,out_json=OUTPUT_JSON,out_csv=OUTPUT_CSV,state_path=STATE,report_path=REPORT,contact_email=None,only_id=None,only_ids=None):
    """Interactive, resumable review; all network work follows an explicit action."""
    by_id={b['id']:b for b in books}
    if only_id and only_id not in {b['id'] for b in books}: raise ValueError(f'Unknown book ID: {only_id}')
    if only_ids is not None: pending=[b for b in books if b['id'] in only_ids and b['id'] not in state.get('verified',{})]
    else: pending=[b for b in books if b['id']==only_id] if only_id else [b for b in books if b['id'] not in state.get('verified',{})]
    index=0
    class SkipBook(Exception): pass
    class QuitReview(Exception): pass
    def network_call(operation):
        while True:
            try: return operation()
            except (OSError,TimeoutError,urllib.error.URLError) as exc:
                print_fn(f'Network request failed: {exc}. Progress is saved. [R]etry, [S]kip this book, or [Q]uit.')
                try: choice=input_fn('> ').strip().lower()
                except EOFError: raise QuitReview
                if choice=='r': continue
                if choice=='s': raise SkipBook
                raise QuitReview
    while index < len(pending):
        book=pending[index]; book_id=book['id']; slot=state.get('candidates',{}).get(book_id,{})
        selected_work=slot.get('selectedWork'); selected_edition=slot.get('selectedEdition')
        completed=len(books)-len(pending)
        position=f'targeted {book_id}' if only_id else f'{completed+index+1}/{len(books)}'
        print_fn(f"\n[{position}] {book['title']} — {book['author']} ({book['category']})")
        if slot.get('candidates'):
            for n,c in enumerate(slot['candidates'],1): print_fn(f"  {n}. {c.get('title')} — {c.get('author')} [{c.get('openLibraryWorkId')}] {c.get('verificationLevel','work')}")
        if selected_work: print_fn(f"Selected work: {selected_work.get('title')} / {selected_work.get('openLibraryWorkId')}")
        if selected_work:
            missing=[field for field in ('openLibraryWorkId',) if not selected_work.get(field)]
            if missing: print_fn('Missing work fields: '+', '.join(missing))
            if len(slot.get('candidates',[]))>1: print_fn(f"Ambiguous work results: {len(slot['candidates'])} candidates; confirm only after selecting the matching work.")
        if slot.get('editions'):
            for n,e in enumerate(slot['editions'],1): print_fn(f"  E{n}. {e.get('title')} | {e.get('isbn')} | {e.get('publisher')} | {e.get('publicationYear')} | {e.get('openLibraryEditionId')} | {e.get('languagePreference')} | cover {e.get('coverId')}")
        selected=selected_edition or selected_work
        if selected: print_fn(selected_record_text(selected,'edition' if selected_edition else 'work',state.get('verified',{}).get(book_id)))
        print_fn('Actions: [L]ook up [F]resh lookup [I]SBN [R]efine [C]andidate [E]dition [V]alidate cover [O]pen cover [A]ccept [S]kip [Q]uit')
        try: action=input_fn('> ').strip().lower()
        except EOFError: break
        if action=='q': break
        if action=='s': index+=1; continue
        if action in ('l','f','r'):
            title,author=book['title'],book['author']
            if action=='r': title=input_fn(f'Title [{title}]: ').strip() or title; author=input_fn(f'Author [{author}]: ').strip() or author
            try: result=network_call(lambda:lookup(title,author,cache=state.setdefault('cache',{}),email=contact_email,fetcher=fetcher,pause=None,refresh=action in ('f','r')))
            except SkipBook: index+=1; state_write(state,state_path); continue
            except QuitReview: break
            slot.update(result); slot['status']=result['status']; state.setdefault('candidates',{})[book_id]=slot
        elif action=='i':
            isbn=input_fn('ISBN: ').strip()
            try: candidate=network_call(lambda:lookup_isbn(isbn,fetcher))
            except ValueError as exc: print_fn(str(exc)); continue
            except SkipBook: index+=1; state_write(state,state_path); continue
            except QuitReview: break
            slot['candidates']=[candidate] if candidate else []; slot['selectedEdition']=candidate; slot['selectedWork']={'title':candidate.get('title'),'author':candidate.get('author'),'openLibraryWorkId':candidate.get('openLibraryWorkId')} if candidate else None
            state.setdefault('candidates',{})[book_id]=slot
        elif action=='c':
            try: n=int(input_fn('Candidate number: '))-1; work=slot.get('candidates',[])[n]
            except (ValueError,IndexError): print_fn('Invalid candidate.'); continue
            slot['selectedWork']=work; slot['selectedEdition']=None
            state.setdefault('candidates',{})[book_id]=slot
        elif action=='e':
            work=slot.get('selectedWork')
            if not work: print_fn('Select a candidate work first.'); continue
            try: slot['editions']=network_call(lambda:resolve_work_editions(work,fetcher))
            except SkipBook: index+=1; state_write(state,state_path); continue
            except QuitReview: break
            state.setdefault('candidates',{})[book_id]=slot
            try: n=int(input_fn('Edition number (0 to leave unselected): '))-1
            except ValueError: n=-1
            if 0<=n<len(slot['editions']): slot['selectedEdition']=slot['editions'][n]
        elif action=='v':
            candidate=slot.get('selectedEdition') or slot.get('selectedWork')
            if not candidate or not candidate.get('coverUrl'): print_fn('No selected cover URL.'); continue
            try: valid=network_call(lambda:cover_checker(candidate['coverUrl'],email=contact_email))
            except SkipBook: index+=1; state_write(state,state_path); continue
            except QuitReview: break
            except Exception as exc:
                print_fn(f'Cover validation internal error: {exc}. Existing validation status and cover URL were preserved.')
                state_write(state,state_path)
                continue
            candidate['coverValidated']=bool(valid); candidate['coverValidationStatus']='valid' if valid else 'unavailable_or_invalid'
            print_fn('Cover validated.' if valid else 'Cover rejected or unavailable.')
        elif action=='o':
            candidate=slot.get('selectedEdition') or slot.get('selectedWork')
            if candidate and candidate.get('coverUrl'): browser(candidate['coverUrl'])
            else: print_fn('No selected cover URL.')
        elif action=='a':
            candidate=slot.get('selectedEdition') or slot.get('selectedWork')
            if not candidate: print_fn('Select a work or edition first.'); continue
            work=slot.get('selectedWork') or candidate
            edition=slot.get('selectedEdition')
            print_fn(selected_record_text(candidate,'edition' if edition else 'work'))
            print_fn('Proposed catalog record: '+json.dumps(preview_record(book,work,edition),ensure_ascii=False,indent=2))
            if not candidate.get('author'):
                print_fn('Open Library author is unavailable; the proposed record preserves the seed author (if present) and marks that author unverified.')
            if input_fn('Confirm this reviewed record? [y/N] ').strip().lower()!='y': continue
            try: accept_record(book,work,edition,state,book_id)
            except ValueError as exc: print_fn(str(exc)); continue
            write_outputs(books,out_json,out_csv); state_write(state,state_path); export_report(books,state,report_path)
            pending=[] if only_id else [b for b in books if (only_ids is None or b['id'] in only_ids) and b['id'] not in state['verified']]; index=0
        state_write(state,state_path)
    state_write(state,state_path); export_report(books,state,report_path)
    print_fn('Review saved. '+json.dumps(export_report(books,state,report_path),ensure_ascii=False))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--input-json', default=str(DEFAULT_JSON)); parser.add_argument('--input-csv', default=str(DEFAULT_CSV))
    parser.add_argument('--output-json', default=str(OUTPUT_JSON)); parser.add_argument('--output-csv', default=str(OUTPUT_CSV)); parser.add_argument('--state', default=str(STATE)); parser.add_argument('--report', default=str(REPORT)); parser.add_argument('--contact-email', default=os.getenv('OPENLIBRARY_CONTACT_EMAIL'))
    sub = parser.add_subparsers(dest='command', required=True)
    sub.add_parser('export', help='Create separate outputs without changing source catalog')
    q = sub.add_parser('lookup', help='Search Open Library and cache candidates for review'); q.add_argument('--id'); q.add_argument('--title'); q.add_argument('--author'); q.add_argument('--isbn')
    q.add_argument('--refresh',action='store_true',help='Repeat a cached lookup')
    c = sub.add_parser('confirm', help='Apply a human-reviewed cached candidate'); c.add_argument('--id', required=True); c.add_argument('--index', type=int, required=True)
    local = sub.add_parser('stage-local', help='Stage a previously obtained JSON dataset for individual review'); local.add_argument('--file', required=True)
    review_parser=sub.add_parser('review',help='Interactively review unresolved catalog books'); review_parser.add_argument('--id',help='Review one record, including a previously confirmed record'); review_parser.add_argument('--auto-review',action='store_true',help='Review only uncertain or unmatched records from auto mode')
    auto_parser=sub.add_parser('auto',help='Batch-enrich only exact, unambiguous title and author matches')
    mode=auto_parser.add_mutually_exclusive_group(); mode.add_argument('--apply',action='store_true',help='Ask before saving automatic matches'); mode.add_argument('--dry-run',action='store_true',help='Preview only (the default)')
    auto_parser.add_argument('--refresh',action='store_true',help='Repeat cached batch searches for unresolved records')
    auto_parser.add_argument('--batch-size',type=int,default=4,choices=range(1,11),help='Books per title-only search.json batch (default 4; maximum 10)')
    auto_parser.add_argument('--local-works',help='Local Open Library works dump (JSONL or .gz TSV dump)')
    auto_parser.add_argument('--local-editions',help='Optional local editions dump (JSONL or .gz TSV dump)')
    auto_parser.add_argument('--local-authors',help='Optional local authors dump (JSONL or .gz TSV dump)')
    auto_parser.add_argument('--auto-report',default=str(AUTO_REPORT))
    args = parser.parse_args(); state = state_read(args.state); books = read_catalog(args.input_json)
    validate_distribution(books)
    if args.command == 'lookup':
        book = next((b for b in books if b['id'] == args.id), None) if args.id else None
        if args.id and args.id in state.get('verified', {}):
            print(f"Already verified: {args.id}; lookup skipped."); return
        title, author, isbn = args.title or (book or {}).get('title'), args.author or (book or {}).get('author'), args.isbn or (book or {}).get('isbn')
        if args.id and not book: raise SystemExit(f'Unknown book ID: {args.id}')
        result = lookup(title, author, isbn, state['cache'], args.contact_email,refresh=args.refresh)
        state['candidates'][args.id or hashlib.sha256(json.dumps(result['query'],sort_keys=True).encode()).hexdigest()] = result
        state_write(state,args.state); print(json.dumps(result,ensure_ascii=False,indent=2)); return
    if args.command == 'confirm':
        candidates = state.get('candidates',{}).get(args.id,{}).get('candidates',[])
        if args.index < 1 or args.index > len(candidates): raise SystemExit('Candidate index not found; run lookup --id first.')
        book = next((b for b in books if b['id']==args.id),None)
        if not book: raise SystemExit(f'Unknown book ID: {args.id}')
        candidate = candidates[args.index-1]
        if candidate.get('coverUrl'):
            try:
                valid=validate_cover(candidate['coverUrl'],email=args.contact_email)
            except (OSError, urllib.error.URLError, TimeoutError):
                valid=False
            candidate['coverValidated']=bool(valid)
            candidate['coverValidationStatus']='valid' if valid else 'unavailable_or_invalid'
        level=candidate.get('verificationLevel','work')
        print(selected_record_text(candidate,'edition' if level=='edition' else 'work'))
        print('Proposed catalog record: '+json.dumps(preview_record(book,candidate,candidate if level=='edition' else None),ensure_ascii=False,indent=2))
        if not candidate.get('author'): print('Open Library author is unavailable; the proposed record preserves the seed author (if present) and marks that author unverified.')
        if input('Confirm this reviewed record? [y/N] ').strip().lower() != 'y': print('No changes made.'); return
        accept_record(book,candidate,candidate if level=='edition' else None,state,args.id)
        write_outputs(books,args.output_json,args.output_csv); state_write(state,args.state); export_report(books,state,args.report); return
    if args.command == 'stage-local':
        state=stage_local_metadata(args.file,books,state); state_write(state,args.state)
        print('Local candidates staged. Review and confirm each with `confirm --id ID --index 1`.'); return
    if args.command == 'review':
        fetcher=lambda url,**kwargs:request_json(url,email=args.contact_email,**kwargs)
        cover_checker=validate_cover
        only_ids=None
        if args.auto_review:
            progress=state.get('autoProgress',{})
            only_ids={book['id'] for book in books if book['id'] not in state.get('verified',{}) and progress.get(book['id'],{}).get('status') not in ('matched','approved')}
        review_session(books,state,fetcher=fetcher,cover_checker=cover_checker,out_json=args.output_json,out_csv=args.output_csv,state_path=args.state,report_path=args.report,contact_email=args.contact_email,only_id=args.id,only_ids=only_ids); return
    if args.command == 'auto':
        if args.batch_size>10: raise SystemExit('Batch size cannot exceed 10.')
        books=merge_existing_enriched(books,args.output_json)
        books=merge_confirmed_state(books,state)
        validate_distribution(books)
        local_docs=read_local_dumps(books,args.local_works,args.local_editions,args.local_authors) if args.local_works else None
        if any((args.local_editions,args.local_authors)) and not args.local_works: raise SystemExit('--local-editions and --local-authors require --local-works.')
        summary=run_auto(books,state,email=args.contact_email,local_docs=local_docs,refresh=args.refresh,report_path=args.auto_report,batch_size=args.batch_size,state_path=args.state)
        print('Automated catalog preview: '+json.dumps(summary,ensure_ascii=False))
        if args.apply:
            saved=approve_auto_matches(books,state,output_json=args.output_json,output_csv=args.output_csv,report_path=args.report,state_path=args.state,auto_report_path=args.auto_report)
            print(f'Saved {saved} automatically matched records after approval.')
        else:
            print('Dry run only. No enriched catalog records were saved. Use --apply to review and approve changes.')
        return
    write_outputs(books,args.output_json,args.output_csv); report=export_report(books,state,args.report)
    print(f"Wrote {len(books)} records; verified metadata {report['verifiedMetadata']}, covers {report['verifiedCovers']}; unresolved {len(report['unresolved'])}.")

if __name__ == '__main__':
    try: main()
    except (ValueError, OSError, urllib.error.URLError, urllib.error.HTTPError) as exc: print(f'Error: {exc}',file=sys.stderr); sys.exit(2)
