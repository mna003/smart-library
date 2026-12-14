import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import {
  authenticateAdministrator, firestoreDocumentName, firestoreFields, importCatalog,
  loadFirebaseApiKey, parseCsv, validateCatalog, verifyAdministratorProfile, MAX_WRITE_BATCH_SIZE,
} from './catalog_import.mjs';

test('seed JSON contains exactly 100 valid records with the required distribution', async () => {
  const data = JSON.parse(await readFile(new URL('../data/seed/initial_catalog.json', import.meta.url), 'utf8'));
  assert.deepEqual(validateCatalog(data.books), []);
  assert.equal(data.books.length, 100);
});

test('CSV parser handles quoted commas, escaped quotes, and CRLF', () => {
  const csv = 'id,title,author,isbn,category,description,publisher,publicationYear,shelfLocation,totalCopies,availableCopies,isActive,coverUrl,openLibraryWorkId,openLibraryEditionId,metadataSource\r\n'
    + 'one,"A, Title","A ""Quoted"" Writer",,Other,"Line one, line two",,null,A-01,2,2,true,,,,manual\r\n';
  const [book] = parseCsv(csv);
  assert.equal(book.title, 'A, Title');
  assert.equal(book.author, 'A "Quoted" Writer');
  assert.equal(book.description, 'Line one, line two');
  assert.equal(book.totalCopies, 2);
  assert.equal(book.availableCopies, 2);
  assert.equal(book.isActive, true);
});

test('catalog validation catches duplicate ISBNs and inconsistent stock', () => {
  const book = {
    id: 'same', title: 'Title', author: 'Author', isbn: '9780306406157',
    category: 'Other', shelfLocation: 'A-01', totalCopies: 3,
    availableCopies: 2, isActive: true,
  };
  const errors = validateCatalog([book, { ...book, id: 'second', isbn: '978-0-306-40615-7' }], { requireSeedDistribution: false });
  assert.ok(errors.some((error) => error.includes('duplicate ISBN')));
  assert.ok(errors.some((error) => error.includes('seed availableCopies')));
});

test('enriched initial catalog validates against all book rule fields and distribution', async () => {
  const data = JSON.parse(await readFile(new URL('../data/enriched/catalog.json', import.meta.url), 'utf8'));
  assert.deepEqual(validateCatalog(data.books), []);
  assert.equal(data.books.length, 100);
  assert.ok(validateCatalog([{ ...data.books[0], unexpected: true }], { requireSeedDistribution: false }).some((error) => error.includes('unsupported Firestore field')));
  assert.ok(validateCatalog([{ ...data.books[0], publisher: 42 }], { requireSeedDistribution: false }).some((error) => error.includes('publisher must be a string')));
  assert.ok(validateCatalog([{ ...data.books[0], isbn: null }], { requireSeedDistribution: false }).some((error) => error.includes('isbn must be a string')));
});

test('Firebase email/password authentication returns only the ID token and sends credentials in the body', async () => {
  const calls = [];
  const auth = await authenticateAdministrator('admin@example.edu', 'local-secret', 'public-web-key', async (url, options) => {
    calls.push({ url, options });
    return { ok: true, json: async () => ({ idToken: 'id-token', refreshToken: 'refresh-token', localId: 'uid-1', email: 'admin@example.edu' }) };
  });
  assert.deepEqual(auth, { idToken: 'id-token', uid: 'uid-1', email: 'admin@example.edu' });
  assert.match(calls[0].url, /accounts:signInWithPassword\?key=public-web-key$/);
  assert.deepEqual(JSON.parse(calls[0].options.body), { email: 'admin@example.edu', password: 'local-secret', returnSecureToken: true });
  assert.equal(JSON.stringify(auth).includes('local-secret'), false);
});

test('Firebase Web API key is loaded from the checked-in app configuration', async () => {
  const key = await loadFirebaseApiKey();
  assert.match(key, /^AIza/);
});

