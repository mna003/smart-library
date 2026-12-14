#!/usr/bin/env node
import { readFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
import { createInterface } from 'node:readline/promises';
import { stdin, stdout } from 'node:process';
import {
  authenticateAdministrator, loadFirebaseApiKey, verifyAdministratorProfile, firestoreDocumentName, promptHidden,
} from './catalog_import.mjs';
import { decodeFields, parseBatchGetResponse } from './catalog_description_update.mjs';

const catalogUrl = new URL('../data/enriched/catalog.json', import.meta.url);
const cacheUrl = new URL('../data/enriched/cover_audit_cache.json', import.meta.url);
const timeoutMs = 12000;

export function coverCandidates(cache, books) {
  const known = new Map(books.map((book) => [book.id, book]));
  const rows = [];
  for (const [id, result] of Object.entries(cache?.recovery ?? {})) {
    if (result?.status !== 'candidate' || !known.has(id)) continue;
    for (const candidate of result.candidates ?? []) {
      const book = known.get(id);
      const isbn = String(book.isbn ?? '').replace(/[\s-]/g, '').toUpperCase();
      const candidateIsbn = String(candidate.isbn ?? '').replace(/[\s-]/g, '').toUpperCase();
      const coverId = candidate.coverId;
      const exactIsbn = Boolean(isbn) && candidateIsbn === isbn &&
        candidate.evidence === 'catalog ISBN matched the returned edition and linked work';
      const trustedEdition = candidate.evidence ===
        'previously verified catalog work and edition IDs matched the edition response' &&
        candidate.openLibraryWorkId === book.openLibraryWorkId &&
        candidate.openLibraryEditionId === book.openLibraryEditionId &&
        (!isbn || candidateIsbn === isbn);
      const expectedUrl = Number.isInteger(coverId) && coverId > 0
        ? `https://covers.openlibrary.org/b/id/${coverId}-M.jpg?default=false` : '';
      if ((!exactIsbn && !trustedEdition) || !/^OL\d+W$/.test(candidate.openLibraryWorkId ?? '') ||
          !/^OL\d+M$/.test(candidate.openLibraryEditionId ?? '') ||
          candidate.coverUrl !== expectedUrl || !result.checkedAt ||
          cache.covers?.[candidate.coverUrl]?.status !== 'valid') continue;
      rows.push({ id, book, candidate });
    }
  }
  return rows;
}

export function validateExistingBook(row, remote) {
  if (!remote) return 'document missing';
  if (remote.title !== row.book.title || remote.author !== row.book.author) return 'title or author does not match the local catalog';
  const expectedIsbn = String(row.book.isbn ?? '').replace(/[\s-]/g, '').toUpperCase();
  const remoteIsbn = String(remote.isbn ?? '').replace(/[\s-]/g, '').toUpperCase();
  if (remoteIsbn !== expectedIsbn) return 'ISBN does not match the local catalog';
  if (remote.coverUrl && remote.coverUrl !== row.candidate.coverUrl) return 'document already has a different cover URL';
  if (remote.openLibraryWorkId && remote.openLibraryWorkId !== row.candidate.openLibraryWorkId) return 'work identifier does not match';
  if (remote.openLibraryEditionId && remote.openLibraryEditionId !== row.candidate.openLibraryEditionId) return 'edition identifier does not match';
  return null;
}

export function buildCoverWrites(project, rows) {
  return rows.map(({ id, candidate }) => ({
    update: {
      name: firestoreDocumentName(project, id),
      fields: { coverUrl: { stringValue: candidate.coverUrl } },
    },
    updateMask: { fieldPaths: ['coverUrl'] },
    currentDocument: { exists: true },
    updateTransforms: [{ fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' }],
  }));
}

function timedFetch(fetchImpl = fetch) {
  return (url, options = {}) => fetchImpl(url, { ...options, signal: AbortSignal.timeout(timeoutMs) });
}

async function readSource() {
  const [catalogText, cacheText] = await Promise.all([
    readFile(catalogUrl, 'utf8'), readFile(cacheUrl, 'utf8'),
  ]);
  const books = JSON.parse(catalogText).books;
  const cache = JSON.parse(cacheText);
  const rows = coverCandidates(cache, books);
  if (!rows.length) throw new Error('No exact-ISBN validated cover candidates are ready. Run the read-only cover recovery first.');
  return rows;
}

async function readRemote(project, idToken, rows, fetchImpl) {
  const api = `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(project)}/databases/(default)/documents`;
  const response = await fetchImpl(`${api}:batchGet`, {
    method: 'POST',
    headers: { authorization: `Bearer ${idToken}`, 'content-type': 'application/json' },
    body: JSON.stringify({
      documents: rows.map((row) => firestoreDocumentName(project, row.id)),
      mask: { fieldPaths: ['title', 'author', 'isbn', 'coverUrl', 'openLibraryWorkId', 'openLibraryEditionId'] },
    }),
  });
  if (!response.ok) throw new Error(`Read-only Firestore preview failed with HTTP ${response.status}.`);
  const values = parseBatchGetResponse(await response.text());
  const found = new Map();
  for (const value of values) {
    if (value.found) found.set(value.found.name.split('/').at(-1), decodeFields(value.found.fields));
  }
  return found;
}

export async function createPlan(project, idToken, rows, fetchImpl = fetch) {
  const found = await readRemote(project, idToken, rows, timedFetch(fetchImpl));
  return rows.map((row) => ({
    ...row,
    skipReason: validateExistingBook(row, found.get(row.id)),
  }));
}

export async function applyCoverWrites(project, idToken, plan, fetchImpl = fetch) {
  const eligible = plan.filter((row) => !row.skipReason);
  if (!eligible.length) return 0;
  const api = `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(project)}/databases/(default)/documents`;
  const writes = buildCoverWrites(project, eligible);
  const response = await timedFetch(fetchImpl)(`${api}:commit`, {
    method: 'POST',
    headers: { authorization: `Bearer ${idToken}`, 'content-type': 'application/json' },
    body: JSON.stringify({ writes }),
  });
  if (!response.ok) throw new Error(`Cover-only update failed with HTTP ${response.status}.`);
  return writes.length;
}

export async function main(args) {
  const apply = args.includes('--apply');
  const project = args.find((value, index) => args[index - 1] === '--project') ?? 'smart-library-3f8f6';
  const rows = await readSource();
  console.log(`Prepared ${rows.length} exact-ISBN cover candidate(s). Mode: ${apply ? 'preview, then explicit apply confirmation' : 'read-only preview'}.`);
  const rl = createInterface({ input: stdin, output: stdout, terminal: Boolean(stdin.isTTY), historySize: 0 });
  try {
    const email = (await rl.question('Administrator email: ')).trim();
    let password = await promptHidden('Administrator password: ', rl);
    let auth;
    try { auth = await authenticateAdministrator(email, password, await loadFirebaseApiKey(), timedFetch()); }
    finally { password = ''; }
    await verifyAdministratorProfile(project, auth, timedFetch());
    console.log('Active administrator verified. Reading current book fields (read-only)...');
    const plan = await createPlan(project, auth.idToken, rows);
    for (const row of plan) {
      console.log(row.skipReason
        ? `SKIP ${row.id}: ${row.skipReason}`
        : `UPDATE ${row.id}: ${row.book.title} → ${row.candidate.coverUrl}`);
    }
    const eligible = plan.filter((row) => !row.skipReason);
    console.log(`Preview complete: ${eligible.length} eligible; ${plan.length - eligible.length} skipped. No writes made.`);
    if (!apply || !eligible.length) return;
    const answer = (await rl.question(`Type UPDATE ${eligible.length} COVERS to apply only coverUrl and server updatedAt: `)).trim();
    if (answer !== `UPDATE ${eligible.length} COVERS`) throw new Error('Update cancelled.');
    console.log('Revalidating current documents before the cover-only write...');
    const finalPlan = await createPlan(project, auth.idToken, eligible);
    const changed = finalPlan.filter((row) => row.skipReason);
    if (changed.length) throw new Error(`Current documents changed after preview (${changed.length} conflict(s)); no writes made.`);
    console.log(`Applied ${await applyCoverWrites(project, auth.idToken, finalPlan)} cover-only update(s).`);
  } finally { rl.close(); }
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  main(process.argv.slice(2)).catch((error) => { console.error(error.message); process.exitCode = 1; });
}
