# Borrowing workflow notes

## Collections

- `issue_requests/{requestId}` stores the student and book snapshots, `status` (`pending`, `approved`, `rejected`, or `cancelled`), request and processing timestamps, the administrator ID, optional rejection reason, and issued loan ID. A request ID is reused as its issued loan ID so one request cannot create multiple loans.
- `issued_books/{requestId}` is permanent loan history. It stores student/book IDs and display snapshots, `status` (`active` or `returned`), server issue and return timestamps, due date, return administrator, and the source request ID.
- `settings/library` stores `maxActiveLoans` (default 3), `loanDurationDays` (default 14), `adminApprovalRequired` (fixed true in this phase), and `updatedAt`.
- `borrow_locks/{studentId}__{bookId}` prevents a second pending request or active loan for that student/book pair. It is removed on cancellation, rejection, or return.
- `loan_accounts/{studentId}` is a concurrency control record with `activeLoans`, `lastLoanId`, and `updatedAt`. Approval increments it and return decrements it in the same transaction as the loan and inventory changes.

The existing `users` and `books` collections remain in place. Book transaction marker fields are only used by rules to check the related loan changes atomically.

## Transaction and time behavior

Request creation claims a deterministic student/book lock and creates the request in one transaction; it does not change inventory. First-time students do not need a pre-created lock or loan-account document. Approval creates the loan and updates the request, lock, loan account, and book inventory together. Rules require a pending-to-approved request, a matching pending-to-active lock, a new deterministic loan, a one-copy inventory decrement, and a one-count account increment in the same transaction. Return similarly updates the permanent loan, removes its active lock, decrements the account, and restores inventory atomically. Rules validate the links and reject replays or standalone counter/inventory changes. A returned or cancelled/rejected lock is removed, allowing a later request.

Firestore server timestamps are used for request, issue, processing, return, and update times. Firestore cannot calculate a due date from a server timestamp in a client transaction, so `dueAt` is calculated from the device clock when approval runs. Rules require it to be within five minutes of the configured loan duration from the server issue time. Devices should use automatic date and time; if approval reports clock drift, correct the device clock and retry while the request remains pending. Overdue and due-soon labels are computed on read from `dueAt`, current device time, and loan status. There is no background scheduler.

Queries are bounded to the newest 100 student records and 250 administrator records. Older history is retained in Firestore but pagination is not yet exposed in the UI.

## Local verification and later deployment

Install the JavaScript test dependencies and run the unified local checks. `test:all` runs analysis, Flutter tests, catalog script tests, and the Firestore emulator suite with the demo project ID. It does not require an Android device or Android emulator and does not contact the configured production project.

```sh
npm install
npm run test:all
```

The Flutter widget tests exercise production screens and providers with injected lightweight service doubles. The Firestore rules tests exercise database transactions against the emulator, but their transaction helpers construct Firestore payloads independently of Flutter's production service classes. The named workflow test therefore verifies the emulator rules and persisted cross-document invariants, not a full app-to-emulator integration test. Full physical-device testing remains optional for platform-specific behavior.

After a separate review and explicit deployment decision, deploy from the project directory:

```sh
firebase deploy --only firestore:rules,firestore:indexes --project smart-library-3f8f6
```

Do not use that command during local implementation.

## Reservations, extensions, and notifications

- `reservations/{reservationId}` stores each student's queue position and lifecycle (`waiting`, `ready`, `claimed`, or a terminal status). A linked `reservation_queue_entries/{reservationId}` forms a per-book FIFO chain. The queue document tracks the head, tail, waiting count, and held-copy count; it does not expose student identity.
- `reservation_locks/{studentId}__{bookId}` prevents duplicate active reservations and conflicts with a pending request or active loan. `reservation_accounts/{studentId}` tracks active reservations under concurrent transactions. A ready copy is represented by a queue hold; physical inventory remains unchanged until approval.
- Returning a book attempts to allocate available copies to waiting reservations in FIFO order. Holds prevent ordinary requests and extensions from taking reserved copies. Allocation and expiry are operation-driven; no scheduled job is configured. The admin reservation screen can process due expirations, and claim actions also reject expired claims.
- Claiming a ready reservation creates a normal pending issue request linked by `reservationId`. Approval converts one held copy into a loan and decrements inventory atomically. The linked request and consumed queue entry record fulfillment while the reservation document preserves the original claim window and claimed history. Rejection, cancellation, or expiry releases the hold and advances the queue.
- `extension_requests/{requestId}` records a student's request and decision. Approval extends from the existing due date, increments the loan's extension count, and links the approved request on the loan. Rules enforce the configured extension limit, overdue policy, and reservation queue policy.
- `notifications/{notificationId}` contains only its owner's message and read state. Ready, expired, and extension decision events create notifications in their corresponding transaction. Students can read and mark only their own notifications.
- New settings in `settings/library` are optional on existing settings documents. When absent, the app and rules use defaults for reservation limits and claim windows, extension duration and count, overdue extensions, and reservation blocking. Existing catalog documents need no migration; transaction markers remain optional and rules read them with safe defaults.

The reservation and extension indexes are declared in `firestore.indexes.json`. Expiration runs only when an admin invokes processing or a student acts on an expired claim; production scheduling would require a separately configured trusted server job.

Phase 4.1 widget coverage includes live waiting/ready/claimed/fulfilled reservation presentation, claim and duplicate-tap handling, extension eligibility and decisions, notification routing/read behavior, unread badge updates, account switching, and loading/error states. The testable library clock is injected into borrowing, reservation, and extension services; security-sensitive deadlines remain checked against Firestore server time in rules.
