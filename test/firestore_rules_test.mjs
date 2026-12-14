import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  increment,
  limit,
  orderBy,
  query,
  runTransaction,
  serverTimestamp,
  setDoc,
  startAfter,
  Timestamp,
  updateDoc,
  where,
} from 'firebase/firestore';

const projectId = 'demo-smart-library';
const rules = await readFile(new URL('../firestore.rules', import.meta.url), 'utf8');
const env = await initializeTestEnvironment({
  projectId,
  firestore: { host: '127.0.0.1', port: 8080, rules },
});
const tests = [];
const test = (name, run) => tests.push({ name, run });
const now = () => Timestamp.fromDate(new Date());
const email = (uid) => `${uid}@university.example`;
const profile = (uid, role = 'student') => ({
  uid,
  name: role === 'admin' ? 'Library Admin' : `Student ${uid}`,
  email: email(uid),
  registrationNumber: `REG-${uid}`,
  department: 'Computer Science',
  role,
  isActive: true,
  createdAt: now(),
});

test('administrator student listing supports status and department filters with name sorting and pagination', async () => {
  await seed({ students: [] });
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    const rows = [
      ['s-a', 'Computer Science', true],
      ['s-b', 'Computer Science', true],
      ['s-c', 'Computer Science', false],
      ['s-d', 'Mathematics', true],
      ['s-e', 'Mathematics', false],
    ];
    for (const [uid, department, isActive] of rows) {
      await setDoc(doc(db, `users/${uid}`), {
        ...profile(uid), department, isActive,
      });
    }
  });

  const db = adminDb();
  const students = collection(db, 'users');
  const activeComputerScience = query(
    students,
    where('role', '==', 'student'),
    where('isActive', '==', true),
    where('department', '==', 'Computer Science'),
    orderBy('name'),
  );
  const first = await getDocs(query(activeComputerScience, limit(1)));
  assert.equal(first.size, 1);
  assert.equal(first.docs[0].id, 's-a');
  const second = await getDocs(query(activeComputerScience, startAfter(first.docs[0]), limit(1)));
  assert.deepEqual(second.docs.map((item) => item.id), ['s-b']);

  const inactive = await getDocs(query(
    students,
    where('role', '==', 'student'),
    where('isActive', '==', false),
    where('department', '==', 'Computer Science'),
    orderBy('name'),
  ));
  assert.deepEqual(inactive.docs.map((item) => item.id), ['s-c']);

  const allStatuses = await getDocs(query(
    students,
    where('role', '==', 'student'),
    where('department', '==', 'Mathematics'),
    orderBy('name'),
  ));
  assert.deepEqual(allStatuses.docs.map((item) => item.id), ['s-d', 's-e']);
});
const bookData = (id, copies = 2, active = true) => ({
  id,
  title: `Book ${id}`,
  author: `Author ${id}`,
  isbn: '',
  category: 'Computer Science',
  description: '',
  publisher: '',
  publicationYear: null,
  shelfLocation: '',
  totalCopies: copies,
  availableCopies: copies,
  isActive: active,
  createdAt: now(),
  updatedAt: now(),
});
const requestData = (id, uid, book) => ({
  id,
  studentId: uid,
  studentName: profile(uid).name,
  studentEmail: email(uid),
  bookId: book.id,
  bookTitle: book.title,
  bookAuthor: book.author,
  coverUrl: null,
  status: 'pending',
  createdAt: serverTimestamp(),
  processedAt: null,
  processedBy: null,
  rejectionReason: null,
});
const loanData = (request, dueAt = Timestamp.fromDate(new Date(Date.now() + 14 * 86400000)), finePolicy = {}) => ({
  id: request.id,
  requestId: request.id,
  studentId: request.studentId,
  studentName: request.studentName,
  bookId: request.bookId,
  bookTitle: request.bookTitle,
  bookAuthor: request.bookAuthor,
  coverUrl: null,
  status: 'active',
  issuedAt: serverTimestamp(),
  dueAt,
  returnedAt: null,
  returnedBy: null,
  approvedExtensions: 0,
  lastExtensionRequestId: null,
  finePerDay: finePolicy.finePerDay ?? 10,
  fineCurrency: finePolicy.fineCurrency ?? 'PKR',
  fineGraceDays: finePolicy.fineGraceDays ?? 0,
  finesEnabled: finePolicy.finesEnabled ?? true,
});
const studentDb = (uid = 's1') => env.authenticatedContext(uid, { email: email(uid) }).firestore();
const adminDb = () => env.authenticatedContext('admin', { email: email('admin') }).firestore();
const refs = (db, uid, bookId, requestId) => ({
  request: doc(db, 'issue_requests', requestId),
  book: doc(db, 'books', bookId),
  loan: doc(db, 'issued_books', requestId),
  lock: doc(db, 'borrow_locks', `${uid}__${bookId}`),
  account: doc(db, 'loan_accounts', uid),
});
async function seed({ students = ['s1'], books = [bookData('b1')], maxLoans = 3, maxReservations = 3, extensionSettings = {}, fineSettings = {} } = {}) {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'users/admin'), profile('admin', 'admin'));
    for (const uid of students) await setDoc(doc(db, `users/${uid}`), profile(uid));
    for (const book of books) await setDoc(doc(db, `books/${book.id}`), book);
    await setDoc(doc(db, 'settings/library'), {
      maxActiveLoans: maxLoans,
      loanDurationDays: 14,
      adminApprovalRequired: true,
      maxActiveReservations: maxReservations,
      reservationClaimHours: 24,
      extensionDurationDays: 7,
      maxExtensionsPerLoan: 1,
      allowOverdueExtensions: false,
      blockExtensionWhenReserved: true,
      finePerDay: 10,
      fineCurrency: 'PKR',
      fineGraceDays: 0,
      finesEnabled: true,
      blockBorrowingWithUnpaidFines: false,
      ...extensionSettings,
      ...fineSettings,
      updatedAt: now(),
    });
  });
}
async function createRequest(uid, bookId, requestId = `${uid}-${bookId}-${Math.random().toString(36).slice(2, 8)}`) {
  const db = studentDb(uid);
  const bookRef = doc(db, `books/${bookId}`);
  const lockRef = doc(db, `borrow_locks/${uid}__${bookId}`);
  const reqRef = doc(db, `issue_requests/${requestId}`);
  await runTransaction(db, async (tx) => {
    const [book, lock] = await Promise.all([tx.get(bookRef), tx.get(lockRef)]);
    if (!book.exists() || !book.data().isActive || book.data().availableCopies < 1 || lock.exists()) {
      throw new Error('unavailable or already locked');
    }
    const b = book.data();
    tx.set(reqRef, {
      ...requestData(requestId, uid, b),
      coverUrl: b.coverUrl ?? null,
    });
    tx.set(lockRef, {
      studentId: uid,
      bookId,
      requestId,
      status: 'pending',
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
  });
  return requestId;
}
async function approve(requestId, uid, bookId, { dueAt } = {}) {
  const db = adminDb();
  const r = refs(db, uid, bookId, requestId);
  const snap = await getDoc(r.request);
  const request = snap.data();
  const policy = (await getDoc(doc(db, 'settings/library'))).data() ?? {};
  await runTransaction(db, async (tx) => {
    let reservation;
    let queue;
    let reservationAccount;
    if (request.reservationId) {
      const [reservationSnap, queueSnap, entrySnap, reservationLockSnap, reservationAccountSnap] = await Promise.all([
        tx.get(doc(db, `reservations/${request.reservationId}`)),
        tx.get(doc(db, `reservation_queues/${bookId}`)),
        tx.get(doc(db, `reservation_queue_entries/${request.reservationId}`)),
        tx.get(doc(db, `reservation_locks/${uid}__${bookId}`)),
        tx.get(doc(db, `reservation_accounts/${uid}`)),
      ]);
      reservation = reservationSnap.data();
      queue = queueSnap.data();
      assert.equal(reservation.status, 'claimed');
      assert.equal(entrySnap.data().status, 'claimed');
      assert.equal(reservationLockSnap.exists(), true);
      reservationAccount = reservationAccountSnap.data();
    }
    tx.set(r.loan, loanData(request, dueAt, policy));
    tx.update(r.lock, {
      studentId: uid,
      bookId,
      requestId,
      loanId: requestId,
      status: 'active',
      updatedAt: serverTimestamp(),
    });
    tx.update(r.book, {
      availableCopies: increment(-1),
      updatedAt: serverTimestamp(),
      lastBorrowRequestId: requestId,
      lastBorrowLoanId: requestId,
    });
    if (request.reservationId) {
      tx.update(doc(db, `reservation_queue_entries/${request.reservationId}`), { status: 'consumed', updatedAt: serverTimestamp() });
      tx.update(doc(db, `reservation_queues/${bookId}`), { heldCount: increment(-1), eventReservationId: request.reservationId, eventKind: 'consume_hold', updatedAt: serverTimestamp() });
      tx.delete(doc(db, `reservation_locks/${uid}__${bookId}`));
      tx.set(doc(db, `reservation_accounts/${uid}`), { activeReservations: increment(-1), lastReservationId: request.reservationId, updatedAt: serverTimestamp() }, { merge: true });
    }
    tx.set(r.account, {
      studentId: uid,
      activeLoans: increment(1),
      lastLoanId: requestId,
      updatedAt: serverTimestamp(),
    }, { merge: true });
    tx.update(r.request, {
      status: 'approved',
      processedAt: serverTimestamp(),
      processedBy: 'admin',
      rejectionReason: null,
      issuedBookId: requestId,
    });
  });
}
async function reject(requestId, uid, bookId) {
  const db = adminDb();
  const r = refs(db, uid, bookId, requestId);
  const requestSnap = await getDoc(r.request);
  const reservationId = requestSnap.data().reservationId;
  await runTransaction(db, async (tx) => {
    if (reservationId) {
      await Promise.all([
        tx.get(doc(db, `reservations/${reservationId}`)), tx.get(doc(db, `reservation_queues/${bookId}`)),
        tx.get(doc(db, `reservation_queue_entries/${reservationId}`)), tx.get(doc(db, `reservation_locks/${uid}__${bookId}`)),
        tx.get(doc(db, `reservation_accounts/${uid}`)),
      ]);
    }
    tx.delete(r.lock);
    if (reservationId) {
      tx.update(doc(db, `reservations/${reservationId}`), { status: 'cancelled', cancelledAt: serverTimestamp(), claimDeadline: null, updatedAt: serverTimestamp() });
      tx.update(doc(db, `reservation_queue_entries/${reservationId}`), { status: 'cancelled', updatedAt: serverTimestamp() });
      tx.update(doc(db, `reservation_queues/${bookId}`), { heldCount: increment(-1), eventReservationId: reservationId, eventKind: 'release_hold', updatedAt: serverTimestamp() });
      tx.delete(doc(db, `reservation_locks/${uid}__${bookId}`));
      tx.set(doc(db, `reservation_accounts/${uid}`), { activeReservations: increment(-1), lastReservationId: reservationId, updatedAt: serverTimestamp() }, { merge: true });
    }
    tx.update(r.request, {
      status: 'rejected',
      processedAt: serverTimestamp(),
      processedBy: 'admin',
      rejectionReason: null,
    });
  });
}
async function cancel(requestId, uid, bookId) {
  const db = studentDb(uid);
  const r = refs(db, uid, bookId, requestId);
  await runTransaction(db, async (tx) => {
    tx.delete(r.lock);
    tx.update(r.request, { status: 'cancelled', processedAt: serverTimestamp() });
  });
}
async function returnLoan(requestId) {
  const db = adminDb();
  const loanRef = doc(db, `issued_books/${requestId}`);
  await runTransaction(db, async (tx) => {
    const loanSnap = await tx.get(loanRef);
    const loan = loanSnap.data();
    tx.update(loanRef, {
      status: 'returned',
      returnedAt: serverTimestamp(),
      returnedBy: 'admin',
      finePolicyEvaluatedAt: serverTimestamp(),
    });
    tx.update(doc(db, `books/${loan.bookId}`), {
      availableCopies: increment(1),
      updatedAt: serverTimestamp(),
      lastReturnLoanId: requestId,
    });
    tx.set(doc(db, `loan_accounts/${loan.studentId}`), {
      studentId: loan.studentId,
      activeLoans: increment(-1),
      lastLoanId: requestId,
      updatedAt: serverTimestamp(),
    }, { merge: true });
    tx.delete(doc(db, `borrow_locks/${loan.studentId}__${loan.bookId}`));
  });
  const loan = (await getDoc(doc(db, `issued_books/${requestId}`))).data();
  const fine = await getDoc(doc(db, `fines/${requestId}`));
  const assessedElapsed = loan.returnedAt.toMillis() - loan.dueAt.toMillis() - (loan.fineGraceDays ?? 0) * 86400000;
  const assessedDays = (loan.finesEnabled ?? true) && (loan.finePerDay ?? 10) > 0 && assessedElapsed > 0 ? Math.ceil(assessedElapsed / 86400000) : 0;
  const assessedAmount = assessedDays * (loan.finePerDay ?? 10);
  if (!fine.exists() && assessedAmount > 0) {
    await setDoc(doc(db, `fines/${requestId}`), {
      id: requestId, loanId: requestId, studentId: loan.studentId,
      studentName: loan.studentName, bookId: loan.bookId,
      bookTitle: loan.bookTitle, effectiveDueAt: loan.dueAt,
      returnedAt: loan.returnedAt, chargeableOverdueDays: assessedDays,
      dailyFineRate: loan.finePerDay ?? 10, amount: assessedAmount,
      currency: loan.fineCurrency ?? 'PKR', status: 'unpaid',
      assessedAt: loan.returnedAt, paidAt: null, paidBy: null,
      paymentReference: null,
    });
  }
  if (assessedAmount > 0) {
    const id = `fine_${requestId}_assessed`;
    await setDoc(doc(db, `notifications/${id}`), {
      id, studentId: loan.studentId, type: 'fine_assessed',
      title: 'Overdue fine assessed', body: 'A finalized fine was assessed.',
      isRead: false, createdAt: serverTimestamp(), eventId: requestId,
    });
  }
}
async function payFine(fineId, reference = null) {
  const db = adminDb();
  const fineRef = doc(db, `fines/${fineId}`);
  await runTransaction(db, async (tx) => {
    const fineSnap = await tx.get(fineRef);
    const fine = fineSnap.data();
    assert.equal(fine.status, 'unpaid');
    tx.update(fineRef, {
      status: 'paid', paidAt: serverTimestamp(), paidBy: 'admin',
      paymentReference: reference,
    });
    const id = `fine_${fineId}_paid`;
    tx.set(doc(db, `notifications/${id}`), {
      id, studentId: fine.studentId, type: 'fine_paid',
      title: 'Fine payment recorded', body: 'Payment recorded.',
      isRead: false, createdAt: serverTimestamp(), eventId: fineId,
    });
  });
}
async function reserveBook(uid, bookId, reservationId) {
  const db = studentDb(uid);
  const reservationRef = doc(db, `reservations/${reservationId}`);
  const entryRef = doc(db, `reservation_queue_entries/${reservationId}`);
  const queueRef = doc(db, `reservation_queues/${bookId}`);
  const lockRef = doc(db, `reservation_locks/${uid}__${bookId}`);
  await runTransaction(db, async (tx) => {
    const bookRef = doc(db, `books/${bookId}`);
    const accountRef = doc(db, `reservation_accounts/${uid}`);
    const borrowLockRef = doc(db, `borrow_locks/${uid}__${bookId}`);
    const [bookSnap, queueSnap, accountSnap, lockSnap, borrowLockSnap] = await Promise.all([
      tx.get(bookRef), tx.get(queueRef), tx.get(accountRef), tx.get(lockRef), tx.get(borrowLockRef),
    ]);
    const queue = queueSnap.data() ?? {};
    const tailId = queue.tailReservationId;
    const tailRef = tailId ? doc(db, `reservation_queue_entries/${tailId}`) : null;
    const tailSnap = tailRef ? await tx.get(tailRef) : null;
    const book = bookSnap.data();
    assert.equal(book.isActive, true);
    assert.ok(book.availableCopies <= (queue.heldCount ?? 0));
    const order = (queue.lastOrder ?? 0) + 1;
    tx.set(reservationRef, {
      id: reservationId, studentId: uid, studentName: profile(uid).name,
      studentEmail: email(uid), bookId, bookTitle: book.title,
      bookAuthor: book.author, coverUrl: book.coverUrl ?? null,
      status: 'waiting', queueOrder: order, reservedAt: serverTimestamp(),
      availableAt: null, claimDeadline: null, cancelledAt: null,
      linkedRequestId: null, updatedAt: serverTimestamp(),
    });
    tx.set(entryRef, {
      reservationId, bookId, queueOrder: order, status: 'waiting',
      nextReservationId: null, createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
    });
    if (tailRef) tx.update(tailRef, { nextReservationId: reservationId, updatedAt: serverTimestamp() });
    tx.set(queueRef, {
      bookId, headReservationId: queue.headReservationId ?? reservationId,
      tailReservationId: reservationId, eventReservationId: reservationId, eventKind: 'append',
      lastOrder: order, waitingCount: (queue.waitingCount ?? 0) + 1,
      heldCount: queue.heldCount ?? 0, updatedAt: serverTimestamp(),
    }, { merge: true });
    tx.set(lockRef, { studentId: uid, bookId, reservationId, status: 'active', createdAt: serverTimestamp(), updatedAt: serverTimestamp() });
    tx.set(accountRef, { studentId: uid, activeReservations: increment(1), lastReservationId: reservationId, updatedAt: serverTimestamp() }, { merge: true });
  });
}
async function cancelWaitingByAdmin(uid, bookId, reservationId) {
  const db = adminDb();
  await runTransaction(db, async (tx) => {
    const reservationRef = doc(db, `reservations/${reservationId}`);
    const queueRef = doc(db, `reservation_queues/${bookId}`);
    const entryRef = doc(db, `reservation_queue_entries/${reservationId}`);
    const lockRef = doc(db, `reservation_locks/${uid}__${bookId}`);
    const accountRef = doc(db, `reservation_accounts/${uid}`);
    await Promise.all([tx.get(reservationRef), tx.get(queueRef), tx.get(entryRef), tx.get(lockRef), tx.get(accountRef)]);
    tx.update(reservationRef, { status: 'cancelled', cancelledAt: serverTimestamp(), updatedAt: serverTimestamp() });
    tx.update(queueRef, { waitingCount: increment(-1), eventReservationId: reservationId, eventKind: 'cancel_waiting', updatedAt: serverTimestamp() });
    tx.update(entryRef, { status: 'cancelled', updatedAt: serverTimestamp() });
    tx.delete(lockRef);
    tx.set(accountRef, { activeReservations: increment(-1), lastReservationId: reservationId, updatedAt: serverTimestamp() }, { merge: true });
  });
}
async function allocateNext(bookId) {
  const db = adminDb();
  await runTransaction(db, async (tx) => {
    const queueRef = doc(db, `reservation_queues/${bookId}`);
    const queueSnap = await tx.get(queueRef);
    const queue = queueSnap.data();
    const headId = queue?.headReservationId;
    if (!headId) return;
    const entryRef = doc(db, `reservation_queue_entries/${headId}`);
    const entrySnap = await tx.get(entryRef);
    const entry = entrySnap.data();
    const nextId = entry.nextReservationId ?? null;
    if (entry.status !== 'waiting') {
      tx.update(queueRef, { headReservationId: nextId, ...(nextId == null ? { tailReservationId: null } : {}), eventReservationId: headId, eventKind: 'advance_skip', updatedAt: serverTimestamp() });
      return;
    }
    const bookSnap = await tx.get(doc(db, `books/${bookId}`));
    const reservationRef = doc(db, `reservations/${headId}`);
    const reservationSnap = await tx.get(reservationRef);
    const settingsSnap = await tx.get(doc(db, 'settings/library'));
    assert.ok(bookSnap.data().availableCopies > queue.heldCount);
    const reservation = reservationSnap.data();
    const deadline = Timestamp.fromDate(new Date(Date.now() + (settingsSnap.data().reservationClaimHours ?? 24) * 3600000));
    tx.update(reservationRef, { status: 'ready', availableAt: serverTimestamp(), claimDeadline: deadline, updatedAt: serverTimestamp() });
    tx.update(entryRef, { status: 'ready', updatedAt: serverTimestamp() });
    tx.update(queueRef, { headReservationId: nextId, ...(nextId == null ? { tailReservationId: null } : {}), waitingCount: increment(-1), heldCount: increment(1), eventReservationId: headId, eventKind: 'allocate', updatedAt: serverTimestamp() });
    const notificationId = `reservation_${headId}_ready`;
    tx.set(doc(db, `notifications/${notificationId}`), {
      id: notificationId, studentId: reservation.studentId, type: 'reservation_ready',
      title: 'Book ready to claim', body: `“${reservation.bookTitle}” is available.`,
      isRead: false, createdAt: serverTimestamp(), eventId: headId,
    });
  });
}
async function claimReservation(uid, bookId, reservationId, requestId) {
  const db = studentDb(uid);
  const reservationRef = doc(db, `reservations/${reservationId}`);
  const entryRef = doc(db, `reservation_queue_entries/${reservationId}`);
  const lockRef = doc(db, `borrow_locks/${uid}__${bookId}`);
  const reservationLockRef = doc(db, `reservation_locks/${uid}__${bookId}`);
  const requestRef = doc(db, `issue_requests/${requestId}`);
  await runTransaction(db, async (tx) => {
    const [reservationSnap, bookSnap, borrowLockSnap, reservationLockSnap] = await Promise.all([
      tx.get(reservationRef), tx.get(doc(db, `books/${bookId}`)), tx.get(lockRef), tx.get(reservationLockRef),
    ]);
    const reservation = reservationSnap.data();
    assert.equal(reservation.status, 'ready');
    assert.equal(bookSnap.data().isActive, true);
    assert.equal(borrowLockSnap.exists(), false);
    assert.equal(reservationLockSnap.data().reservationId, reservationId);
    tx.update(reservationRef, { status: 'claimed', linkedRequestId: requestId, claimedAt: serverTimestamp(), updatedAt: serverTimestamp() });
    tx.update(entryRef, { status: 'claimed', updatedAt: serverTimestamp() });
    tx.update(reservationLockRef, { requestId, status: 'claimed', updatedAt: serverTimestamp() });
    tx.set(lockRef, { studentId: uid, bookId, requestId, reservationId, status: 'pending', createdAt: serverTimestamp(), updatedAt: serverTimestamp() });
    tx.set(requestRef, {
      id: requestId, studentId: uid, studentName: profile(uid).name, studentEmail: email(uid),
      bookId, bookTitle: reservation.bookTitle, bookAuthor: reservation.bookAuthor,
      coverUrl: reservation.coverUrl, status: 'pending', createdAt: serverTimestamp(),
      processedAt: null, processedBy: null, rejectionReason: null, reservationId,
    });
  });
}
async function createExtension(uid, loanId, bookId, requestId, reason = null) {
  const db = studentDb(uid);
  const reqRef = doc(db, `extension_requests/${requestId}`);
  const lockRef = doc(db, `extension_locks/${loanId}`);
  await runTransaction(db, async (tx) => {
    const [loanSnap, lockSnap, queueSnap, settingsSnap] = await Promise.all([
      tx.get(doc(db, `issued_books/${loanId}`)), tx.get(lockRef),
      tx.get(doc(db, `reservation_queues/${bookId}`)), tx.get(doc(db, 'settings/library')),
    ]);
    const loan = loanSnap.data();
    const settings = settingsSnap.data();
    assert.equal(loan.status, 'active');
    tx.set(reqRef, {
      id: requestId, loanId, studentId: uid, studentName: profile(uid).name,
      bookId: loan.bookId, bookTitle: loan.bookTitle, currentDueAt: loan.dueAt,
      durationDays: settings.extensionDurationDays ?? 7, reason, status: 'pending',
      requestedAt: serverTimestamp(), processedAt: null, processedBy: null,
      approvedDueAt: null, rejectionReason: null,
    });
    tx.set(lockRef, { loanId, requestId, studentId: uid, createdAt: serverTimestamp() });
  });
}
async function decideExtension(requestId, loanId, bookId, uid, { approve = true, reason = null } = {}) {
  const db = adminDb();
  const reqRef = doc(db, `extension_requests/${requestId}`);
  const loanRef = doc(db, `issued_books/${loanId}`);
  const lockRef = doc(db, `extension_locks/${loanId}`);
  const queueRef = doc(db, `reservation_queues/${bookId}`);
  await runTransaction(db, async (tx) => {
    const [reqSnap, loanSnap, lockSnap, queueSnap, settingsSnap] = await Promise.all([
      tx.get(reqRef), tx.get(loanRef), tx.get(lockRef), tx.get(queueRef), tx.get(doc(db, 'settings/library')),
    ]);
    const req = reqSnap.data();
    const loan = loanSnap.data();
    const settings = settingsSnap.data();
    assert.equal(req.status, 'pending');
    assert.equal(loan.status, 'active');
    assert.ok(lockSnap.exists());
    assert.equal(loan.dueAt.toMillis(), req.currentDueAt.toMillis());
    if (approve) {
      const days = settings.extensionDurationDays ?? 7;
      const newDue = Timestamp.fromMillis(loan.dueAt.toMillis() + days * 86400000);
      tx.update(loanRef, { dueAt: newDue, approvedExtensions: (loan.approvedExtensions ?? 0) + 1, lastExtensionRequestId: requestId });
      tx.update(reqRef, { status: 'approved', processedAt: serverTimestamp(), processedBy: 'admin', approvedDueAt: newDue, rejectionReason: null });
      const id = `${requestId}_extension_approved`;
      tx.set(doc(db, `notifications/${id}`), { id, studentId: uid, type: 'extension_approved', title: 'Loan extension approved', body: 'The due date was extended.', isRead: false, createdAt: serverTimestamp(), eventId: requestId });
    } else {
      tx.update(reqRef, { status: 'rejected', processedAt: serverTimestamp(), processedBy: 'admin', rejectionReason: reason });
      const id = `${requestId}_extension_rejected`;
      tx.set(doc(db, `notifications/${id}`), { id, studentId: uid, type: 'extension_rejected', title: 'Extension request declined', body: reason ?? 'Request declined.', isRead: false, createdAt: serverTimestamp(), eventId: requestId });
    }
    tx.delete(lockRef);
  });
}
async function seedActiveLoan({ uid = 's1', bookId = 'b1', loanId = 'seed-loan', overdue = false, dueAt, finePolicy = {} } = {}) {
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await updateDoc(doc(db, `books/${bookId}`), { availableCopies: 0, lastBorrowRequestId: loanId, lastBorrowLoanId: loanId });
    await setDoc(doc(db, `issued_books/${loanId}`), {
      id: loanId, requestId: loanId, studentId: uid, studentName: profile(uid).name,
      bookId, bookTitle: `Book ${bookId}`, bookAuthor: `Author ${bookId}`, coverUrl: null,
      status: 'active', issuedAt: now(), dueAt: dueAt ?? Timestamp.fromDate(new Date(Date.now() + (overdue ? -86400000 : 7 * 86400000))),
      returnedAt: null, returnedBy: null,
      ...finePolicy,
    });
    await setDoc(doc(db, `loan_accounts/${uid}`), { studentId: uid, activeLoans: 1, lastLoanId: loanId, updatedAt: now() });
    await setDoc(doc(db, `borrow_locks/${uid}__${bookId}`), { studentId: uid, bookId, requestId: loanId, loanId, status: 'active', createdAt: now(), updatedAt: now() });
  });
}

