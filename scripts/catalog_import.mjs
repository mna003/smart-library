#!/usr/bin/env node
import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
import { createInterface } from 'node:readline/promises';
import { stdin, stdout } from 'node:process';

const defaultSource = new URL('../data/seed/initial_catalog.json', import.meta.url);
const expectedCounts = new Map([
  ['Computer Science', 10], ['Engineering', 15], ['Mathematics', 10],
  ['Physics', 10], ['Business and Management', 10],
  ['English and Literature', 20], ['Islamic Studies', 5], ['Chemistry', 5],
  ['Biology', 5], ['General Knowledge', 10],
]);
const validCategories = new Set([
  ...expectedCounts.keys(), 'Economics', 'History', 'Social Sciences', 'Other',
]);
export const MAX_WRITE_BATCH_SIZE = 10;
const allowedBookFields = new Set([
  'id','title','author','isbn','category','description','publisher','publicationYear',
  'shelfLocation','totalCopies','availableCopies','isActive','coverUrl',
  'openLibraryWorkId','openLibraryEditionId','metadataSource',
]);
const requiredBookFields = [
  'id','title','author','isbn','category','description','publisher','publicationYear',
  'shelfLocation','totalCopies','availableCopies','isActive',
];

export function parseCsv(input) {
  const rows = [];
  let row = [], cell = '', quoted = false;
  for (let index = 0; index < input.length; index++) {
    const char = input[index];
    if (quoted) {
      if (char === '"' && input[index + 1] === '"') { cell += '"'; index++; }
      else if (char === '"') quoted = false;
      else cell += char;
    } else if (char === '"') quoted = true;
    else if (char === ',') { row.push(cell); cell = ''; }
    else if (char === '\n') { row.push(cell.replace(/\r$/, '')); rows.push(row); row = []; cell = ''; }
    else cell += char;
  }
  if (quoted) throw new Error('CSV contains an unterminated quoted field.');
  if (cell.length || row.length) { row.push(cell.replace(/\r$/, '')); rows.push(row); }
  const [headers, ...values] = rows.filter((entry) => entry.some((value) => value.length));
  if (!headers) throw new Error('CSV is empty.');
  const expectedHeaders = ['id','title','author','isbn','category','description','publisher','publicationYear','shelfLocation','totalCopies','availableCopies','isActive','coverUrl','openLibraryWorkId','openLibraryEditionId','metadataSource'];
  if (headers.join('|') !== expectedHeaders.join('|')) throw new Error(`CSV headers must be: ${expectedHeaders.join(',')}`);
  return values.map((values, index) => {
    if (values.length !== headers.length) throw new Error(`CSV row ${index + 2} has ${values.length} fields; expected ${headers.length}.`);
    const record = Object.fromEntries(headers.map((header, i) => [header, values[i]]));
    for (const field of ['publicationYear','totalCopies','availableCopies']) {
      record[field] = record[field] === '' ? null : Number(record[field]);
    }
    if (!['true', 'false'].includes(record.isActive.toLowerCase())) throw new Error(`CSV row ${index + 2}: isActive must be true or false.`);
    record.isActive = record.isActive.toLowerCase() === 'true';
    for (const field of ['coverUrl','openLibraryWorkId','openLibraryEditionId']) record[field] ||= null;
    return record;
  });
}

