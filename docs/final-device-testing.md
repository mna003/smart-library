# Smart Library — Final Device Acceptance Checklist

Use a dedicated test Firebase project and test accounts for all write workflows. Do not point destructive or time-shifted tests at production. Record device model, Android version, app version, test account role, and pass/fail notes for each run.

## Before testing

- [ ] Confirm the test project is selected in the app configuration and the test accounts are disposable.
- [ ] Install the debug APK on a physical Android device. For profile measurements, use a profile build installed on the same device.
- [ ] Grant notification permission when prompted; note Android notification and battery optimization settings.
- [ ] Start from a clean install for the fresh-install checks. Keep a separate install for upgrade and account-switch checks.

## Install, branding, and startup

- [ ] Install and launch from the Android launcher. Confirm the Golden Bookmark icon appears in the launcher and recent-apps view, including themed icon rendering where supported.
- [ ] Observe the native launch background, then the Flutter branded splash. Confirm there is no blank frame, clipped logo, duplicate splash, or long artificial wait.
- [ ] Rotate the device during startup and confirm launch completes without an error screen or stuck loading state.
- [ ] Verify the displayed app name is **Smart Library**.

## Authentication and account lifecycle

- [ ] Register a new student using valid details; verify field validation, progress feedback, and the resulting student home screen.
- [ ] Sign in with email/password, sign out, and sign back in. Confirm protected routes and account-specific data do not leak across sessions.
- [ ] Test Google Sign-In with a configured test account. Check cancellation, offline/unavailable network, and a successful sign-in.
- [ ] Test invalid credentials, password reset, and a temporarily unavailable network. Messages should be actionable and must not display raw exceptions or credentials.
- [ ] Sign in as an administrator and verify role-specific screens and actions. Confirm a student cannot access administrator actions.
- [ ] Deactivate a test student as an administrator. Confirm the student session is denied or returned to authentication and cannot continue protected writes. Reactivate only in the test project if needed.
- [ ] Switch between student and administrator accounts without force-stopping. Confirm streams, badges, and visible records belong only to the current account.

## Catalog, covers, and responsive layout

- [ ] Browse the catalog, search by title/author, change categories and filters, and open a book detail page.
- [ ] Confirm covers remain meaningful while loading, after network loss, and after a remote image error. No blank image, broken-image glyph, or generic gray box should appear.
- [ ] Open books with long titles/authors and check cover alignment, title wrapping, availability, and primary actions.
- [ ] Test portrait widths around 320, 360, 390, 430, 600, and 800 logical pixels where device/emulator configurations permit; also test landscape and large system text.
- [ ] Scroll long catalog and administrative lists, navigate away and back, and check scroll position and tab state.
- [ ] Disable network after the catalog has loaded. Confirm offline fallback artwork remains visible and the app reports unavailable data without getting stuck.

## Student borrowing workflows

- [ ] Submit a borrowing request for an available book. Confirm duplicate taps do not create duplicate requests and the status updates after administrator action.
- [ ] Approve and reject requests as an administrator; verify available-copy counts, active-loan counts, and student notifications.
- [ ] Return a loan as an administrator and verify inventory and the student’s loan list update once.
- [ ] Place reservations for an unavailable book with two test students. Confirm FIFO ordering, hold allocation, ready notification, claim flow, cancellation, and expiry handling.
- [ ] Request and process a loan extension. Verify eligibility, limit, due date, and status in both roles.
- [ ] Confirm empty collections and missing optional cover/metadata fields render safely.

## Fines, notifications, reminders, and reports

- [ ] Assess an overdue fine in the test project and confirm amount, grace period, currency, and student ownership.
- [ ] Record a manual payment once. Retry the same action and confirm duplicate/replayed payment is rejected and unpaid balance is not reduced twice.
- [ ] Verify unread notification count, opening a notification, mark-read, and mark-all-read behavior.
- [ ] Schedule a local reminder, restart the device, and confirm the reminder is retained/delivered according to Android permission and battery settings. Cancel or edit it and confirm old schedules do not continue.
- [ ] Export and share a CSV report. Confirm the file opens, contains expected test data, and can be shared through Android’s chooser without exposing unrelated private data.
- [ ] Exercise reports with an empty dataset and a dataset larger than the query window; confirm displayed scope/limits are understandable and the UI remains responsive.