// Reuse request creation with no pre-provisioned account or lock.
test('first-time student can read a missing own lock and create a request', async () => {
  await seed();
  const db = studentDb();
  await assertSucceeds(getDoc(doc(db, 'borrow_locks/s1__b1')));
  const id = await createRequest('s1', 'b1', 'request-first');
  assert.equal(id, 'request-first');
  await assertSucceeds(getDoc(doc(db, 'borrow_locks/s1__b1')));
});

test('student cannot read another student lock, request, or loan', async () => {
  await seed({ students: ['s1', 's2'] });
  const id = await createRequest('s2', 'b1', 'request-s2');
  await approve(id, 's2', 'b1');
  const db = studentDb('s1');
  await assertFails(getDoc(doc(db, 'borrow_locks/s2__b1')));
  await assertFails(getDoc(doc(db, `issue_requests/${id}`)));
  await assertFails(getDoc(doc(db, `issued_books/${id}`)));
});

test('only active administrators can change student status and inactive students cannot initiate workflows', async () => {
  await seed({ students: ['s1', 's2', 's3'], books: [bookData('b1'), bookData('b2', 1), bookData('b3')] });
  await seedActiveLoan({ loanId: 'inactive-loan', bookId: 'b1' });
  await seedActiveLoan({ uid: 's3', loanId: 'queue-loan', bookId: 'b2' });
  await reserveBook('s1', 'b2', 'inactive-reservation');
  await reserveBook('s2', 'b2', 'next-reservation');
  const statusFields = { isActive: false, statusUpdatedAt: serverTimestamp(), statusUpdatedBy: 'admin', statusReason: 'Policy review' };
  await assertFails(updateDoc(doc(studentDb('s1'), 'users/s1'), statusFields));
  await assertFails(updateDoc(doc(studentDb('s1'), 'users/s2'), statusFields));
  await assertFails(getDoc(doc(studentDb('s1'), 'users/s2')));
  await assertFails(getDocs(collection(studentDb('s1'), 'users')));
  await assertFails(updateDoc(doc(adminDb(), 'users/admin'), statusFields));
  await assertFails(updateDoc(doc(adminDb(), 'users/s1'), { ...statusFields, role: 'admin' }));
  await assertSucceeds(updateDoc(doc(adminDb(), 'users/s1'), statusFields));
  assert.equal((await getDoc(doc(studentDb('s1'), 'users/s1'))).data().isActive, false);
  await assertFails(createRequest('s1', 'b3', 'inactive-request'));
  await cancelWaitingByAdmin('s1', 'b2', 'inactive-reservation');
  await allocateNext('b2');
  await assertFails(reserveBook('s1', 'b2', 'inactive-reservation-again'));
  await assertFails(createExtension('s1', 'inactive-loan', 'b1', 'inactive-extension'));
  await assertSucceeds(returnLoan('inactive-loan'));
  await assertSucceeds(returnLoan('queue-loan'));
  await allocateNext('b2');
  assert.equal((await getDoc(doc(adminDb(), 'reservations/next-reservation'))).data().status, 'ready');
  const book = await getDoc(doc(adminDb(), 'books/b1'));
  assert.equal(book.data().availableCopies, 1);
  assert.equal((await getDoc(doc(adminDb(), 'reservation_queues/b2'))).data().heldCount, 1);
  await assertSucceeds(updateDoc(doc(adminDb(), 'users/s1'), {
    isActive: true, statusUpdatedAt: serverTimestamp(), statusUpdatedBy: 'admin', statusReason: null,
  }));
  await assertSucceeds(createRequest('s1', 'b1', 'reactivated-request'));
});