export function validateCatalog(books, { requireSeedDistribution = true } = {}) {
  const errors = [];
  if (!Array.isArray(books)) return ['Catalog must contain a books array.'];
  if (requireSeedDistribution && books.length !== 100) errors.push(`Expected exactly 100 books; found ${books.length}.`);
  const ids = new Set(), isbns = new Set(), editions = new Set(), shelves = new Set();
  const counts = new Map();
  for (const [index, book] of books.entries()) {
    const row = index + 1;
    if (!book || typeof book !== 'object' || Array.isArray(book)) {
      errors.push(`Book ${row}: must be an object.`);
      continue;
    }
    for (const field of requiredBookFields) if (!(field in book)) errors.push(`Book ${row}: ${field} is required by Firestore rules.`);
    for (const field of Object.keys(book)) if (!allowedBookFields.has(field)) errors.push(`Book ${row}: unsupported Firestore field ${field}.`);
    for (const field of ['id','title','author','category','shelfLocation']) {
      if (typeof book[field] !== 'string' || !book[field].trim()) errors.push(`Book ${row}: ${field} is required.`);
    }
    if (typeof book.title === 'string' && book.title.length > 160) errors.push(`Book ${row}: title exceeds 160 characters.`);
    if (typeof book.author === 'string' && book.author.length > 120) errors.push(`Book ${row}: author exceeds 120 characters.`);
    if (typeof book.isbn !== 'string' || book.isbn.length > 20) errors.push(`Book ${row}: isbn must be a string of at most 20 characters.`);
    if (typeof book.description !== 'string' || book.description.length > 2000) errors.push(`Book ${row}: description must be a string of at most 2000 characters.`);
    if (typeof book.publisher !== 'string' || book.publisher.length > 120) errors.push(`Book ${row}: publisher must be a string of at most 120 characters.`);
    if (typeof book.shelfLocation === 'string' && book.shelfLocation.length > 80) errors.push(`Book ${row}: shelfLocation exceeds 80 characters.`);
    if (typeof book.id === 'string') {
      if (!/^[a-z0-9_-]{1,120}$/.test(book.id)) errors.push(`Book ${row}: id must use lowercase letters, numbers, underscores or hyphens.`);
      if (ids.has(book.id)) errors.push(`Book ${row}: duplicate id ${book.id}.`);
      ids.add(book.id);
    }
    if (typeof book.category === 'string') {
      if (!validCategories.has(book.category)) errors.push(`Book ${row}: category is not allowed by Firestore rules.`);
      counts.set(book.category, (counts.get(book.category) ?? 0) + 1);
    }
    const isbn = String(book.isbn ?? '').replace(/[\s-]/g, '').toUpperCase();
    if (isbn && !validIsbn(isbn)) errors.push(`Book ${row}: ISBN checksum is invalid.`);
    if (isbn && isbns.has(isbn)) errors.push(`Book ${row}: duplicate ISBN ${isbn}.`);
    if (isbn) isbns.add(isbn);
    if (book.shelfLocation && shelves.has(book.shelfLocation)) errors.push(`Book ${row}: duplicate shelf location ${book.shelfLocation}.`);
    if (book.shelfLocation) shelves.add(book.shelfLocation);
    const edition = book.openLibraryEditionId;
    if (edition && editions.has(edition)) errors.push(`Book ${row}: duplicate Open Library edition ${edition}.`);
    if (edition) editions.add(edition);
    if (book.openLibraryWorkId != null && (typeof book.openLibraryWorkId !== 'string' || !/^OL\d+W$/.test(book.openLibraryWorkId))) errors.push(`Book ${row}: invalid Open Library work ID.`);
    if (edition != null && (typeof edition !== 'string' || !/^OL\d+M$/.test(edition))) errors.push(`Book ${row}: invalid Open Library edition ID.`);
    if (book.coverUrl != null && (typeof book.coverUrl !== 'string' || book.coverUrl.length > 300 || !/^https:\/\/covers\.openlibrary\.org\/b\/(?:id|olid|isbn)\/[A-Za-z0-9-]+-[SML]\.jpg(?:\?default=false)?$/.test(book.coverUrl))) errors.push(`Book ${row}: unsupported cover URL.`);
    if (!Number.isInteger(book.totalCopies) || book.totalCopies < 0 || book.totalCopies > 100000) errors.push(`Book ${row}: totalCopies must be an integer from 0 to 100000.`);
    if (!Number.isInteger(book.availableCopies) || book.availableCopies < 0 || book.availableCopies > book.totalCopies) errors.push(`Book ${row}: availableCopies must be between zero and totalCopies.`);
    if (book.availableCopies !== book.totalCopies) errors.push(`Book ${row}: seed availableCopies must equal totalCopies.`);
    if (typeof book.isActive !== 'boolean') errors.push(`Book ${row}: isActive must be boolean.`);
    if (book.publicationYear != null && (!Number.isInteger(book.publicationYear) || book.publicationYear < 1000 || book.publicationYear > 2100)) errors.push(`Book ${row}: publicationYear is invalid.`);
    if (book.metadataSource !== undefined && !['manual','openlibrary'].includes(book.metadataSource)) errors.push(`Book ${row}: metadataSource must be manual or openlibrary.`);
  }
  if (requireSeedDistribution) {
    for (const [category, expected] of expectedCounts) {
      const actual = counts.get(category) ?? 0;
      if (actual !== expected) errors.push(`${category}: expected ${expected}, found ${actual}.`);
    }
    for (const category of counts.keys()) if (!expectedCounts.has(category)) errors.push(`Unexpected seed category: ${category}.`);
  }
  return errors;
}

function validIsbn(value) {
  if (/^\d{9}[\dX]$/.test(value)) return [...value].reduce((sum, char, i) => sum + (char === 'X' ? 10 : Number(char)) * (10 - i), 0) % 11 === 0;
  if (/^\d{13}$/.test(value)) return [...value].reduce((sum, char, i) => sum + Number(char) * (i % 2 ? 3 : 1), 0) % 10 === 0;
  return false;
}

export function deterministicId(book) {
  if (book.id) return book.id;
  const hash = createHash('sha256').update(`${book.title.trim().toLowerCase()}|${book.author.trim().toLowerCase()}`).digest('hex').slice(0, 20);
  return `catalog_${hash}`;
}

