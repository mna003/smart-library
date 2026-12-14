# Phase 5: Fines and reminders

## Fine policy and calculation

New loans snapshot `finePerDay`, `fineCurrency`, `fineGraceDays`, and `finesEnabled`. Older loan records without those fields use fixed defaults of 10 PKR per started day, zero grace days, and enabled fines. Existing finalized fines do not change when settings change.

The calculator rounds any positive overdue duration after the grace interval up to the next whole 24-hour period. Thus one second overdue is one chargeable day, exactly 24 hours is one day, and 24 hours plus one second is two days. Active loans show estimates; only a returned overdue loan produces a payable record. Return timestamps are assigned by Firestore server time. Rules recompute the final amount from that immutable timestamp, the effective due date, and the loan's policy snapshot, rejecting a fine whose amount, policy, loan identity, or timestamps do not match.

## Records and payment

`fines/{loanId}` is deterministic and immutable after assessment except for one unpaid-to-paid transition. The existing return transaction already uses substantial Firestore Rules evaluation; adding a fine write exceeded the emulator's rules expression budget. Instead, the return atomically stamps `returnedAt` and `finePolicyEvaluatedAt` on the loan, restores inventory, decrements the active-loan counter, and removes the borrowing lock. The immutable returned loan plus its policy snapshot is the durable obligation. An idempotent create-only follow-up materializes the fine record and assessed notification using the loan ID. The administrator dashboard retries missing fine-record materialization on load; until then, the student view displays the server-derived amount as pending synchronization. Historical returned loans without `finePolicyEvaluatedAt` are excluded, so no migration or retroactive fine is applied. This avoids losing or duplicating an obligation if the app stops between return and record creation.

Manual payment is recorded only by an active administrator. A transaction reads the unpaid fine, changes it once to paid with the administrator UID and server timestamp, and creates the linked payment notification. There is no gateway or online payment. Fine records are the source of truth for balances; student totals cover up to the latest 250 matching fine records, and the administrator outstanding total is labeled with the latest-250 query scope.

## Borrowing restriction limitation

Blocking new borrowing for students with unpaid fines remains disabled. The additional counter document increased the already complex return transaction's Firestore Rules evaluation budget, and the counter design was removed rather than used insecurely. Settings reject enabling the switch. Existing loans remain returnable.

## In-app and Android notifications

Approval, rejection, fine assessment, and payment use deterministic notification IDs and workflow-linked rules. Due-soon, due-today, and overdue in-app notifications are synchronized from the student's bounded active-loan query when the dashboard refreshes. Firestore rules validate ownership, active loan status, event ID, and due-date window.

Android reminders are local and opt-in. The app schedules three days before, one day before, on the due date, and one day after using IANA timezone data and inexact `allowWhileIdle` scheduling. It resynchronizes when loan data changes while the dashboard is open, cancels stale schedules during that sync, and clears scheduled items on logout or account change. Notification text does not include student identity or book title. Android notification permission is requested when reminders are enabled; denial leaves reminders disabled. Exact-alarm permission is not requested.

Inexact scheduling may be delayed by Doze, OEM battery settings, or restart behavior. Local reminders cannot learn about remote loan changes while the app is closed. Unit tests use a scheduler double; actual Android delivery still needs device verification.

## Verification and deployment

`npm run test:all` runs Flutter analysis/tests, catalog tests, and Firestore emulator rules tests. Emulator fixtures use demo project `demo-smart-library`; no live Firebase operations are needed. Deploy rules and indexes only after separate review and approval:

```sh
firebase deploy --only firestore:rules,firestore:indexes --project smart-library-3f8f6
```