test('cancellation removes its lock and allows a later request for the same book', async () => {
  await seed();
  const id = await createRequest('s1', 'b1', 'request-cancel');
  await cancel(id, 's1', 'b1');
  const db = studentDb();
  assert.equal((await getDoc(doc(db, 'borrow_locks/s1__b1'))).exists(), false);
  await createRequest('s1', 'b1', 'request-resubmit');
});

test('administrator rejection removes its lock and allows resubmission', async () => {
  await seed();
  const id = await createRequest('s1', 'b1', 'request-reject');
  await reject(id, 's1', 'b1');
  assert.equal((await getDoc(doc(studentDb(), 'borrow_locks/s1__b1'))).exists(), false);
  await createRequest('s1', 'b1', 'request-after-reject');
});

test('approval creates one loan and decrements inventory and increments account', async () => {
  await seed();
  const id = await createRequest('s1', 'b1', 'request-approve');
  await approve(id, 's1', 'b1');
  const db = adminDb();
  assert.equal((await getDoc(doc(db, 'books/b1'))).data().availableCopies, 1);
  assert.equal((await getDoc(doc(db, 'loan_accounts/s1'))).data().activeLoans, 1);
  assert.equal((await getDoc(doc(db, `issued_books/${id}`))).data().status, 'active');
});