export async function loadFirebaseApiKey(read = readFile) {
  const configPaths = [
    new URL('../android/app/google-services.json', import.meta.url),
    new URL('../lib/firebase_options.dart', import.meta.url),
  ];
  for (const path of configPaths) {
    try {
      const content = await read(path, 'utf8');
      const jsonMatch = content.match(/"current_key"\s*:\s*"([^"]+)"/);
      const dartMatch = content.match(/apiKey:\s*'([^']+)'/);
      const key = jsonMatch?.[1] ?? dartMatch?.[1];
      if (key) return key;
    } catch { /* Try the other checked-in Firebase configuration. */ }
  }
  throw new Error('Could not find a Firebase Web API key in google-services.json or firebase_options.dart.');
}

export async function authenticateAdministrator(email, password, apiKey, fetchImpl = fetch) {
  let response;
  try {
    response = await fetchImpl(`https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${encodeURIComponent(apiKey)}`, {
      method: 'POST', headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    });
  } catch (error) {
    const reason = error?.name === 'TimeoutError' || error?.name === 'AbortError' ? 'timed out' : 'failed due to a network error';
    throw new Error(`Firebase Authentication request ${reason}. Check connectivity and retry.`);
  }
  if (!response.ok) throw new Error(`Firebase Authentication failed (HTTP ${response.status}). Check the account and Email/Password provider.`);
  const auth = await parseJsonResponse(response, 'Firebase Authentication');
  if (!auth.idToken || !auth.localId || auth.email?.toLowerCase() !== email.toLowerCase()) throw new Error('Firebase Authentication returned incomplete account details.');
  return { idToken: auth.idToken, uid: auth.localId, email: auth.email };
}

export async function parseJsonResponse(response, label) {
  try { return await response.json(); }
  catch {
    throw new Error(`${label} returned malformed JSON (HTTP ${response.status}). Check connectivity or any configured proxy.`);
  }
}

function firestoreDocumentValue(value) {
  if (value?.stringValue !== undefined) return value.stringValue;
  if (value?.booleanValue !== undefined) return value.booleanValue;
  if (value?.integerValue !== undefined) return Number(value.integerValue);
  if (value?.nullValue !== undefined) return null;
  if (value?.timestampValue !== undefined) return value.timestampValue;
  return undefined;
}

export async function verifyAdministratorProfile(project, auth, fetchImpl = fetch) {
  const name = `projects/${project}/databases/(default)/documents/users/${auth.uid}`;
  const url = `https://firestore.googleapis.com/v1/${name}`;
  let response;
  try { response = await fetchImpl(url, { headers: { authorization: `Bearer ${auth.idToken}` } }); }
  catch (error) {
    const reason = error?.name === 'TimeoutError' || error?.name === 'AbortError' ? 'timed out' : 'failed due to a network error';
    throw new Error(`Administrator profile lookup ${reason}. No descriptions were changed; retry when connectivity is available.`);
  }
  if (!response.ok) throw new Error(`Could not verify the signed-in user's Firestore profile (HTTP ${response.status}).`);
  const document = await parseJsonResponse(response, 'Administrator profile lookup');
  const fields = Object.fromEntries(Object.entries(document.fields ?? {}).map(([key, value]) => [key, firestoreDocumentValue(value)]));
  if (document.name !== name || fields.uid !== auth.uid || String(fields.email ?? '').toLowerCase() !== auth.email.toLowerCase() || fields.role !== 'admin' || fields.isActive !== true) {
    throw new Error('The signed-in account does not have an existing active administrator profile in Firestore.');
  }
  return fields;
}

export function firestoreFields(book) {
  const fields = {};
  for (const [key, value] of Object.entries(book)) {
    if (key === 'createdAt' || key === 'updatedAt') continue;
    if (value == null) fields[key] = { nullValue: null };
    else if (typeof value === 'string') fields[key] = { stringValue: value };
    else if (typeof value === 'boolean') fields[key] = { booleanValue: value };
    else if (Number.isInteger(value)) fields[key] = { integerValue: String(value) };
  }
  return fields;
}

export function firestoreDocumentName(project, bookId) {
  return `projects/${project}/databases/(default)/documents/books/${bookId}`;
}

export async function promptHidden(promptText, rl) {
  stdout.write(promptText);
  const original = rl._writeToOutput;
  rl._writeToOutput = () => {};
  try { return await rl.question(''); }
  finally { rl._writeToOutput = original; stdout.write('\n'); }
}

