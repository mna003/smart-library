import csv
import gzip
import json
import tempfile
import time
import unittest
from unittest.mock import patch
from pathlib import Path

import catalog_enrich as ce

class CatalogEnrichTests(unittest.TestCase):
    CLEAN_CODE_EDITION={'title':'Clean Code','author':'Robert C. Martin','isbn':'9780132350884','publisher':'Prentice Hall','publicationYear':2008,'openLibraryWorkId':'OL17618370W','openLibraryEditionId':'OL26222911M','coverId':15126503,'coverUrl':'https://covers.openlibrary.org/b/id/15126503-M.jpg?default=false','verificationLevel':'edition','metadataSource':'openlibrary'}

    def test_isbn_validation(self):
        self.assertTrue(ce.valid_isbn('978-0-13-235088-4'))
        self.assertTrue(ce.valid_isbn('0-306-40615-2'))
        self.assertFalse(ce.valid_isbn('9780132350885'))

    def test_lookup_candidates_and_ambiguity_are_not_auto_accepted(self):
        calls=[]
        def fetch(url, email=None):
            calls.append(url)
            return {'docs':[{'title':'Clean Code','author_name':['Robert C. Martin'],'isbn':['9780132350884'],'edition_key':['OL26222911M'],'key':'/works/OL17618370W','cover_i':15126503}, {'title':'Clean Code: A Handbook','author_name':['Other'],'key':'/works/OL22W'}]}
        cache={}
        result=ce.lookup('Clean Code','Robert C. Martin',cache=cache,fetcher=fetch,pause=None)
        self.assertEqual(len(result['candidates']),2)
        self.assertNotIn('verified',result)
        self.assertIn('/b/id/15126503-M.jpg?default=false',result['candidates'][0]['coverUrl'])
        ce.lookup('Clean Code','Robert C. Martin',cache=cache,fetcher=fetch,pause=None)
        self.assertEqual(len(calls),1)

    def test_work_to_edition_resolution_keeps_only_linked_english_editions(self):
        def fetch(url, email=None):
            if '/editions.json' in url: return {'entries':[{'key':'/books/OL1M'},{'key':'/books/OL2M'}]}
            if url.endswith('/OL1M.json'): return {'key':'/books/OL1M','works':[{'key':'/works/OL9W'}],'isbn_13':['9780132350884'],'publishers':['Prentice Hall'],'publish_date':'July 2008','languages':[{'key':'/languages/eng'}],'covers':[15126503]}
            return {'key':'/books/OL2M','works':[{'key':'/works/OL999W'}],'isbn_13':['9780000000002'],'publishers':['Wrong Publisher'],'publish_date':'2000','languages':[{'key':'/languages/fre'}],'covers':[12]}
        editions=ce.resolve_work_editions({'openLibraryWorkId':'OL9W','title':'Clean Code'},fetch)
        self.assertEqual(len(editions),1)
        self.assertEqual(editions[0]['openLibraryEditionId'],'OL1M')
        self.assertEqual(editions[0]['isbn'],'9780132350884')
        self.assertEqual(editions[0]['publisher'],'Prentice Hall')
        self.assertIn('/b/id/15126503-M.jpg',editions[0]['coverUrl'])

    def test_direct_isbn_lookup_returns_edition_of_linked_work(self):
        seen=[]
        def fetch(url,email=None):
            seen.append(url)
            if '/isbn/' in url: return {'key':'/books/OL26222911M','works':[{'key':'/works/OL17618370W'}]}
            if url.endswith('/OL17618370W.json'): return {'title':'Clean Code','authors':[{'author':{'key':'/authors/OL1A'}}]}
            if url.endswith('/authors/OL1A.json'): return {'name':'Robert C. Martin'}
            if '/editions.json' in url: return {'entries':[{'key':'/books/OL26222911M'}]}
            return {'key':'/books/OL26222911M','works':[{'key':'/works/OL17618370W'}],'isbn_13':['9780132350884'],'publishers':['Prentice Hall'],'publish_date':'July 2008','languages':[{'key':'/languages/eng'}],'covers':[15126503]}
        candidate=ce.lookup_isbn('9780132350884',fetch)
        self.assertEqual(candidate['openLibraryWorkId'],'OL17618370W')
        self.assertEqual(candidate['openLibraryEditionId'],'OL26222911M')
        self.assertEqual(candidate['author'],'Robert C. Martin')
        self.assertEqual(candidate['publicationYear'],2008)
        self.assertTrue(any('/isbn/9780132350884.json' in x for x in seen))

    def test_publication_year_parsing_common_formats_and_ambiguous_values(self):
        for value in ('2008','July 2008','July 15, 2008','2008-07-15'):
            with self.subTest(value=value): self.assertEqual(ce.parse_publication_year(value),2008)
        for value in ('','July 2008/09','07/08/2008','2008-99-40','circa 2008',None):
            with self.subTest(value=value): self.assertIsNone(ce.parse_publication_year(value))

    def test_interactive_cover_validation_forwards_email_once_with_and_without_contact(self):
        class Headers(dict): pass
        class Response:
            status=200
            headers=Headers({'Content-Type':'image/jpeg'})
            def read(self,limit): return b'\xff\xd8\xff\xe0\x00\x70'+b'x'*110+b'\xff\xc0\x00\x0b\x08\x01\x2c\x00\xc8\x01\x01\x11\x00'+b'\xff\xd9'
            def __enter__(self): return self
            def __exit__(self,*args): pass
        for email in ('catalog@example.org',None):
            with self.subTest(email=email), tempfile.TemporaryDirectory() as d:
                books=ce.read_catalog(ce.DEFAULT_JSON); book=books[0]; calls=[]
                def opener(request,timeout): calls.append(request.get_header('User-agent')); return Response()
                state={'cache':{},'verified':{},'candidates':{book['id']:{'selectedWork':dict(self.CLEAN_CODE_EDITION)}}}
                actions=iter(['V','Q']); ce._last_request_at=time.monotonic()
                with patch.object(ce.urllib.request,'urlopen',opener):
                    ce.review_session(books,state,input_fn=lambda prompt='':next(actions),print_fn=lambda _:None,fetcher=lambda *a,**k:{},cover_checker=ce.validate_cover,contact_email=email,state_path=Path(d)/'state.json',report_path=Path(d)/'report.json')
                self.assertTrue(state['candidates'][book['id']]['selectedWork']['coverValidated'])
                self.assertEqual(len(calls),1)
                self.assertEqual('mailto:catalog@example.org' in calls[0],bool(email))

    def test_interactive_internal_cover_error_preserves_prior_success_and_cover_url(self):
        books=ce.read_catalog(ce.DEFAULT_JSON); book=books[0]
        book['coverUrl']=self.CLEAN_CODE_EDITION['coverUrl']
        candidate={**self.CLEAN_CODE_EDITION,'coverValidated':True,'coverValidationStatus':'valid'}
        state={'cache':{},'verified':{},'candidates':{book['id']:{'selectedWork':candidate}}}
        actions=iter(['V','Q']); output=[]
        with tempfile.TemporaryDirectory() as d:
            ce.review_session(books,state,input_fn=lambda prompt='':next(actions),print_fn=output.append,cover_checker=lambda *a,**k:(_ for _ in ()).throw(TypeError('bad forwarding')),state_path=Path(d)/'state.json',report_path=Path(d)/'report.json')
        self.assertTrue(candidate['coverValidated']); self.assertEqual(candidate['coverValidationStatus'],'valid')
        self.assertEqual(book['coverUrl'],self.CLEAN_CODE_EDITION['coverUrl'])
        self.assertTrue(any('internal error' in line for line in output))
        self.assertFalse(any('Cover rejected' in line for line in output))

    def test_incorrect_cached_cover_failure_can_be_revalidated(self):
        books=ce.read_catalog(ce.DEFAULT_JSON); book=books[0]
        candidate={**self.CLEAN_CODE_EDITION,'coverValidated':False,'coverValidationStatus':'unavailable_or_invalid'}
        state={'cache':{},'verified':{},'candidates':{book['id']:{'selectedWork':candidate}}}
        actions=iter(['V','Q'])
        with tempfile.TemporaryDirectory() as d:
            ce.review_session(books,state,input_fn=lambda prompt='':next(actions),print_fn=lambda _:None,cover_checker=lambda *a,**k:True,state_path=Path(d)/'state.json',report_path=Path(d)/'report.json')
        self.assertTrue(candidate['coverValidated']); self.assertEqual(candidate['coverValidationStatus'],'valid')

    def test_acceptance_populates_clean_code_edition_fixture(self):
        book=ce.read_catalog(ce.DEFAULT_JSON)[0]
        state={'verified':{}}
        edition={**self.CLEAN_CODE_EDITION,'coverValidated':True,'coverValidationStatus':'valid'}
        result=ce.accept_record(book,edition,edition,state,book['id'])
        for key in ('author','isbn','publisher','publicationYear','openLibraryWorkId','openLibraryEditionId','coverUrl'):
            self.assertEqual(book[key],self.CLEAN_CODE_EDITION[key])
        self.assertTrue(result['editionVerified']); self.assertTrue(result['authorVerified']); self.assertTrue(result['coverVerified'])

    def test_auto_exact_match_selects_edition_and_never_validates_cover_by_url(self):
        book=ce.read_catalog(ce.DEFAULT_JSON)[0]
        doc={'key':'/works/OL17618370W','title':'Clean Code','author_name':['Robert C. Martin'],'cover_i':8065615,'editions':{'docs':[{'key':'/books/OL26222911M','title':'Clean Code','language':['eng'],'isbn_13':['9780132350884'],'publisher':['Prentice Hall'],'publish_date':'July 2008','cover_i':15126503}]}}
        result=ce.auto_match_books([book],[doc])[book['id']]
        self.assertEqual(result['status'],'matched')
        candidate=result['candidate']
        self.assertEqual(candidate['openLibraryWorkId'],'OL17618370W')
        self.assertEqual(candidate['openLibraryEditionId'],'OL26222911M')
        self.assertEqual(candidate['publicationYear'],2008)
        self.assertEqual(candidate['coverId'],15126503)
        self.assertFalse(candidate['coverValidated'])

    def test_auto_ambiguous_and_conflicting_works_are_flagged(self):
        book=ce.read_catalog(ce.DEFAULT_JSON)[0]
        first={'key':'/works/OL1W','title':book['title'],'author_name':[book['author']]}
        second={**first,'key':'/works/OL2W'}
        result=ce.auto_match_books([book],[first,second])[book['id']]
        self.assertEqual(result['status'],'matched')
        self.assertEqual(result['matchType'],'duplicate-work-resolution')
        conflict={**first,'key':'/works/OL3W','author_name':['Someone Else']}
        result=ce.auto_match_books([book],[conflict])[book['id']]
        self.assertEqual(result['status'],'uncertain')

    def test_normalized_titles_and_author_initials_order_and_unicode(self):
        seed={'id':'case','title':'Shigley’s Mechanical Engineering Design','author':'Richard G. Budynas and J. Keith Nisbett'}
        candidate={'key':'/works/OL1W','title':'Shigley\'s Mechanical Engineering Design, 11th Edition','author_name':['J. Keith Nisbett','Richard G Budynas'],'editions':{'docs':[{'key':'/books/OL1M','title':'Shigley’s Mechanical Engineering Design','language':['eng'],'isbn_13':['9781260569948'],'cover_i':12345}]}}
        result=ce.auto_match_books([seed],[candidate])['case']
        self.assertEqual(result['status'],'matched')
        self.assertEqual(result['matchType'],'normalized')
        self.assertEqual(ce.author_relevance('J. R. R. Tolkien',['John Ronald Reuel Tolkien'])[0],3)
        self.assertEqual(ce.title_relevance('The Handmaid’s Tale',"The Handmaid's Tale")[0],4)
        self.assertEqual(ce.title_relevance('Introduction to Quantum Mechanics','Introduction to Quantum Mechanics: An Introduction')[0],3)
        self.assertEqual(ce.title_relevance('Computer Networking: A Top–Down Approach','Computer Networking: A Top-Down Approach')[0],4)

    def test_similar_material_title_is_reviewed_not_auto_accepted(self):
        seed={'id':'case','title':'The Great Gatsby','author':'F. Scott Fitzgerald'}
        altered={'key':'/works/OL1W','title':'The Great Gatsby: A Graphic Novel','author_name':['F. Scott Fitzgerald']}
        result=ce.auto_match_books([seed],[altered])['case']
        self.assertNotEqual(result['status'],'matched')
        self.assertEqual(result['status'],'uncertain')

    def test_actual_cached_failed_cases_resolve_duplicate_works_and_citation_authors(self):
        fixture=json.loads((Path(__file__).parent/'fixtures/catalog_auto_cached_cases.json').read_text())
        catalog={b['id']:b for b in ce.read_catalog(ce.DEFAULT_JSON)}
        results={}
        for book_id,record in fixture['records'].items():
            book=catalog[book_id]
            results[book_id]=ce.auto_match_books([book],record['workCandidates'])[book_id]
        for book_id in ('seed_cs_05_introduction_to_algorithms','seed_cs_10_code_complete','seed_lit_01_pride_and_prejudice','seed_lit_02_jane_eyre','seed_lit_06_the_great_gatsby','seed_lit_15_frankenstein'):
            self.assertEqual(results[book_id]['status'],'matched',book_id)
            self.assertIn(results[book_id]['matchType'],('exact','normalized','duplicate-work-resolution'))
            self.assertTrue(results[book_id]['rationale'])
        self.assertEqual(results['seed_cs_10_code_complete']['candidate']['openLibraryWorkId'],'OL2722063W')
        self.assertEqual(results['seed_lit_01_pride_and_prejudice']['candidate']['openLibraryWorkId'],'OL66524W')
        self.assertEqual(results['seed_lit_15_frankenstein']['candidate']['openLibraryWorkId'],'OL34412196W')

    def test_report_includes_outcome_rationale_work_edition_cover_for_every_record(self):
        books=ce.read_catalog(ce.DEFAULT_JSON)
        state={'verified':{},'autoProgress':{books[0]['id']:{'status':'matched','matchType':'exact','rationale':'Exact title and author.','candidate':{**self.CLEAN_CODE_EDITION,'coverReferenceLevel':'edition'}}}}
        with tempfile.TemporaryDirectory() as d:
            report=ce.auto_report(books,state,Path(d)/'report.json')
        self.assertEqual(len(report['records']),100)
        first=next(row for row in report['records'] if row['id']==books[0]['id'])
        self.assertEqual(first['matchingOutcome'],'matched')
        self.assertEqual(first['selectedWorkId'],'OL17618370W')
        self.assertEqual(first['selectedEditionId'],'OL26222911M')
        self.assertTrue(first['availableCoverReference'])
        self.assertFalse(first['coverValidated'])
        self.assertEqual(first['matchingRationale'],'Exact title and author.')

    def test_auto_batches_cache_and_resume_without_touching_confirmed_records(self):
        books=ce.read_catalog(ce.DEFAULT_JSON)[:2]
        confirmed_id=books[1]['id']; calls=[]
        docs=[{'key':'/works/OL1W','title':books[0]['title'],'author_name':[books[0]['author']]}]
        def fetch(url,email=None): calls.append(url); return {'docs':docs}
        state={'cache':{},'verified':{confirmed_id:{'source':'manual','workVerified':True}},'autoProgress':{}}
        with tempfile.TemporaryDirectory() as d:
            ce.run_auto(books,state,fetcher=fetch,report_path=Path(d)/'auto.json',state_path=Path(d)/'state.json')
            ce.run_auto(books,state,fetcher=fetch,report_path=Path(d)/'auto.json',state_path=Path(d)/'state.json')
        self.assertEqual(len(calls),1)
        self.assertEqual(state['autoProgress'][books[0]['id']]['status'],'matched')
        self.assertNotIn(confirmed_id,state['autoProgress'])

    def test_confirmed_cached_metadata_is_reused_without_reprocessing(self):
        books=ce.read_catalog(ce.DEFAULT_JSON)
        book=books[0]
        candidate={**self.CLEAN_CODE_EDITION,'coverValidated':True}
        state={'verified':{book['id']:{'workVerified':True,'editionVerified':True,'authorVerified':True,'coverVerified':True}},'candidates':{book['id']:{'selectedEdition':candidate}}}
        ce.merge_confirmed_state(books,state)
        self.assertEqual(book['isbn'],'9780132350884')
        self.assertEqual(book['publisher'],'Prentice Hall')
        self.assertEqual(book['openLibraryEditionId'],'OL26222911M')
        calls=[]
        with tempfile.TemporaryDirectory() as d:
            ce.run_auto([book],state,fetcher=lambda *a,**k:calls.append(a),report_path=Path(d)/'r.json',state_path=Path(d)/'s.json')
        self.assertFalse(calls)
        self.assertNotIn(book['id'],state.get('autoProgress',{}))

    def test_auto_approval_preserves_inventory_confirmed_data_and_distribution(self):
        books=ce.read_catalog(ce.DEFAULT_JSON)
        book=books[0]
        book['publisher']='Existing Publisher'
        book['isbn']='9780132350884'
        protected={k:book[k] for k in ('id','category','description','shelfLocation','totalCopies','availableCopies','isActive')}
        candidate={**self.CLEAN_CODE_EDITION,'publisher':'Prentice Hall','coverValidated':False}
        state={'verified':{},'autoProgress':{book['id']:{'status':'matched','candidate':candidate}}}
        with tempfile.TemporaryDirectory() as d:
            saved=ce.approve_auto_matches(books,state,input_fn=lambda _: 'y',output_json=Path(d)/'catalog.json',output_csv=Path(d)/'catalog.csv',report_path=Path(d)/'report.json',state_path=Path(d)/'state.json',auto_report_path=Path(d)/'auto-report.json')
            self.assertEqual(saved,1)
            self.assertEqual(ce.read_catalog(Path(d)/'catalog.csv'),json.loads((Path(d)/'catalog.json').read_text())['books'])
        self.assertEqual(book['publisher'],'Existing Publisher')
        self.assertEqual(book['isbn'],'9780132350884')
        self.assertEqual({k:book[k] for k in protected},protected)
        self.assertEqual(sum(b['category']==book['category'] for b in books),ce.EXPECTED[book['category']])
        self.assertFalse(state['verified'][book['id']]['coverVerified'])

    def test_local_official_dump_jsonl_and_tsv_gzip_are_supported(self):
        books=ce.read_catalog(ce.DEFAULT_JSON)[:1]
        with tempfile.TemporaryDirectory() as d:
            works=Path(d)/'works.jsonl'; authors=Path(d)/'authors.jsonl'; editions=Path(d)/'editions.txt.gz'
            works.write_text(json.dumps({'key':'/works/OL17618370W','title':'Clean Code','authors':[{'author':{'key':'/authors/OL1A'}}]})+'\n')
            authors.write_text(json.dumps({'key':'/authors/OL1A','name':'Robert C. Martin'})+'\n')
            with gzip.open(editions,'wt',encoding='utf-8') as f:
                rec={'key':'/books/OL26222911M','title':'Clean Code','works':[{'key':'/works/OL17618370W'}],'isbn_13':['9780132350884'],'publishers':['Prentice Hall'],'publish_date':'July 2008','languages':[{'key':'/languages/eng'}],'covers':[15126503]}
                f.write('edition\t/books/OL26222911M\t1\t2020-01-01T00:00:00Z\t'+json.dumps(rec)+'\n')
            docs=ce.read_local_dumps(books,works,editions,authors)
        result=ce.auto_match_books(books,docs)[books[0]['id']]
        self.assertEqual(result['status'],'matched')
        self.assertEqual(result['candidate']['author'],'Robert C. Martin')
        self.assertEqual(result['candidate']['openLibraryEditionId'],'OL26222911M')

    def test_work_author_resolution_uses_linked_author_reference(self):
        calls=[]
        def fetch(url,email=None):
            calls.append(url)
            return {'name':'Robert C. Martin'}
        author=ce.resolve_work_author({'authors':[{'author':{'key':'/authors/OL123A'}}]},fetch)
        self.assertEqual(author,'Robert C. Martin')
        self.assertIn('authors/OL123A.json',calls[0])

    def test_partial_acceptance_preserves_seed_values_and_marks_fallback_author_unverified(self):
        books=ce.read_catalog(ce.DEFAULT_JSON); book=books[0]
        existing={k:book[k] for k in ('author','publisher','publicationYear','isbn','id','category','shelfLocation','totalCopies','availableCopies','isActive','description')}
        work={'openLibraryWorkId':'OL1W','author':None}
        edition={'openLibraryWorkId':'OL1W','openLibraryEditionId':'OL1M','author':None,'isbn':None,'publisher':'','publicationYear':None}
        state={'verified':{}}
        result=ce.accept_record(book,work,edition,state,book['id'])
        for key,value in existing.items(): self.assertEqual(book[key],value)
        self.assertFalse(result['authorVerified'])
        self.assertTrue(result['editionVerified'])
        self.assertFalse(result['coverVerified'])

    def test_selected_record_display_includes_metadata_missing_and_cover_status(self):
        record={'title':'Clean Code','author':'Robert C. Martin','isbn':'9780132350884','publisher':'Prentice Hall','publicationYear':2008,'openLibraryWorkId':'OL17618370W','openLibraryEditionId':'OL26222911M','coverUrl':'https://covers.openlibrary.org/b/id/15126503-M.jpg?default=false','coverValidationStatus':'valid'}
        rendered=ce.selected_record_text(record,'edition')
        for field in ('Selected edition','Title: Clean Code','Author: Robert C. Martin','ISBN: 9780132350884','Publisher: Prentice Hall','Publication year: 2008','Work ID: OL17618370W','Edition ID: OL26222911M','Cover URL: https://','Cover validation: valid','Missing fields: none','pending human confirmation'):
            self.assertIn(field,rendered)

    def test_cover_validation_result_persists_and_is_displayed(self):
        books=ce.read_catalog(ce.DEFAULT_JSON); book=books[0]
        actions=iter(['L','C','1','V','Q'])
        def fetch(url,email=None): return {'docs':[{'title':book['title'],'author_name':[book['author']],'key':'/works/OL1W','cover_i':15126503}]}
        out=[]
        with tempfile.TemporaryDirectory() as d:
            state={'cache':{},'candidates':{},'verified':{}}
            ce.review_session(books,state,input_fn=lambda prompt='':next(actions),print_fn=out.append,fetcher=fetch,cover_checker=lambda *a,**k:True,state_path=Path(d)/'state.json',report_path=Path(d)/'report.json')
            candidate=state['candidates'][book['id']]['selectedWork']
            self.assertTrue(candidate['coverValidated'])
            self.assertEqual(candidate['coverValidationStatus'],'valid')
            self.assertTrue(any('Cover validation: valid' in line for line in out))

    def test_dns_failure_can_be_retried_without_ending_review(self):
        books=ce.read_catalog(ce.DEFAULT_JSON); book=books[0]
        inputs=iter(['L','r','Q'])
        attempts=[]
        def fetch(url,email=None):
            attempts.append(url)
            if len(attempts)==1: raise OSError('Temporary failure in name resolution')
            return {'docs':[]}
        out=[]
        with tempfile.TemporaryDirectory() as d:
            state={'cache':{},'candidates':{},'verified':{}}
            ce.review_session(books,state,input_fn=lambda prompt='':next(inputs),print_fn=out.append,fetcher=fetch,state_path=Path(d)/'state.json',report_path=Path(d)/'report.json')
        self.assertEqual(len(attempts),2)
        self.assertTrue(any('Network request failed' in line for line in out))

    def test_review_actions_confirm_edition_and_resume_without_replacing_inventory(self):
        books=ce.read_catalog(ce.DEFAULT_JSON); book=books[0]
        original={k:book[k] for k in ('id','shelfLocation','totalCopies','availableCopies','isActive','description')}
        responses=iter(['L','C','1','E','1','V','A','y','Q'])
        def fetch(url,email=None):
            if '/search.json?' in url: return {'docs':[{'title':book['title'],'author_name':[book['author']],'key':'/works/OL9W','edition_key':['OL1M']}]}
            if '/editions.json' in url: return {'entries':[{'key':'/books/OL1M'}]}
            return {'key':'/books/OL1M','works':[{'key':'/works/OL9W'}],'isbn_13':['9780132350884'],'publishers':['Press'],'publish_date':'2008','languages':[{'key':'/languages/eng'}],'covers':[15126503]}
        output=[]
        with tempfile.TemporaryDirectory() as d:
            state={'cache':{},'candidates':{},'verified':{}}
            ce.review_session(books,state,input_fn=lambda prompt='':next(responses),print_fn=output.append,fetcher=fetch,cover_checker=lambda url,**kwargs:True,browser=lambda url:None,out_json=Path(d)/'out.json',out_csv=Path(d)/'out.csv',state_path=Path(d)/'state.json',report_path=Path(d)/'report.json')
            self.assertTrue(state['verified'][book['id']]['editionVerified'])
            self.assertTrue(state['verified'][book['id']]['coverVerified'])
            self.assertEqual(book['openLibraryEditionId'],'OL1M')
            self.assertEqual({k:book[k] for k in original},original)
            self.assertTrue(any('[1/100]' in line for line in output))

    def test_incomplete_cache_can_be_refreshed(self):
        cache={}; count=[]
        def fetch(url,email=None): count.append(1); return {'docs':[]}
        ce.lookup('Clean Code','Robert C. Martin',cache=cache,fetcher=fetch,pause=None)
        ce.lookup('Clean Code','Robert C. Martin',cache=cache,fetcher=fetch,pause=None)
        self.assertEqual(len(count),1)
        ce.lookup('Clean Code','Robert C. Martin',cache=cache,fetcher=fetch,pause=None,refresh=True)
        self.assertEqual(len(count),2)

    def test_invalid_isbn_stops_before_request(self):
        with self.assertRaises(ValueError): ce.lookup(isbn='123',fetcher=lambda *a,**k: self.fail())

    def test_cover_validation_rejects_placeholder_or_bad_response(self):
        class Headers(dict): pass
        class Response:
            status=200
            headers=Headers({'Content-Type':'image/jpeg'})
            def read(self, limit): return b'\xff\xd8\xff\xe0\x00\x70' + b'x'*110 + b'\xff\xc0\x00\x0b\x08\x01\x2c\x00\xc8\x01\x01\x11\x00' + b'\xff\xd9'
            def __enter__(self): return self
            def __exit__(self,*args): pass
        self.assertTrue(ce.validate_cover('https://covers.openlibrary.org/b/id/12-M.jpg?default=false',opener=lambda *a,**k:Response()))
        class Placeholder(Response):
            def read(self, limit): return b'GIF89a'+b'x'*200
        self.assertFalse(ce.validate_cover('https://covers.openlibrary.org/b/id/12-M.jpg?default=false',opener=lambda *a,**k:Placeholder()))

    def test_outputs_resume_preservation_and_consistency(self):
        books=ce.read_catalog(ce.DEFAULT_JSON)
        original={k:books[0][k] for k in ('id','category','shelfLocation','totalCopies','availableCopies','isActive','description')}
        with tempfile.TemporaryDirectory() as d:
            jp,cp=Path(d)/'catalog.json',Path(d)/'catalog.csv'
            ce.write_outputs(books,jp,cp)
            from_json=json.loads(jp.read_text())['books']; from_csv=ce.read_catalog(cp)
            self.assertEqual(from_json,from_csv)
            self.assertEqual({k:from_json[0][k] for k in original},original)
            state={'cache':{},'candidates':{},'verified':{}}
            ce.export_report(from_json,state,Path(d)/'report.json')
            self.assertEqual(json.loads((Path(d)/'report.json').read_text())['verifiedMetadata'],0)
            self.assertEqual(len(json.loads((Path(d)/'report.json').read_text())['unresolved']),100)
        ce.validate_distribution(books)
        books[0]['totalCopies'] += 1
        self.assertEqual(books[0]['totalCopies'],original['totalCopies']+1)

    def test_distribution_rejects_wrong_count(self):
        with self.assertRaises(ValueError): ce.validate_distribution(ce.read_catalog(ce.DEFAULT_JSON)[:-1])

if __name__ == '__main__': unittest.main()