test('first return accepts a catalog book with no previous return marker', async () => {
  await seed();
  const id = await createRequest('s1', 'b1', 'request-first-return');
  await approve(id, 's1', 'b1');
  const db = adminDb();
  const bookRef = doc(db, 'books/b1');
  assert.equal('lastReturnLoanId' in (await getDoc(bookRef)).data(), false);

  await returnLoan(id);

  const book = (await getDoc(bookRef)).data();
  assert.equal(book.availableCopies, 2);
  assert.equal(book.lastReturnLoanId, id);
  assert.equal((await getDoc(doc(db, `issued_books/${id}`))).data().status, 'returned');
  assert.equal((await getDoc(doc(db, 'loan_accounts/s1'))).data().activeLoans, 0);
  assert.equal((await getDoc(doc(db, 'borrow_locks/s1__b1'))).exists(), false);
});

test('return of an archived book restores inventory and permits borrowing again', async () => {
  await seed();
  const id = await createRequest('s1', 'b1', 'request-archive-return');
  await approve(id, 's1', 'b1');
  await env.withSecurityRulesDisabled(async (context) => {
    await updateDoc(doc(context.firestore(), 'books/b1'), { isActive: false });
  });
  await returnLoan(id);
  const db = adminDb();
  assert.equal((await getDoc(doc(db, 'books/b1'))).data().availableCopies, 2);
  assert.equal((await getDoc(doc(db, `issued_books/${id}`))).data().status, 'returned');
  assert.equal((await getDoc(doc(db, 'loan_accounts/s1'))).data().activeLoans, 0);
  assert.equal((await getDoc(doc(db, `fines/${id}`))).exists(), false);
  await env.withSecurityRulesDisabled(async (context) => {
    await updateDoc(doc(context.firestore(), 'books/b1'), { isActive: true });
  });
  await createRequest('s1', 'b1', 'request-after-return');
});

