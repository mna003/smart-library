# Smart Library

Smart Library is a Flutter Android app for university library lending. Students can sign in and view their library dashboard; librarians use a protected administrator role. Firebase Authentication and Cloud Firestore provide the backend, with the project intended to remain on Firebase's no-cost Spark plan.

## Technology

- Flutter 3.47.5 and Dart 3.13.4
- Material 3 with a coordinated light and dark theme and locally selected system/light/dark preference
- Inter typography is configured as the desired brand typeface; until its licensed local files are installed, the app uses the platform sans-serif fallback
- Firebase Core, Firebase Authentication (email/password and Google), and Cloud Firestore
- `google_sign_in` 7.2.0 using its current `GoogleSignIn.instance` API
- `http` 1.6.0 for administrator-initiated Open Library lookups
- `cached_network_image` 4.1.1 for cached remote cover display with local placeholders
- Provider for authentication state
- `intl` available for date and number formatting

## Run in VS Code

1. Open this `smart_library` directory in VS Code.
2. Select an Android device or emulator.
3. Run `flutter pub get` and then `flutter run` in the integrated terminal.

Firebase Android configuration is in `lib/firebase_options.dart` and `android/app/google-services.json`. Firebase is initialized at app startup. Authentication must have Email/Password enabled in the Firebase Console, and Firestore security rules must be deployed before account registration.

## Google Sign-In setup

The Android app ID is `com.smartlibrary.smart_library`, and its Firebase project is `smart-library-3f8f6`. Enable **Google** in Firebase Console → **Authentication → Sign-in method**. The Android Google Services configuration must contain the Android OAuth client for this package and signing certificate, plus a Web OAuth client (`client_type: 3`) used by Google Sign-In. This app uses the generated `google-services.json`; it does not hardcode an OAuth client ID in Dart. If OAuth entries are missing or changed, update Firebase Console configuration and download a fresh `android/app/google-services.json`.

Register each Android signing certificate's SHA-1 and SHA-256 fingerprints in Firebase Console → **Project settings → Your apps → Android app**. For the local debug key, run from the project root:

```sh
cd android && ./gradlew signingReport
```

Add the debug SHA-1 and SHA-256 to Firebase, download the refreshed `google-services.json`, then return to the project root and run `flutter pub get`. Repeat the fingerprint registration for every release or distribution signing certificate. Never commit a release keystore or its passwords.

Google sign-in creates or restores a Firebase Authentication session. When `users/{uid}` does not exist, the authentication gate presents student profile completion, prefilled with the Google name and read-only email. It creates the student document only after validation, with `role: student`, `isActive: true`, and a server-generated `createdAt`. An existing profile is loaded unchanged, so stored roles and disabled status continue to govern routing. Interrupted completion resumes on the next launch because the Firebase session remains active.

Firebase provider collisions are surfaced to the user. The app does not merge accounts based on matching email addresses or link providers automatically. If a collision requires linking, the user must first authenticate with the existing provider; any explicit linking flow must prove ownership of that account.

### Test on a physical Android device

Connect a device with USB debugging enabled, accept its computer authorization prompt, and run `adb devices`. In VS Code, select the device and run `flutter run`, or use `flutter run -d <device-id>` from this directory. Confirm Google account selection, cancellation, first-time profile completion, returning user routing, and an inactive test account. Use accounts with known expected profile roles.

Before publishing, configure a dedicated release signing key securely, register that certificate's SHA-1 and SHA-256 in Firebase, and refresh `google-services.json`. Debug certificate registration does not configure release sign-in.

## Firestore access and deployment

The checked-in `firestore.rules` allows student accounts to create only their own active student profile in `users/{uid}` and read their own profile. Only active administrators can list or read other user profiles. Client updates and deletes to profiles are denied, and all other collections are denied until their rules and features are implemented.

After reviewing the rules, deploy them from this directory with:

```sh
firebase deploy --only firestore:rules --project smart-library-3f8f6
```

The command is documented for manual use; rules are not deployed automatically.

## Create the first administrator manually

Public registration always creates the `student` role. Create the first administrator in Firebase Console:

1. In **Authentication → Sign-in method**, enable **Email/Password**.
2. In **Authentication → Users**, add the librarian account with a strong password. Copy its Firebase Auth **User UID**.
3. In **Firestore Database → Data**, create a collection named `users` and a document whose document ID is exactly that UID.
4. Add these fields to that document:

   | Field | Type | Value |
   | --- | --- | --- |
   | `uid` | string | The same Auth UID |
   | `name` | string | Librarian's name |
   | `email` | string | Same email as the Auth account |
   | `registrationNumber` | string | Empty string or staff identifier |
   | `department` | string | Library or department name |
   | `role` | string | `admin` |
   | `isActive` | boolean | `true` |
   | `createdAt` | timestamp | Current date and time |

Do not put a password in Firestore. Create this record using the Firebase Console so the public client rule that limits profile creation to students cannot be used to grant administrator access. To disable an account, set `isActive` to `false` in the Console; clients cannot change that field.

## Book catalog and inventory

Books are stored in `books/{bookId}`. The document ID is the canonical `id` value. Each document contains `id`, `title`, `author`, optional `isbn`, `category`, `description`, optional `publisher`, nullable `publicationYear`, `shelfLocation`, integer `totalCopies` and `availableCopies`, `isActive`, and server-managed `createdAt`/`updatedAt` timestamps. ISBN and publisher may be empty; the other fields are written consistently by the admin form.

Administrators can add and edit book details, search/filter the inventory, and archive or restore records. Archiving sets `isActive: false`; it does not delete the document. Students see active records, can search title/author/ISBN locally, filter categories and availability, and open a details page. For new books, administrators can search Open Library by ISBN, title, or author, review the returned bibliographic details, and then enter category, shelf, and physical copy count themselves. Search does not create a Firestore document. Manual entry remains available if Open Library is unavailable. Issue and reservation actions remain unavailable until Phase 3.

### Open Library lookups and book covers

