# Phase 6: Student management, reports, and CSV export

## Student records and account status

Administrators can browse student profiles only (`role == student`) with status and department filters, name/email/registration/department search, client-side sorting, and 40-record pagination. Search and sorting apply to records loaded so far; the screen says when additional records remain. Department options are discovered from at most the first 500 student profiles.

Student details show profile information and the latest 100 loans, requests, reservations, extension requests, and fines. Counts and unpaid totals on that page are limited to those latest records; the page labels the limit. Fine balances are grouped by their recorded currency.

Activating or deactivating requires an administrator confirmation and accepts an optional reason (up to 300 characters). The update changes only `isActive`, `statusUpdatedAt`, `statusUpdatedBy`, and `statusReason`; Firestore rules preserve UID, email, role, registration identity, department, name, and creation time. The status timestamp and administrator identity must match `request.time` and the authenticated active administrator. Existing profiles need no migration: these metadata fields are optional until a status change.

After deactivation, the service rejects pending borrowing requests, rejects pending extensions, and cancels waiting, ready, or claimed reservations while advancing their queues. The inactive account remains stored. Active loans, finalized fines, returned history, and account identity are preserved; administrators can still return loans and record payments. If a network interruption stops cleanup after the status write, the profile remains inactive and the administrator can run **Resolve pending activity** again from its details page. AuthGate listens to profile changes and moves an already-authenticated inactive student to an access-paused screen with sign-out instructions. Firestore rules also reject new request, reservation, and extension writes for inactive accounts.

## Administrator overview and reports

The dashboard loads one on-demand report snapshot and shows the update time. It includes active titles, total and available copies, reservation holds, issued and overdue loans, active and inactive students, pending requests and extensions, reservation states, and finalized outstanding/paid fines. Catalog-available copies include reserved holds; free-to-request copies subtract the held count. The dashboard does not maintain a continuous analytics listener.

Reports are generated on demand by paginating each source collection up to 2,000 records. If more exist, the UI marks the report partial and reports each relevant collection's actual scope; it does not label a capped count as a complete library total. Reports group books by category and students by department, show current circulation/reservation states, filter period activity, and distinguish outstanding finalized fines from returned loans awaiting deterministic fine-record synchronization. Fine amounts are grouped by currency.

Date filters use local calendar-day boundaries: today, the trailing 7 or 30 calendar days, all-time, and custom inclusive dates (implemented as an exclusive next-day upper bound). Current-state totals remain current-state figures regardless of the selected period; period filters apply to event timestamps such as issued, returned, processed, reserved, assessed, or paid dates.

## CSV sharing and privacy

Administrators can export inventory, students, borrowing history, active loans, reservations, extension requests, and fine records. CSV is generated locally with UTF-8 BOM, report-generation time, filter/scope disclosure, escaped quotes/commas/newlines, and spreadsheet-formula protection for text beginning with `=`, `+`, `-`, or `@`. Amounts remain integer values with currency codes. Exported student data is available only through the admin screen and admin-protected Firestore queries. Files are written to the app cache and shared via Android's system chooser using a read-only FileProvider URI; no broad storage permission or Firebase Storage is used. Old app-generated CSV cache files older than one day are removed on a subsequent export.

The system share implementation is Android-specific. Verify the installed Android share chooser and receiving app behavior on a device before relying on distribution workflows. No physical-device delivery test is part of the host test suite.

## Data scope, indexes, and deployment

No collection migration, deletion, or catalog change is needed. Existing profile shape remains valid. New status metadata is written only when an active administrator changes account status. The student list and detail history are bounded and paginated; report scans are manual, capped per collection, and labeled. CSV files remain in app cache and are not backed up to a paid service.

New composite indexes support role/department/status student filters and the bounded account-cleanup queries. Review and deploy the current rules and indexes only when separately approved:

```sh
firebase deploy --only firestore:rules,firestore:indexes --project smart-library-3f8f6
```

No deployment or live database write was performed for Phase 6.

## Verification and limitations

`npm run test:all` passed: Flutter analysis is clean, all 76 Flutter tests passed, catalog tests passed, and all 24 Firestore emulator groups passed against `demo-smart-library`. Flutter tests exercise production widgets with service doubles; CSV tests cover encoding, quoting, formulas, and dates. The Firestore JavaScript transaction fixtures verify the rules and workflow invariants but are not production Dart service integration tests.

The Android debug APK build did not complete because the environment could not resolve Maven Central to download `gson:2.12.0` and a transitive Error Prone annotation. The build was not validated; retry it from a network-enabled Android build environment. The installed Android share chooser and receiving-app behavior still require device verification. No new npm dependencies were added; `path_provider` was declared for cache-local report files and resolved from the existing Flutter package cache.