test('request creation is rejected at the configured active-loan limit', async () => {
  await seed({ maxLoans: 1 });
  const id = await createRequest('s1', 'b1', 'request-limit-seed');
  await approve(id, 's1', 'b1');
  await assertFails(createRequest('s1', 'b2', 'request-over-limit'));
});

test('concurrent approvals for one student cannot exceed the configured limit', async () => {
  await seed({ books: [bookData('b1'), bookData('b2')], maxLoans: 1 });
  const a = await createRequest('s1', 'b1', 'request-race-a');
  const b = await createRequest('s1', 'b2', 'request-race-b');
  const results = await Promise.allSettled([approve(a, 's1', 'b1'), approve(b, 's1', 'b2')]);
  assert.equal(results.filter((r) => r.status === 'fulfilled').length, 1);
  assert.equal((await getDoc(doc(adminDb(), 'loan_accounts/s1'))).data().activeLoans, 1);
});

test('competing approvals for the last copy cannot over-issue inventory', async () => {
  await seed({ students: ['s1', 's2'], books: [bookData('b1', 1)] });
  const a = await createRequest('s1', 'b1', 'request-copy-a');
  const b = await createRequest('s2', 'b1', 'request-copy-b');
  const results = await Promise.allSettled([approve(a, 's1', 'b1'), approve(b, 's2', 'b1')]);
  assert.equal(results.filter((r) => r.status === 'fulfilled').length, 1);
  assert.equal((await getDoc(doc(adminDb(), 'books/b1'))).data().availableCopies, 0);
});

