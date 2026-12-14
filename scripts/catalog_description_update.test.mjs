import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { parseBatchGetResponse, validateDescriptionSet, updateDescriptions } from './catalog_description_update.mjs';
import { authenticateAdministrator, parseCsv, promptHidden, verifyAdministratorProfile } from './catalog_import.mjs';

const descriptions = JSON.parse(await readFile(new URL('../data/enriched/book_descriptions.json', import.meta.url), 'utf8'));
const catalog = JSON.parse(await readFile(new URL('../data/enriched/catalog.json', import.meta.url), 'utf8')).books;
const csv = parseCsv(await readFile(new URL('../data/enriched/catalog.csv', import.meta.url), 'utf8'));
assert.deepEqual(validateDescriptionSet(descriptions, catalog), []);
assert.equal(descriptions.length, 100);
const descriptionById = new Map(descriptions.map((row) => [row.id, row.description]));
assert.equal(csv.length, 100);
assert(csv.every((row) => descriptionById.get(row.id) === row.description));

let authCall;
const auth = await authenticateAdministrator('admin@example.edu', 'secret-test-only', 'web-key', async (url, options) => {
  authCall = { url, body: JSON.parse(options.body) };
  return { ok: true, json: async () => ({ idToken: 'token', localId: 'uid', email: 'admin@example.edu' }) };
});
assert.equal(auth.uid, 'uid');
assert.deepEqual(authCall.body, { email: 'admin@example.edu', password: 'secret-test-only', returnSecureToken: true });

let adminUrl;
await verifyAdministratorProfile('demo-project', auth, async (url) => {
  adminUrl = url;
  return { ok: true, json: async () => ({ name: 'projects/demo-project/databases/(default)/documents/users/uid', fields: {
    uid: { stringValue: 'uid' }, email: { stringValue: 'admin@example.edu' }, role: { stringValue: 'admin' }, isActive: { booleanValue: true },
  } }) };
});
assert.match(adminUrl, /users\/uid$/);

const sample = descriptions.slice(0, 2);
assert.equal(parseBatchGetResponse(`{\n  "missing": "projects/demo/databases/(default)/documents/books/x"\n}`)[0].missing.endsWith('/x'), true);
assert.equal(parseBatchGetResponse('{"missing":"one"}\n{"missing":"two"}').length, 2);
assert.throws(
  () => parseBatchGetResponse("{'found': {'fields': {'description': 'sensitive-token'}}}"),
  (error) => error.message.includes('Firestore batchGet JSON parsing failed') && !error.message.includes('sensitive-token'),
);

let echoed = false;
const originalWrite = (text) => { if (text === 'local-password-must-not-echo') echoed = true; };
const promptInterface = {
  _writeToOutput: originalWrite,
  async question() { this._writeToOutput('local-password-must-not-echo'); return 'local-password-must-not-echo'; },
};
const hiddenPassword = await promptHidden('Test password prompt: ', promptInterface);
assert.equal(hiddenPassword, 'local-password-must-not-echo');
assert.equal(echoed, false);
assert.equal(promptInterface._writeToOutput, originalWrite);
await assert.rejects(
  authenticateAdministrator('admin@example.edu', 'local-password-must-not-echo', 'web-key', async () => ({
    ok: true, status: 200,
    json: async () => { throw new SyntaxError('sensitive-token malformed JSON'); },
  })),
  (error) => error.message.includes('Firebase Authentication returned malformed JSON') && !error.message.includes('sensitive-token'),
);

const requests = [];
const mockFetch = async (url, options) => {
  requests.push({ url, options, body: options.body ? JSON.parse(options.body) : undefined });
  if (url.endsWith(':batchGet')) {
    return { ok: true, text: async () => sample.map((row, index) => JSON.stringify(index === 0
      ? { found: { name: `projects/demo-project/databases/(default)/documents/books/${row.id}`, fields: { description: { stringValue: 'old description' }, totalCopies: { integerValue: '7' }, availableCopies: { integerValue: '5' }, shelfLocation: { stringValue: 'CS-A1' } } } }
      : { missing: `projects/demo-project/databases/(default)/documents/books/${row.id}` })).join('\n') };
  }
  return { ok: true };
};
const plan = await updateDescriptions(sample, { project: 'demo-project', idToken: 'token', fetchImpl: mockFetch });
assert.equal(plan.planned, 1);
assert.equal(plan.missing, 1);
assert.equal(requests.filter((request) => request.url.endsWith(':commit')).length, 0);
const applied = await updateDescriptions(sample, { project: 'demo-project', idToken: 'token', fetchImpl: mockFetch, apply: true });
assert.equal(applied.updated, 1);
const commit = requests.find((request) => request.url.endsWith(':commit'));
assert.equal(commit.body.writes.length, 1);
const write = commit.body.writes[0];
assert.equal(write.update.fields.description.stringValue, sample[0].description);
assert.deepEqual(write.updateMask.fieldPaths, ['description']);
assert.deepEqual(write.currentDocument, { exists: true });
assert.deepEqual(write.updateTransforms, [{ fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' }]);
assert.deepEqual(Object.keys(write.update.fields), ['description']);
assert.match(write.update.name, /^projects\/demo-project\/databases\/\(default\)\/documents\/books\//);
assert(requests.every(({ options }) => options.signal instanceof AbortSignal));

await assert.rejects(
  updateDescriptions(sample.slice(0, 1), {
    project: 'demo-project', idToken: 'token',
    fetchImpl: async () => ({ ok: true, text: async () => "{'found': {'fields': {'description': 'secret-token'}}}" }),
  }),
  (error) => error.message.includes('Firestore batchGet JSON parsing failed') && !error.message.includes('secret-token'),
);
await assert.rejects(
  updateDescriptions(sample.slice(0, 1), {
    project: 'demo-project', idToken: 'token',
    fetchImpl: async () => ({ ok: false, status: 502, headers: { get: () => 'text/html' }, text: async () => 'credential-bearing proxy body' }),
  }),
  (error) => error.message.includes('HTTP 502') && error.message.includes('text/html') && !error.message.includes('credential-bearing'),
);
await assert.rejects(
  updateDescriptions(sample.slice(0, 1), {
    project: 'demo-project', idToken: 'token',
    fetchImpl: async () => { throw Object.assign(new Error('secret-token should not leak'), { name: 'TimeoutError' }); },
  }),
  (error) => error.message.includes('timed out') && !error.message.includes('secret-token'),
);
console.log('Catalog description updater tests passed.');