## Themes, accessibility, and recovery

- [ ] Switch light/dark theme and restart the app. Confirm the choice persists and contrast remains readable across dialogs, forms, charts, and status chips.
- [ ] Enable the system’s largest practical font scale and screen reader. Check labels, focus order, button targets, form errors, dialogs, and non-color status cues.
- [ ] Enable system reduced motion if available. Confirm branding/content transitions become minimal while controls remain understandable.
- [ ] Background and resume the app during a loading request. Confirm progress resolves or offers a retry without duplicate writes.
- [ ] Force-stop and relaunch, then repeat account switching. Confirm no stale user data, reminder state, or navigation route is restored for the wrong account.

## Testing time-dependent behavior safely

Do not wait for a real loan deadline and do not edit production timestamps. Prefer the existing automated tests with an injected `LibraryClock` for deterministic due dates and reservation claim windows. For an end-to-end device run, use a dedicated test Firebase project and create test-only records with dates set through the normal test fixture/admin setup. Keep the project isolated, document the fixture, and remove it after the run. For reminder delivery, schedule a short test-only interval using the app’s normal reminder controls; Android permission and battery optimization can affect delivery independently of Firestore state.

## Profile-mode performance procedure

Use a physical device for measured runtime claims. Record device model, Android version, build mode, app version, thermal/battery state, and network conditions so repeated runs are comparable.

```sh
flutter run --profile -d <device-id>
```

In Flutter DevTools, connect to the profile process and:

1. Record cold-start time from launcher tap to usable first screen over several launches; report median and range.
2. Open the Performance view, record frame timings while scrolling the catalog and navigating between catalog, details, loans, and administrator reports; retain the timeline trace and inspect frames above the device refresh budget.
3. Enable widget rebuild tracking in the Inspector and capture the same navigation sequence. Look for repeated rebuilds/listener subscriptions that continue after leaving a route.
4. Use the Memory view while loading remote covers, scrolling a long list, opening/closing details, and switching accounts. Check image memory and whether usage settles after routes are disposed.
5. Repeat the sequence in release-like conditions on the same device. Do not infer device performance from widget tests, debug builds, or visual inspection alone.

## Record

For each item, record **Pass**, **Fail**, or **Not run**, plus a short note and screenshot/log reference for failures. File defects with reproduction steps, role, device/OS, app version, and whether the issue reproduces on a clean install. This checklist is a manual acceptance aid; this repository does not currently provide full Dart-service-to-Firestore integration coverage.

## Known behavior and release notes

- Reservation expiry is operation-driven: an administrator can process due expirations, and claim attempts reject expired claims. No scheduled server job is configured.
- Fine amounts are estimates while a loan is active. A finalized fine is synchronized when the return transaction assesses it; there is no background fine-assessment worker. The unpaid-fine borrowing restriction remains disabled by policy/rules.
- Student and administrator history queries are bounded (typically 100 student records and 250 administrator records); older records remain stored but there is no UI pagination.
- Local reminders are device-local, permission-dependent schedules reconciled from the signed-in student's current loan stream. They are not server notifications and can be affected by Android battery policy, reinstalls, or account/session lifecycle.
- The catalog contains 100 entries. The current data file has 72 Open Library cover URLs and 28 without remote URLs; all entries have the app's custom offline cover fallback. URL presence/reachability does not certify a specific edition. During the prior cached review, 66 references were edition-associated, 4 work-associated, and 2 explicitly cover-verified; do not treat all 72 as explicitly edition-verified.
- No complete production Dart-service-to-Firestore integration suite is present. Widget/service-double tests and Firestore rules emulator tests provide separate coverage; the emulator transaction fixtures do not execute the production Dart service code.
- A current npm advisory audit could not be completed in the restricted environment because `registry.npmjs.org` was unreachable. Do not interpret that as a clean dependency audit.
- Android's release build type currently signs with the debug signing configuration. A production release remains blocked until an authorized release signing setup and separate release verification are completed. No signing keys are created by this project phase.