test('rules reject unauthorized approval, cross-student locks, and incomplete approval', async () => {
  await seed({ students: ['s1', 's2'] });
  const id = await createRequest('s1', 'b1', 'request-unauthorized');
  const student = studentDb('s2');
  await assertFails(updateDoc(doc(student, `issue_requests/${id}`), {
    status: 'approved', processedAt: serverTimestamp(), processedBy: 's2', issuedBookId: id,
  }));
  await assertFails(setDoc(doc(student, 'borrow_locks/s2__b1'), {
    studentId: 's1', bookId: 'b1', requestId: id, status: 'pending', createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(doc(adminDb(), `issue_requests/${id}`), {
    status: 'approved', processedAt: serverTimestamp(), processedBy: 'admin', issuedBookId: id,
  }));
});

test('rules reject standalone inventory changes, counter replay, repeated return, and invalid due date', async () => {
  await seed();
  await assertFails(updateDoc(doc(adminDb(), 'books/b1'), {
    availableCopies: 1, updatedAt: serverTimestamp(),
  }));
  const id = await createRequest('s1', 'b1', 'request-replay');
  await approve(id, 's1', 'b1');
  const db = adminDb();
  await assertFails(updateDoc(doc(db, 'loan_accounts/s1'), {
    activeLoans: increment(1), lastLoanId: id, updatedAt: serverTimestamp(),
  }));
  await returnLoan(id);
  await assertFails(returnLoan(id));

  await seed();
  const bad = await createRequest('s1', 'b1', 'request-bad-due');
  await assertFails(approve(bad, 's1', 'b1', { dueAt: Timestamp.fromDate(new Date(Date.now() - 86400000)) }));
  assert.equal((await getDoc(doc(adminDb(), 'books/b1'))).data().availableCopies, 2);
});

test('reservation queue denies duplicates and limits, and preserves cancellation history', async () => {
  await seed({ books: [{ ...bookData('b1', 1), availableCopies: 0 }, { ...bookData('b2', 1), availableCopies: 0 }], maxReservations: 1 });
  await reserveBook('s1', 'b1', 'res-first');
  await assertFails(reserveBook('s1', 'b1', 'res-duplicate'));
  await assertFails(reserveBook('s1', 'b2', 'res-over-limit'));
  const db = studentDb();
  await runTransaction(db, async (tx) => {
    const rRef = doc(db, 'reservations/res-first');
    const qRef = doc(db, 'reservation_queues/b1');
    const eRef = doc(db, 'reservation_queue_entries/res-first');
    const lRef = doc(db, 'reservation_locks/s1__b1');
    const aRef = doc(db, 'reservation_accounts/s1');
    await Promise.all([tx.get(rRef), tx.get(qRef), tx.get(eRef), tx.get(lRef), tx.get(aRef)]);
    tx.update(rRef, { status: 'cancelled', cancelledAt: serverTimestamp(), updatedAt: serverTimestamp() });
    tx.update(qRef, { waitingCount: increment(-1), eventReservationId: 'res-first', eventKind: 'cancel_waiting', updatedAt: serverTimestamp() });
    tx.update(eRef, { status: 'cancelled', updatedAt: serverTimestamp() });
    tx.delete(lRef);
    tx.set(aRef, { activeReservations: increment(-1), lastReservationId: 'res-first', updatedAt: serverTimestamp() }, { merge: true });
  });
  assert.equal((await getDoc(doc(adminDb(), 'reservations/res-first'))).data().status, 'cancelled');
  assert.equal((await getDoc(doc(adminDb(), 'reservation_accounts/s1'))).data().activeReservations, 0);
});

test('reservation creation rejects archived books and a waiting reservation cannot be forged', async () => {
  await seed({ books: [{ ...bookData('b1', 1, false), availableCopies: 0 }] });
  await assertFails(setDoc(doc(studentDb(), 'reservations/res-archived'), {
    id: 'res-archived', studentId: 's1', studentName: profile('s1').name, studentEmail: email('s1'),
    bookId: 'b1', bookTitle: 'Book b1', bookAuthor: 'Author b1', coverUrl: null,
    status: 'waiting', queueOrder: 1, reservedAt: serverTimestamp(), availableAt: null,
    claimDeadline: null, cancelledAt: null, linkedRequestId: null, updatedAt: serverTimestamp(),
  }));
});

test('return allocates one held copy to the oldest reservation and claims require the owner', async () => {
  await seed({ students: ['s1', 's2', 's3'], books: [{ ...bookData('b1', 1), availableCopies: 0 }] });
  await seedActiveLoan({ uid: 's3', bookId: 'b1', loanId: 'loan-s3' });
  await reserveBook('s1', 'b1', 'res-s1');
  await reserveBook('s2', 'b1', 'res-s2');
  await returnLoan('loan-s3');
  await allocateNext('b1');
  const admin = adminDb();
  assert.equal((await getDoc(doc(admin, 'reservations/res-s1'))).data().status, 'ready');
  assert.equal((await getDoc(doc(admin, 'reservations/res-s2'))).data().status, 'waiting');
  assert.equal((await getDoc(doc(admin, 'reservation_queues/b1'))).data().heldCount, 1);
  await claimReservation('s1', 'b1', 'res-s1', 'request-res-s1');
  await assertFails(claimReservation('s2', 'b1', 'res-s1', 'request-res-s1-unauthorized'));
  assert.equal((await getDoc(doc(admin, 'issue_requests/request-res-s1'))).data().reservationId, 'res-s1');
});

test('reservation claim approval consumes its hold once and rejection releases it', async () => {
  await seed({ students: ['s1', 's2', 's3'], books: [{ ...bookData('b1', 2), availableCopies: 0 }] });
  await seedActiveLoan({ uid: 's3', bookId: 'b1', loanId: 'loan-existing' });
  await reserveBook('s1', 'b1', 'res-claim-approve');
  await reserveBook('s2', 'b1', 'res-claim-reject');
  await returnLoan('loan-existing');
  await allocateNext('b1');
  await claimReservation('s1', 'b1', 'res-claim-approve', 'req-claim-approve');
  await approve('req-claim-approve', 's1', 'b1');
  assert.equal((await getDoc(doc(adminDb(), 'reservation_queues/b1'))).data().heldCount, 0);
  assert.equal((await getDoc(doc(adminDb(), 'books/b1'))).data().availableCopies, 0);
  await returnLoan('req-claim-approve');
  await allocateNext('b1');
  await claimReservation('s2', 'b1', 'res-claim-reject', 'req-claim-reject');
  await reject('req-claim-reject', 's2', 'b1');
  assert.equal((await getDoc(doc(adminDb(), 'reservation_queues/b1'))).data().heldCount, 0);
  assert.equal((await getDoc(doc(adminDb(), 'reservations/res-claim-reject'))).data().status, 'cancelled');
});

test('expired reservation claims are denied by request.time while stored status is stale', async () => {
  await seed({ books: [{ ...bookData('b1', 1), availableCopies: 1 }] });
  const past = Timestamp.fromMillis(Date.now() - 60_000);
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'reservation_queues/b1'), { bookId: 'b1', headReservationId: null, tailReservationId: null, eventReservationId: null, eventKind: 'append', lastOrder: 1, waitingCount: 0, heldCount: 1, updatedAt: now() });
    await setDoc(doc(db, 'reservations/res-expired'), { id: 'res-expired', studentId: 's1', studentName: profile('s1').name, studentEmail: email('s1'), bookId: 'b1', bookTitle: 'Book b1', bookAuthor: 'Author b1', coverUrl: null, status: 'ready', queueOrder: 1, reservedAt: now(), availableAt: now(), claimDeadline: past, cancelledAt: null, linkedRequestId: null, updatedAt: now() });
    await setDoc(doc(db, 'reservation_queue_entries/res-expired'), { reservationId: 'res-expired', bookId: 'b1', queueOrder: 1, status: 'ready', nextReservationId: null, createdAt: now(), updatedAt: now() });
    await setDoc(doc(db, 'reservation_locks/s1__b1'), { studentId: 's1', bookId: 'b1', reservationId: 'res-expired', status: 'active', createdAt: now(), updatedAt: now() });
    await setDoc(doc(db, 'reservation_accounts/s1'), { studentId: 's1', activeReservations: 1, lastReservationId: 'res-expired', updatedAt: now() });
  });
  await assertFails(claimReservation('s1', 'b1', 'res-expired', 'req-expired-claim'));
});

