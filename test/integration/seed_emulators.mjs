import { readFile } from 'node:fs/promises';
import {
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import { doc, setDoc, Timestamp } from 'firebase/firestore';

const projectId = 'demo-smart-library';
if (process.env.GCLOUD_PROJECT && process.env.GCLOUD_PROJECT !== projectId) {
  throw new Error(`Refusing integration seed for unexpected project ${process.env.GCLOUD_PROJECT}.`);
}

const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST ?? '127.0.0.1:9099';
if (!/^(127\.0\.0\.1|localhost):9099$/.test(authHost)) {
  throw new Error('Refusing to seed Auth unless the local emulator is on port 9099.');
}

const authBase = `http://${authHost}`;
const clearResponse = await fetch(
  `${authBase}/emulator/v1/projects/${projectId}/accounts`,
  { method: 'DELETE', headers: { Authorization: 'Bearer owner' } },
);
if (!clearResponse.ok) {
  throw new Error(`Auth emulator account reset failed (${clearResponse.status}).`);
}

const accounts = [
  { email: 'student.lab@university.test', password: 'LabStudent!234', role: 'student' },
  { email: 'librarian.lab@university.test', password: 'LabAdmin!234', role: 'admin' },
];
const authUsers = new Map();
for (const account of accounts) {
  const response = await fetch(
    `${authBase}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-api-key`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: account.email,
        password: account.password,
        returnSecureToken: true,
      }),
    },
  );
  const payload = await response.json();
  if (!response.ok || typeof payload.localId !== 'string') {
    throw new Error(`Could not seed the Auth emulator account for ${account.role}.`);
  }
  authUsers.set(account.role, { ...account, uid: payload.localId });
}

const environment = await initializeTestEnvironment({
  projectId,
  firestore: {
    host: '127.0.0.1',
    port: 8080,
    rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8'),
  },
});
try {
  await environment.clearFirestore();
  await environment.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    const createdAt = Timestamp.now();
    for (const user of authUsers.values()) {
      await setDoc(doc(db, `users/${user.uid}`), {
        uid: user.uid,
        name: user.role === 'admin' ? 'Lab Librarian' : 'Amina Lab',
        email: user.email,
        registrationNumber: user.role === 'admin' ? 'LIB-LAB-01' : 'STU-LAB-01',
        department: user.role === 'admin' ? 'Library' : 'Computer Science',
        role: user.role,
        isActive: true,
        createdAt,
      });
    }
    await setDoc(doc(db, 'books/lab-system-design'), {
      id: 'lab-system-design',
      title: 'Emulator Verified Systems',
      author: 'A. Test Author',
      isbn: '9780000000002',
      category: 'Computer Science',
      description: 'A deterministic title seeded only into the local emulator.',
      publisher: 'Lab Press',
      publicationYear: 2025,
      shelfLocation: 'LAB-01',
      totalCopies: 1,
      availableCopies: 1,
      isActive: true,
      createdAt,
      updatedAt: createdAt,
    });
    await setDoc(doc(db, 'settings/library'), {
      maxActiveLoans: 3,
      loanDurationDays: 14,
      adminApprovalRequired: true,
      updatedAt: createdAt,
      maxActiveReservations: 3,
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
    });
  });
} finally {
  await environment.cleanup();
}

console.log('Seeded deterministic student, librarian, catalog, and settings fixtures in demo-smart-library emulators.');