export async function importCatalog(books, { project, idToken, fetchImpl = fetch, confirm = async () => false, batchSize = MAX_WRITE_BATCH_SIZE } = {}) {
  if (!project || !idToken) throw new Error('Live import requires a Firebase ID token and --project.');
  if (!Number.isInteger(batchSize) || batchSize < 1 || batchSize > MAX_WRITE_BATCH_SIZE) throw new Error(`Write batch size must be between 1 and ${MAX_WRITE_BATCH_SIZE}.`);
  const documentsApi = `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(project)}/databases/(default)/documents`;
  const headers = { authorization: `Bearer ${idToken}` };
  const existing = new Set();
  for (let offset = 0; offset < books.length; offset += 10) {
    await Promise.all(books.slice(offset, offset + 10).map(async (book) => {
      const response = await fetchImpl(`${documentsApi}/books/${encodeURIComponent(book.id)}`, { headers });
      if (response.ok) existing.add(book.id);
      else if (response.status !== 404) throw new Error(`Could not check book ${book.id}: Firestore returned HTTP ${response.status}.`);
    }));
  }
  const pending = books.filter((book) => !existing.has(book.id));
  console.log(`Import plan: ${books.length} validated; ${existing.size} existing will be skipped; ${pending.length} new records are eligible for create-only writes.`);
  if (!pending.length) return { created: 0, skipped: existing.size };
  if (!await confirm(pending.length, existing.size)) throw new Error('Import cancelled; no writes were sent.');
  let created = 0;
  for (let offset = 0; offset < pending.length; offset += batchSize) {
    const batch = pending.slice(offset, offset + batchSize);
    const writes = batch.map((book) => ({
      update: { name: firestoreDocumentName(project, book.id), fields: firestoreFields(book) },
      currentDocument: { exists: false },
      updateTransforms: [{ fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' }, { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' }],
    }));
    const response = await fetchImpl(`${documentsApi}:commit`, { method: 'POST', headers: { ...headers, 'content-type': 'application/json' }, body: JSON.stringify({ writes }) });
    if (!response.ok) throw new Error(`Firestore batch failed with HTTP ${response.status}; rerun safely to skip existing records.`);
    created += batch.length;
    console.log(`Created ${created}/${pending.length} new records.`);
  }
  console.log(`Import finished: ${created} created, ${existing.size} existing skipped.`);
  return { created, skipped: existing.size };
}

export async function main(args) {
  const flags = new Set(args);
  const apply = flags.has('--apply');
  if (apply && flags.has('--dry-run')) throw new Error('Choose either --dry-run or --apply.');
  const sourceArg = args.find((value, i) => args[i - 1] === '--source');
  const source = sourceArg ? new URL(sourceArg, `file://${process.cwd()}/`) : defaultSource;
  const raw = await readFile(source, 'utf8');
  let books = source.pathname.endsWith('.csv') ? parseCsv(raw) : JSON.parse(raw).books;
  books = books.map((book) => ({ ...book, id: deterministicId(book) }));
  const isSeed = source.pathname.endsWith('initial_catalog.json') || source.pathname.endsWith('initial_catalog.csv') || source.pathname.endsWith('/data/enriched/catalog.json');
  const errors = validateCatalog(books, { requireSeedDistribution: isSeed });
  if (errors.length) throw new Error(`Catalog validation failed:\n${errors.map((error) => `- ${error}`).join('\n')}`);
  const metadata = books.filter((book) => book.isbn || book.publisher || book.publicationYear != null || book.openLibraryWorkId || book.openLibraryEditionId).length;
  const covers = books.filter((book) => book.coverUrl).length;
  console.log(`Validated ${books.length} catalog records.`);
  console.log(`Records with optional bibliographic fields present: ${metadata}; cover references present: ${covers}.`);
  console.log('Inventory is simulated. No live database has been changed.');
  if (!apply) { console.log(`Dry run complete. Up to ${books.length} records would be created if none already exist.`); return; }

  const project = args.find((value, i) => args[i - 1] === '--project') ?? process.env.GCLOUD_PROJECT;
  if (!project) throw new Error('Live import requires --project.');
  const rl = createInterface({ input: stdin, output: stdout, terminal: Boolean(stdin.isTTY), historySize: 0 });
  try {
    const email = (await rl.question('Administrator email: ')).trim();
    let password = await promptHidden('Administrator password: ', rl);
    const apiKey = await loadFirebaseApiKey();
    let auth;
    try { auth = await authenticateAdministrator(email, password, apiKey); }
    finally { password = ''; }
    await verifyAdministratorProfile(project, auth);
    await importCatalog(books, {
      project, idToken: auth.idToken,
      confirm: async (count, skipped) => (await rl.question(`Type IMPORT ${count} to create ${count} records (${skipped} existing will be skipped): `)).trim() === `IMPORT ${count}`,
    });
  } finally {
    rl.close();
  }
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  main(process.argv.slice(2)).catch((error) => { console.error(error.message); process.exitCode = 1; });
}