test('extension request is unique and approval extends from the existing due date once', async () => {
  await seed();
  const req = await createRequest('s1', 'b1', 'req-for-extension');
  await approve(req, 's1', 'b1');
  const loanId = req;
  const book = (await getDoc(doc(adminDb(), 'issued_books', loanId))).data();
  const oldDue = book.dueAt.toMillis();
  await createExtension('s1', loanId, 'b1', 'ext-approve');
  await assertFails(createExtension('s1', loanId, 'b1', 'ext-duplicate'));
  await decideExtension('ext-approve', loanId, 'b1', 's1');
  const updated = (await getDoc(doc(adminDb(), 'issued_books', loanId))).data();
  assert.equal(updated.dueAt.toMillis(), oldDue + 7 * 86400000);
  assert.equal(updated.approvedExtensions, 1);
  assert.equal((await getDoc(doc(adminDb(), 'books/b1'))).data().availableCopies, 1);
  await assertFails(createExtension('s1', loanId, 'b1', 'ext-over-limit'));
});

test('overdue loans and loans with waiting reservations cannot be extended', async () => {
  await seed({ students: ['s1', 's2'], books: [{ ...bookData('b1', 2), availableCopies: 0 }] });
  await seedActiveLoan({ uid: 's1', bookId: 'b1', loanId: 'loan-overdue', overdue: true });
  await assertFails(createExtension('s1', 'loan-overdue', 'b1', 'ext-overdue'));
  await reserveBook('s2', 'b1', 'res-waiting-extension');
  await env.withSecurityRulesDisabled(async (context) => {
    await updateDoc(doc(context.firestore(), 'issued_books/loan-overdue'), { dueAt: Timestamp.fromMillis(Date.now() + 86400000) });
    await updateDoc(doc(context.firestore(), 'settings/library'), { allowOverdueExtensions: true });
  });
  await assertFails(createExtension('s1', 'loan-overdue', 'b1', 'ext-reserved-book'));
});

test('extension rejection creates a private notification; notification reads are owner-only', async () => {
  await seed({ students: ['s1', 's2'] });
  const req = await createRequest('s1', 'b1', 'req-for-reject-extension');
  await approve(req, 's1', 'b1');
  await createExtension('s1', req, 'b1', 'ext-reject');
  await decideExtension('ext-reject', req, 'b1', 's1', { approve: false, reason: 'Needed for another reader.' });
  const id = 'ext-reject_extension_rejected';
  await assertSucceeds(getDoc(doc(studentDb('s1'), `notifications/${id}`)));
  await assertFails(getDoc(doc(studentDb('s2'), `notifications/${id}`)));
  await assertFails(setDoc(doc(studentDb('s2'), 'notifications/forged'), { id: 'forged', studentId: 's2', type: 'extension_approved', title: 'fake', body: 'fake', isRead: false, createdAt: serverTimestamp(), eventId: 'ext-reject' }));
});

