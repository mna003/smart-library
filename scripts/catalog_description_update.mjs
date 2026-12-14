#!/usr/bin/env node
import { readFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
import { createInterface } from 'node:readline/promises';
import { stdin, stdout } from 'node:process';
import { authenticateAdministrator, loadFirebaseApiKey, verifyAdministratorProfile, firestoreDocumentName, promptHidden } from './catalog_import.mjs';

const defaultSource = new URL('../data/enriched/book_descriptions.json', import.meta.url);
const catalogSource = new URL('../data/enriched/catalog.json', import.meta.url);
const timeoutMs = 15000;

function timedFetch(fetchImpl) {
  return (url, options = {}) => fetchImpl(url, { ...options, signal: AbortSignal.timeout(timeoutMs) });
}

export function validateDescriptionSet(descriptions, books) {
  const errors = [];
  if (!Array.isArray(descriptions)) return ['Description source must be an array.'];
  if (descriptions.length !== books.length) errors.push(`Expected ${books.length} descriptions; found ${descriptions.length}.`);
  const known = new Set(books.map((book) => book.id));
  const seen = new Set();
  for (const [index, row] of descriptions.entries()) {
    if (!row || typeof row.id !== 'string' || !known.has(row.id)) errors.push(`Description ${index + 1} has an unknown book ID.`);
    if (seen.has(row?.id)) errors.push(`Duplicate description for ${row.id}.`);
    seen.add(row?.id);
    if (typeof row.description !== 'string' || row.description.length > 2000) errors.push(`Description ${row?.id ?? index + 1} must be a string up to 2000 characters.`);
    else {
      const words = row.description.trim().split(/\s+/).filter(Boolean).length;
      if (words < 60 || words > 100) errors.push(`Description ${row.id} must contain 60–100 words; found ${words}.`);
    }
  }
  for (const book of books) if (!seen.has(book.id)) errors.push(`Missing description for ${book.id}.`);
  return errors;
}

export function decodeFields(fields = {}) {
  return Object.fromEntries(Object.entries(fields).map(([key, value]) => [key, value.stringValue ?? value.booleanValue ?? value.integerValue ?? null]));
}

export function parseBatchGetResponse(text) {
  if (typeof text !== 'string' || !text.trim()) {
    throw new Error('Firestore batchGet returned an empty response body.');
  }
  const source = text.trim();
  if (source.startsWith('[')) {
    let values;
    try { values = JSON.parse(source); }
    catch (error) { throw malformedBatchResponse(error, 1); }
    if (!Array.isArray(values) || values.some((value) => !value || typeof value !== 'object' || Array.isArray(value))) {
      throw new Error('Firestore batchGet returned an unexpected JSON response shape.');
    }
    return values;
  }

  // Firestore's batchGet is a streamed JSON response. Parse complete top-level
  // objects instead of assuming each response is compacted onto one line.
  const values = [];
  let cursor = 0;
  while (cursor < source.length) {
    while (/\s/.test(source[cursor] ?? '')) cursor++;
    if (cursor >= source.length) break;
    if (source[cursor] !== '{') {
      throw new Error(`Firestore batchGet returned an unexpected response at streamed result ${values.length + 1}.`);
    }
    const start = cursor;
    let depth = 0, inString = false, escaped = false;
    for (; cursor < source.length; cursor++) {
      const char = source[cursor];
      if (inString) {
        if (escaped) escaped = false;
        else if (char === '\\') escaped = true;
        else if (char === '"') inString = false;
        continue;
      }
      if (char === '"') inString = true;
      else if (char === '{' || char === '[') depth++;
      else if (char === '}' || char === ']') depth--;
      if (depth === 0) { cursor++; break; }
    }
    if (depth !== 0 || inString) throw new Error(`Firestore batchGet returned an incomplete JSON object at streamed result ${values.length + 1}.`);
    try { values.push(JSON.parse(source.slice(start, cursor))); }
    catch (error) { throw malformedBatchResponse(error, values.length + 1); }
  }
  if (!values.length || values.some((value) => !value || typeof value !== 'object' || Array.isArray(value))) {
    throw new Error('Firestore batchGet returned an unexpected JSON response shape.');
  }
  return values;
}

function malformedBatchResponse(error, index) {
  const position = String(error?.message ?? '').match(/position (\d+)/)?.[1];
  return new Error(`Firestore batchGet JSON parsing failed at streamed result ${index}${position ? ` (character ${position})` : ''}. The response was malformed; check the network, proxy, or Firestore response format.`);
}

export async function updateDescriptions(descriptions, { project, idToken, fetchImpl = fetch, apply = false, batchSize = 10, log = () => {} } = {}) {
  if (!project || !idToken) throw new Error('Description updates require a verified Firebase ID token and project.');
  if (!Number.isInteger(batchSize) || batchSize < 1 || batchSize > 10) throw new Error('Batch size must be between 1 and 10.');
  const fetcher = timedFetch(fetchImpl);
  const api = `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(project)}/databases/(default)/documents`;
  const found = new Map();
  const missing = new Set();
  for (let offset = 0; offset < descriptions.length; offset += batchSize) {
    const batch = descriptions.slice(offset, offset + batchSize);
    let response;
    try {
      response = await fetcher(`${api}:batchGet`, {
        method: 'POST', headers: { authorization: `Bearer ${idToken}`, 'content-type': 'application/json' },
        body: JSON.stringify({ documents: batch.map((row) => firestoreDocumentName(project, row.id)), mask: { fieldPaths: ['description'] } }),
      });
    } catch (error) {
      const reason = error?.name === 'TimeoutError' || error?.name === 'AbortError' ? 'timed out' : 'failed due to a network error';
      throw new Error(`Firestore batch read ${reason}. No descriptions were changed. Retry when connectivity is available.`);
    }
    if (!response.ok) {
      const contentType = response.headers?.get?.('content-type') ?? 'unknown content type';
      throw new Error(`Firestore batch read returned HTTP ${response.status} (${contentType}). No descriptions were changed; confirm project access and retry.`);
    }
    let body;
    try { body = await response.text(); }
    catch {
      throw new Error('Firestore batch read response body could not be read. No descriptions were changed; retry the read-only preview.');
    }
    let items;
    try { items = parseBatchGetResponse(body); }
    catch (error) {
      if (error instanceof SyntaxError) throw new Error('Firestore batchGet response JSON was malformed. No descriptions were changed; retry or inspect the network/proxy response.');
      const contentType = response.headers?.get?.('content-type') ?? 'unknown content type';
      throw new Error(`${error.message} HTTP ${response.status} response content type: ${contentType}. No descriptions were changed.`);
    }
    for (const item of items) {
      if (item.found) found.set(item.found.name.split('/').at(-1), decodeFields(item.found.fields));
      else if (item.missing) missing.add(item.missing.split('/').at(-1));
      else throw new Error('Firestore batchGet returned a JSON result without a found or missing document. No descriptions were changed.');
    }
    log(`Read ${Math.min(offset + batch.length, descriptions.length)}/${descriptions.length}.`);
  }
  const skipped = [], pending = [];
  for (const row of descriptions) {
    if (missing.has(row.id) || !found.has(row.id)) skipped.push({ id: row.id, reason: 'missing' });
    else if (found.get(row.id).description === row.description) skipped.push({ id: row.id, reason: 'same' });
    else pending.push(row);
  }
  if (!apply) return { updated: 0, skipped, missing: skipped.filter((x) => x.reason === 'missing').length, failed: 0, planned: pending.length };
  let updated = 0, failed = 0;
  for (let offset = 0; offset < pending.length; offset += batchSize) {
    const batch = pending.slice(offset, offset + batchSize);
    const writes = batch.map((row) => ({
      update: { name: firestoreDocumentName(project, row.id), fields: { description: { stringValue: row.description } } },
      updateMask: { fieldPaths: ['description'] },
      currentDocument: { exists: true },
      updateTransforms: [{ fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' }],
    }));
    const response = await fetcher(`${api}:commit`, { method: 'POST', headers: { authorization: `Bearer ${idToken}`, 'content-type': 'application/json' }, body: JSON.stringify({ writes }) });
    if (!response.ok) { failed += batch.length; log(`Update batch failed (HTTP ${response.status}).`); }
    else updated += batch.length;
  }
  return { updated, skipped, missing: skipped.filter((x) => x.reason === 'missing').length, failed, planned: pending.length };
}

export async function main(args) {
  const apply = args.includes('--apply');
  const project = args.find((value, i) => args[i - 1] === '--project') ?? 'smart-library-3f8f6';
  const sourceArg = args.find((value, i) => args[i - 1] === '--source');
  const [rawDescriptions, rawCatalog] = await Promise.all([readFile(sourceArg ?? defaultSource, 'utf8'), readFile(catalogSource, 'utf8')]);
  const descriptions = JSON.parse(rawDescriptions), books = JSON.parse(rawCatalog).books;
  const errors = validateDescriptionSet(descriptions, books);
  if (errors.length) throw new Error(`Description validation failed:\n${errors.map((error) => `- ${error}`).join('\n')}`);
  console.log(`Validated ${descriptions.length} descriptions; default mode is read-only dry run.`);
  if (args.includes('--local-dry-run')) {
    const current = new Map(books.map((book) => [book.id, book.description]));
    const changed = descriptions.filter((row) => current.get(row.id) !== row.description).length;
    console.log(`Local data check: ${changed} descriptions differ; no credentials requested and no network calls made.`);
    return;
  }
  const rl = createInterface({ input: stdin, output: stdout, terminal: Boolean(stdin.isTTY), historySize: 0 });
  try {
    const email = (await rl.question('Administrator email: ')).trim();
    let password = await promptHidden('Administrator password: ', rl);
    let auth;
    console.log('Signing in to Firebase Authentication...');
    try { auth = await authenticateAdministrator(email, password, await loadFirebaseApiKey(), timedFetch(fetch)); }
    finally { password = ''; }
    console.log('Authentication succeeded. Verifying the active administrator profile...');
    await verifyAdministratorProfile(project, auth, timedFetch(fetch));
    console.log('Administrator profile verified. Reading Firestore descriptions (read-only preview)...');
    const result = await updateDescriptions(descriptions, { project, idToken: auth.idToken, apply: false, log: (line) => console.log(line) });
    console.log(`Plan: ${result.planned} changed; ${result.skipped.filter((x) => x.reason === 'same').length} unchanged; ${result.missing} missing; ${result.failed} failed.`);
    if (apply && result.planned) {
      const answer = (await rl.question(`Type UPDATE ${result.planned} to change descriptions only: `)).trim();
      if (answer !== `UPDATE ${result.planned}`) throw new Error('Update cancelled.');
      const completed = await updateDescriptions(descriptions, { project, idToken: auth.idToken, apply: true, log: (line) => console.log(line) });
      console.log(`Finished: ${completed.updated} updated; ${completed.skipped.length} skipped; ${completed.missing} missing; ${completed.failed} failed.`);
    }
  } finally { rl.close(); }
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) main(process.argv.slice(2)).catch((error) => { console.error(error.message); process.exitCode = 1; });