Open Library is used only after an administrator submits a lookup. The app queries its HTTPS [Search API](https://openlibrary.org/dev/docs/api/search), requests a small bounded result list, keeps a session cache, and spaces uncached requests at least 1.1 seconds apart. Open Library asks clients to cache human-initiated lookups, identify the application with a User-Agent and contact, avoid bulk use, and currently limits unidentified clients to one request per second ([API usage guidance](https://openlibrary.org/developers/api)). The default rate is intentionally conservative. Set a real contact email at build time to identify the app in requests:

```sh
flutter run --dart-define=OPEN_LIBRARY_CONTACT_EMAIL=your-real-contact@example.edu
```

Replace the example with an address monitored by the project team. Do not automate catalog-wide scraping or bulk cover downloads. Missing ISBNs, publishers, years, descriptions, edition IDs, and cover refs remain blank. For a selected result, covers use the [Open Library Covers API](https://openlibrary.org/dev/docs/api/covers) with `default=false`; responses without a cover fall back to a category placeholder. Cached Network Image stores fetched image cache data on device; image files and base64 are not written to Firestore or bundled in this repository. Displaying a cover does not grant permission to redistribute it. Review Open Library and the cover provider's current usage terms before public distribution.

The initial catalog is exactly 100 curated demonstration titles and author names, with this distribution:

| Category | Books |
| --- | ---: |
| Computer Science | 10 |
| Engineering | 15 |
| Mathematics | 10 |
| Physics | 10 |
| Business and Management | 10 |
| English and Literature | 20 |
| Islamic Studies | 5 |
| Chemistry | 5 |
| Biology | 5 |
| General Knowledge | 10 |
| **Total** | **100** |

The titles and author names are curated demonstration data. The original seed files remain unchanged; catalog enrichment is stored separately in `data/enriched/catalog.json` and its synchronized CSV. The prepared enriched catalog contains 90 records with bibliographic metadata and 72 cover references. Those references do not imply that all cover images were independently validated. Total/available copies (2–12) and category-coded shelf locations are deterministic demonstration values, not holdings confirmed with a physical library. Every seed record starts with all copies available. `data/seed/initial_catalog.json` remains the original seed source; use the enriched JSON for the initial import.

### Curated descriptions

`data/enriched/book_descriptions.json` contains one 60–100 word description for each demonstration title. These descriptions are synchronized to `data/enriched/catalog.json` and `data/enriched/catalog.csv`. The updater defaults to an authenticated, read-only Firestore preview: it prompts for the active administrator, verifies the profile, reads documents in batches of ten, and reports changed, unchanged, and missing records. It has HTTP timeouts and sends no writes unless `--apply` is present. To check only the local description files without credentials or network access, use:

```sh
npm run catalog:descriptions:dry-run
```

It changes only `description` (plus server-managed `updatedAt`) with an `exists: true` precondition. It never writes titles, metadata, inventory, shelves, IDs, or category fields. To preview against Firestore, run `node scripts/catalog_description_update.mjs --project smart-library-3f8f6`. To apply later, run `npm run catalog:descriptions:update`; authenticate locally and type the displayed confirmation. No Firestore reads or live updates were run while preparing this change.

### Install the local Inter font files

The Inter font files are not included yet because this environment could not resolve the official download host. The app requests the `Inter` font family and falls back to the platform sans-serif until those files are installed. Download the official Inter 4.1 release, extract four static weights and its license:

```sh
mkdir -p assets/fonts/inter
curl -fL https://github.com/rsms/inter/releases/download/v4.1/Inter-4.1.zip -o /tmp/Inter-4.1.zip
unzip -j /tmp/Inter-4.1.zip \
  'extras/ttf/Inter-Regular.ttf' \
  'extras/ttf/Inter-Medium.ttf' \
  'extras/ttf/Inter-SemiBold.ttf' \
  'extras/ttf/Inter-Bold.ttf' \
  'LICENSE.txt' -d assets/fonts/inter
```

Add the four weights to `pubspec.yaml` under `flutter:`:

```yaml
  fonts:
    - family: Inter
      fonts:
        - asset: assets/fonts/inter/Inter-Regular.ttf
          weight: 400
        - asset: assets/fonts/inter/Inter-Medium.ttf
          weight: 500
        - asset: assets/fonts/inter/Inter-SemiBold.ttf
          weight: 600
        - asset: assets/fonts/inter/Inter-Bold.ttf
          weight: 700
```

Then run `flutter pub get` and verify with `flutter analyze`. Retain `LICENSE.txt` with the font files. Inter is distributed under the SIL Open Font License by its [official project](https://github.com/rsms/inter) and [license text](https://github.com/google/fonts/blob/main/ofl/inter/OFL.txt).

### Validate and import the initial catalog

The one-time importer uses Node.js built-in modules only; no npm package install, Firebase Admin SDK, service-account key, or credential file is needed. It checks every required and allowed `validBook` field and type from `firestore.rules`, stable IDs, unique ISBNs and edition IDs, inventory consistency, supported cover URLs, exactly 100 initial-catalog records, and the exact category distribution. The enriched initial catalog is the import source. Run a dry run with:

```sh
node scripts/catalog_import.mjs --dry-run --source data/enriched/catalog.json
node scripts/catalog_import.test.mjs
```

The importer does not run on app start or student registration. To perform the initial live import, Email/Password sign-in must be enabled in Firebase Authentication, and the account must have an existing `users/{uid}` profile with `role: admin` and `isActive: true`. The importer retrieves the Firebase Web API key from the existing Android configuration or generated `firebase_options.dart`, prompts locally for the administrator email and hidden password, verifies the profile, checks for existing stable IDs, and then asks for explicit confirmation. It uses the Firebase ID token for Firestore REST requests, so deployed security rules are enforced. Writes are create-only, use server timestamps, and are limited to batches of ten; rerunning skips existing IDs. No credentials or tokens are passed as command-line arguments or written to catalog files.

```sh
node scripts/catalog_import.mjs --apply --project smart-library-3f8f6 --source data/enriched/catalog.json
```

Review the dry-run output and enriched catalog before confirming. The command above is documented for manual use; implementation and validation do not run a live import.

Mobile CSV selection, preview, progress, and import is not implemented. The checked-in CSV is for review and the controlled command-line seed utility handles the one-time initial population; a librarian-facing Android bulk-import screen can be a separate enhancement.

New books start with all copies available. On an edit, the transaction reads the current inventory and calculates allocated copies as `totalCopies - availableCopies`. Changing the total preserves that allocation, so a total below allocated copies is rejected. `availableCopies` is never a directly editable form field. Firestore rules enforce the same inventory invariant for admin writes.

Catalog screens load at most 150 documents per page. Students and administrators can load additional pages on demand. Search and filters run locally and use only loaded pages; while more pages remain, the UI says that results are partial and offers **Load more books**, including when the current search has no matches. The first page is live; additional pages are fetched when requested and are not a full-catalog real-time subscription. For a small university collection, load through the final page for a complete search. No search API or paid indexing service is used.

To add sample records, sign in with an active administrator account, open **Books → Add book**, enter the book details and stock, and save. No sample books are inserted automatically.

### Firestore rule update

The local `firestore.rules` adds active-student read access to active books and active-admin create/update access, with field, timestamp, inventory, optional Open Library ID, metadata-source, and HTTPS cover-host validation. The new metadata fields remain optional for older documents. It keeps deletes denied and leaves all other collections default-denied. Rules are not deployed by the app or by development commands. The project owner reports that these rules have been deployed to `smart-library-3f8f6`; deployments remain manual:

```sh
firebase deploy --only firestore:rules --project smart-library-3f8f6
```

`npm run test:firestore-rules` runs the borrowing, reservation, extension, notification, return, and fine rule tests against the local Firestore emulator using demo project `demo-smart-library`. Run `npm run test:all` for the complete local verification suite. Neither command connects to the live project.

Phase 6 adds administrator-only student status transitions and composite indexes for student filters and inactive-account cleanup. The previously deployed rules do not include these Phase 6 changes. After review and separate deployment approval, deploy both current files:

```sh
firebase deploy --only firestore:rules,firestore:indexes --project smart-library-3f8f6
```

Student deactivation metadata, report scopes, account cleanup behavior, and local CSV sharing are documented in [Phase 6: Students and reports](docs/phase6-students-reports.md).

## Current scope

Implemented: authentication and role-based routing, catalog and inventory management, borrowing and returns, reservations, loan extensions, actionable notifications, configurable overdue fine snapshots, deterministic finalized fine records, manual administrator payment recording, student fine history, local Android loan reminders, administrator student management, library reports and analytics, and Android CSV sharing. Final branding remains outside the current phase.

Phase 5 fine policy, calculation, records, reminders, security boundaries and deployment instructions are documented in [Fines and reminders](docs/fines-and-reminders.md). The Android app uses `flutter_local_notifications`, `timezone`, and `flutter_timezone`; reminder scheduling is inexact and requires a device check before claiming delivery behavior.

Phase 6 reports are on-demand scans capped at 2,000 records per collection and disclose incomplete scopes. CSV exports use Android's system share chooser and local app cache; the share chooser still needs device verification.

Phase 6 verification: `npm run test:all` passed with clean analysis, 76 Flutter tests, catalog tests, and 24 Firestore emulator groups. Android APK compilation could not complete because Maven Central dependency downloads failed DNS resolution in the build environment.