test('emulator workflow covers return, reservation claim, extension and final return', async () => {
  await seed({ students: ['s1', 's2'], books: [bookData('b1', 1)] });

  const firstRequest = await createRequest('s1', 'b1', 'workflow-request-a');
  await approve(firstRequest, 's1', 'b1');
  await reserveBook('s2', 'b1', 'workflow-reservation-b');
  await returnLoan(firstRequest);

  await allocateNext('b1');
  const studentB = studentDb('s2');
  const readyReservation = (await getDoc(doc(studentB, 'reservations/workflow-reservation-b'))).data();
  assert.equal(readyReservation.status, 'ready');
  assert.ok(readyReservation.claimDeadline.toMillis() > Date.now());
  const readyNotification = await getDoc(doc(studentB, 'notifications/reservation_workflow-reservation-b_ready'));
  assert.equal(readyNotification.data().isRead, false);
  assert.equal(readyNotification.data().eventId, 'workflow-reservation-b');
  await assertFails(getDoc(doc(studentDb('s1'), 'notifications/reservation_workflow-reservation-b_ready')));

  await claimReservation('s2', 'b1', 'workflow-reservation-b', 'workflow-request-b');
  assert.equal((await getDoc(doc(studentB, 'reservations/workflow-reservation-b'))).data().linkedRequestId, 'workflow-request-b');
  assert.equal((await getDoc(doc(studentB, 'borrow_locks/s2__b1'))).data().status, 'pending');
  await approve('workflow-request-b', 's2', 'b1');
  const reservation = (await getDoc(doc(studentB, 'reservations/workflow-reservation-b'))).data();
  assert.equal(reservation.status, 'claimed');
  assert.equal((await getDoc(doc(studentB, 'issue_requests/workflow-request-b'))).data().status, 'approved');
  assert.equal((await getDoc(doc(adminDb(), 'reservation_queues/b1'))).data().heldCount, 0);
  assert.equal((await getDoc(doc(adminDb(), 'loan_accounts/s2'))).data().activeLoans, 1);
  assert.equal((await getDoc(doc(studentB, 'borrow_locks/s2__b1'))).data().status, 'active');

  await createExtension('s2', 'workflow-request-b', 'b1', 'workflow-extension-b');
  await decideExtension('workflow-extension-b', 'workflow-request-b', 'b1', 's2');
  const extendedLoan = (await getDoc(doc(adminDb(), 'issued_books/workflow-request-b'))).data();
  assert.equal(extendedLoan.approvedExtensions, 1);
  assert.equal((await getDoc(doc(studentB, 'extension_requests/workflow-extension-b'))).data().status, 'approved');
  const extensionNotification = await getDoc(doc(studentB, 'notifications/workflow-extension-b_extension_approved'));
  assert.equal(extensionNotification.data().isRead, false);
  assert.equal(extensionNotification.data().eventId, 'workflow-extension-b');

  await returnLoan('workflow-request-b');
  const finalDb = adminDb();
  assert.equal((await getDoc(doc(finalDb, 'issued_books/workflow-request-b'))).data().status, 'returned');
  assert.equal((await getDoc(doc(finalDb, 'books/b1'))).data().availableCopies, 1);
  assert.equal((await getDoc(doc(finalDb, 'loan_accounts/s2'))).data().activeLoans, 0);
  assert.equal((await getDoc(doc(finalDb, 'borrow_locks/s2__b1'))).exists(), false);
  assert.equal((await getDoc(doc(finalDb, 'reservation_queues/b1'))).data().heldCount, 0);
});

test('overdue return assesses an immutable fine and payment is private and idempotent', async () => {
  await seed({ students: ['s1', 's2'] });
  await seedActiveLoan({
    uid: 's1', bookId: 'b1', loanId: 'loan-overdue-fine',
    dueAt: Timestamp.fromMillis(Date.now() - 2 * 86400000 - 30 * 60000),
  });
  assert.equal((await getDoc(doc(adminDb(), 'books/b1'))).data().lastReturnLoanId, undefined);
  await returnLoan('loan-overdue-fine');

  const admin = adminDb();
  const fineRef = doc(admin, 'fines/loan-overdue-fine');
  const fine = (await getDoc(fineRef)).data();
  assert.equal(fine.status, 'unpaid');
  assert.equal(fine.chargeableOverdueDays, 3);
  assert.equal(fine.dailyFineRate, 10);
  assert.equal(fine.amount, 30);
  assert.equal(fine.currency, 'PKR');
  assert.equal(fine.returnedAt.toMillis(), fine.assessedAt.toMillis());
  assert.equal((await getDoc(doc(admin, 'books/b1'))).data().availableCopies, 1);
  assert.equal((await getDoc(doc(admin, 'loan_accounts/s1'))).data().activeLoans, 0);
  assert.equal((await getDoc(doc(admin, 'borrow_locks/s1__b1'))).exists(), false);
  assert.equal((await getDoc(doc(studentDb('s1'), 'notifications/fine_loan-overdue-fine_assessed'))).data().type, 'fine_assessed');
  await assertFails(getDoc(doc(studentDb('s2'), 'fines/loan-overdue-fine')));
  await assertFails(setDoc(doc(studentDb('s1'), 'fines/forged'), { ...fine, id: 'forged', loanId: 'forged' }));
  await assertFails(updateDoc(doc(studentDb('s1'), 'fines/loan-overdue-fine'), { status: 'paid' }));
  await assertFails(updateDoc(fineRef, { amount: 1 }));

  const payments = await Promise.allSettled([
    payFine('loan-overdue-fine', 'counter receipt 12'),
    payFine('loan-overdue-fine', 'duplicate receipt'),
  ]);
  assert.equal(payments.filter((result) => result.status === 'fulfilled').length, 1);
  const paid = (await getDoc(fineRef)).data();
  assert.equal(paid.status, 'paid');
  assert.equal(paid.paidBy, 'admin');
  assert.ok(['counter receipt 12', 'duplicate receipt'].includes(paid.paymentReference));
  assert.equal((await getDoc(doc(studentDb('s1'), 'notifications/fine_loan-overdue-fine_paid'))).data().eventId, 'loan-overdue-fine');
  await assertFails(setDoc(doc(studentDb('s2'), 'notifications/forged-fine-payment'), {
    id: 'forged-fine-payment', studentId: 's2', type: 'fine_paid', title: 'paid',
    body: 'forged', isRead: false, createdAt: serverTimestamp(), eventId: 'loan-overdue-fine',
  }));
});

test('loan fine policy is snapshotted and legacy loans use fixed defaults', async () => {
  await seed({ fineSettings: { finePerDay: 25, fineCurrency: 'PKR', fineGraceDays: 2 } });
  await seedActiveLoan({
    uid: 's1', bookId: 'b1', loanId: 'loan-snapshot',
    dueAt: Timestamp.fromMillis(Date.now() - 4 * 86400000 - 30 * 60000),
    finePolicy: { finePerDay: 25, fineCurrency: 'PKR', fineGraceDays: 2, finesEnabled: true },
  });
  await env.withSecurityRulesDisabled(async (context) => {
    await updateDoc(doc(context.firestore(), 'settings/library'), {
      finePerDay: 100, fineCurrency: 'USD', fineGraceDays: 0,
    });
  });
  await returnLoan('loan-snapshot');
  const fine = (await getDoc(doc(adminDb(), 'fines/loan-snapshot'))).data();
  assert.equal(fine.dailyFineRate, 25);
  assert.equal(fine.currency, 'PKR');
  assert.equal(fine.chargeableOverdueDays, 3);
  assert.equal(fine.amount, 75);

  await seed();
  await seedActiveLoan({ uid: 's1', bookId: 'b1', loanId: 'loan-legacy', dueAt: Timestamp.fromMillis(Date.now() - 2 * 86400000 - 30 * 60000) });
  await returnLoan('loan-legacy');
  const legacyFine = (await getDoc(doc(adminDb(), 'fines/loan-legacy'))).data();
  assert.equal(legacyFine.dailyFineRate, 10);
  assert.equal(legacyFine.currency, 'PKR');
  assert.equal(legacyFine.chargeableOverdueDays, 3);
});

try {
  let failures = 0;
  for (const item of tests) {
    try {
      await item.run();
      console.log(`PASS ${item.name}`);
    } catch (error) {
      failures++;
      console.error(`FAIL ${item.name}\n${error.stack ?? error}`);
    }
  }
  if (failures) process.exitCode = 1;
  else console.log(`All ${tests.length} Firestore rules emulator tests passed.`);
} finally {
  await env.cleanup();
}