test('administrator profile must exist, match the authenticated UID and be active admin', async () => {
  const auth = { uid: 'uid-1', email: 'admin@example.edu', idToken: 'id-token' };
  const name = 'projects/smart-library-3f8f6/databases/(default)/documents/users/uid-1';
  const calls = [];
  await verifyAdministratorProfile('smart-library-3f8f6', auth, async (url, options) => {
    calls.push({ url, options });
    return { ok: true, json: async () => ({ name, fields: {
      uid: { stringValue: 'uid-1' }, email: { stringValue: 'admin@example.edu' },
      role: { stringValue: 'admin' }, isActive: { booleanValue: true },
    } }) };
  });
  assert.equal(calls[0].url, `https://firestore.googleapis.com/v1/${name}`);
  assert.equal(calls[0].options.headers.authorization, 'Bearer id-token');
  await assert.rejects(() => verifyAdministratorProfile('smart-library-3f8f6', auth, async () => ({
    ok: true, json: async () => ({ name, fields: { uid: { stringValue: 'uid-1' }, email: { stringValue: 'admin@example.edu' }, role: { stringValue: 'admin' }, isActive: { booleanValue: false } } }),
  })), /existing active administrator profile/);
});

test('Firestore write resource name uses document resource path, not HTTPS URL', () => {
  assert.equal(firestoreDocumentName('smart-library-3f8f6', 'seed_cs_01_clean_code'), 'projects/smart-library-3f8f6/databases/(default)/documents/books/seed_cs_01_clean_code');
  assert.equal(MAX_WRITE_BATCH_SIZE, 10);
});

test('create-only import uses authenticated REST payloads and skips existing records on safe reruns', async () => {
  const book = {
    id: 'seed_cs_01_clean_code', title: 'Clean Code', author: 'Robert C. Martin', isbn: '9780132350884',
    category: 'Computer Science', description: '', publisher: 'Prentice Hall', publicationYear: 2008,
    shelfLocation: 'CS-A-01', totalCopies: 5, availableCopies: 5, isActive: true,
    coverUrl: null, openLibraryWorkId: 'OL17618370W', openLibraryEditionId: 'OL26222911M', metadataSource: 'openlibrary',
  };
  const calls = [];
  let exists = false;
  const fetchImpl = async (url, options = {}) => {
    calls.push({ url, options });
    if (url.endsWith('/books/seed_cs_01_clean_code')) return { ok: exists, status: exists ? 200 : 404, json: async () => ({}) };
    assert.ok(url.endsWith(':commit'));
    const payload = JSON.parse(options.body);
    assert.equal(payload.writes.length, 1);
    const write = payload.writes[0];
    assert.equal(write.update.name, 'projects/smart-library-3f8f6/databases/(default)/documents/books/seed_cs_01_clean_code');
    assert.equal(write.currentDocument.exists, false);
    assert.deepEqual(write.updateTransforms.map((item) => item.fieldPath), ['createdAt', 'updatedAt']);
    assert.equal(write.update.fields.title.stringValue, 'Clean Code');
    assert.equal(write.update.fields.publicationYear.integerValue, '2008');
    assert.equal(write.update.fields.isbn.stringValue, '9780132350884');
    assert.equal(options.headers.authorization, 'Bearer id-token');
    exists = true;
    return { ok: true, status: 200 };
  };
  let confirmations = 0;
  const first = await importCatalog([book], { project: 'smart-library-3f8f6', idToken: 'id-token', fetchImpl, confirm: async () => { confirmations++; return true; } });
  assert.deepEqual(first, { created: 1, skipped: 0 });
  const second = await importCatalog([book], { project: 'smart-library-3f8f6', idToken: 'id-token', fetchImpl, confirm: async () => { confirmations++; return true; } });
  assert.deepEqual(second, { created: 0, skipped: 1 });
  assert.equal(confirmations, 1);
  assert.equal(calls.filter((call) => call.url.endsWith(':commit')).length, 1);
  assert.ok(firestoreFields(book).title.stringValue);
});

test('live writes require explicit approval and never exceed conservative batch size', async () => {
  const book = { id: 'book1', title: 'Title', author: 'Author', isbn: '', category: 'Other', description: '', publisher: '', publicationYear: null, shelfLocation: 'A-01', totalCopies: 1, availableCopies: 1, isActive: true };
  const requests = [];
  await assert.rejects(() => importCatalog([book], { project: 'project', idToken: 'token', batchSize: 11, fetchImpl: async () => { requests.push(1); }, confirm: async () => true }), /between 1 and 10/);
  assert.deepEqual(requests, []);
  await assert.rejects(() => importCatalog([book], { project: 'project', idToken: 'token', fetchImpl: async () => ({ ok: false, status: 404 }), confirm: async () => false }), /Import cancelled/);
});
