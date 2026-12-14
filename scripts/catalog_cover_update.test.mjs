import test from 'node:test';
import assert from 'node:assert/strict';
import {
  coverCandidates, validateExistingBook, buildCoverWrites, createPlan,
} from './catalog_cover_update.mjs';

const book = {
  id: 'book-1', title: 'Example Book', author: 'A. Author', isbn: '9780306406157',
  coverUrl: null, openLibraryWorkId: 'OL123W', openLibraryEditionId: 'OL456M',
};
const candidate = {
  title: book.title, author: book.author, isbn: book.isbn,
  openLibraryWorkId: book.openLibraryWorkId, openLibraryEditionId: book.openLibraryEditionId,
  coverId: 654321, coverUrl: 'https://covers.openlibrary.org/b/id/654321-M.jpg?default=false',
  evidence: 'catalog ISBN matched the returned edition and linked work',
};
const cache = {
  covers: { [candidate.coverUrl]: { status: 'valid', checkedAt: '2026-12-12T00:00:00Z' } },
  recovery: { [book.id]: { status: 'candidate', checkedAt: '2026-12-12T00:00:00Z', candidates: [candidate] } },
};

test('only verified, exact-ISBN recovery candidates are eligible', () => {
  assert.equal(coverCandidates(cache, [book]).length, 1);
  assert.equal(coverCandidates({ ...cache, covers: {} }, [book]).length, 0);
  assert.equal(coverCandidates({ ...cache, recovery: {} }, [book]).length, 0);
});

test('remote book validation refuses mismatched metadata or replacement covers', () => {
  assert.equal(validateExistingBook({ book, candidate }, {
    title: book.title, author: book.author, isbn: book.isbn,
    openLibraryWorkId: book.openLibraryWorkId, openLibraryEditionId: book.openLibraryEditionId,
  }), null);
  assert.match(validateExistingBook({ book, candidate }, { title: 'Different', author: book.author, isbn: book.isbn }), /title or author/);
  assert.match(validateExistingBook({ book, candidate }, { title: book.title, author: book.author, isbn: book.isbn, coverUrl: 'https://old.example/cover.jpg' }), /different cover/);
});

test('cover writes mask only coverUrl and set server-managed updatedAt', () => {
  const [write] = buildCoverWrites('demo-project', [{ id: book.id, candidate }]);
  assert.deepEqual(write.updateMask, { fieldPaths: ['coverUrl'] });
  assert.deepEqual(write.update.fields, { coverUrl: { stringValue: candidate.coverUrl } });
  assert.deepEqual(write.updateTransforms, [{ fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' }]);
  assert.deepEqual(Object.keys(write.update.fields), ['coverUrl']);
  assert.deepEqual(write.currentDocument, { exists: true });
});

test('read-only plan validates a current Firestore document without committing', async () => {
  let request;
  const plan = await createPlan('demo-project', 'token', [{ id: book.id, book, candidate }], async (url, options) => {
    request = { url, options };
    return {
      ok: true,
      text: async () => JSON.stringify([{
        found: { name: 'projects/demo-project/databases/(default)/documents/books/book-1', fields: {
          title: { stringValue: book.title }, author: { stringValue: book.author },
          isbn: { stringValue: book.isbn }, openLibraryWorkId: { stringValue: book.openLibraryWorkId },
          openLibraryEditionId: { stringValue: book.openLibraryEditionId },
        } },
      }]),
    };
  });
  assert.equal(plan[0].skipReason, null);
  assert.match(request.url, /:batchGet$/);
  assert.deepEqual(JSON.parse(request.options.body).mask.fieldPaths, [
    'title', 'author', 'isbn', 'coverUrl', 'openLibraryWorkId', 'openLibraryEditionId',
  ]);
  assert.equal(request.options.method, 'POST');
});
