# Smart Library testing lab

This guide separates fast Flutter checks, Firebase rules checks, and the Android end-to-end workflow. The integration fixture uses only the Firebase Auth and Firestore emulators with project ID `demo-smart-library`; it does not use production credentials or production data.

## Test categories and representative cases

| Category | Main files | Demonstration cases | What it does not prove |
| --- | --- | --- | --- |
| Flutter unit and service tests | `test/models/`, `test/services/`, `test/utils/` | Model parsing, fine calculations, input validation, auth/service behavior using controlled dependencies | Real Firebase connectivity or native Android behavior |
| Flutter provider and widget tests | `test/providers/`, `test/screens/`, `test/widgets/`, `test/widget_test.dart` | Auth routing, book and borrowing UI, split borrow confirmation, student/admin flows, glass controls, liquid tabs | These tests use test doubles where defined; they are not full integration tests |
| Flutter golden tests | `test/screens/theme_visual_golden_test.dart`, `test/screens/borrow_request_confirmation_test.dart`, `test/widgets/brand_widgets_test.dart` | Light/dark screen, borrowing-sheet, splash image comparisons | Device GPU, platform font rasterization, and responsive behavior on every device |
| Python catalog tests | `scripts/test_catalog_enrich.py`, `scripts/test_catalog_cover_tools.py` | Catalog validation and cover utility behavior | Firebase-backed app flows |
| Node catalog tests | `scripts/catalog_import.test.mjs`, `scripts/catalog_description_update.test.mjs`, `scripts/catalog_cover_update.test.mjs` | Catalog import, description-update, and cover-update logic | Live catalog writes; tests use fixtures and do not run the `--apply` commands |
| Firestore rules emulator tests | `test/firestore_rules_test.mjs` | 25 rules groups for allowed and denied reads/writes | Flutter UI or Auth-to-Firestore application routing |
| Flutter Android integration test | `integration_test/library_workflow_test.dart` | Real student/admin screens and the app's service classes connected to local Auth/Firestore emulators | Google sign-in provider behavior, physical devices, push delivery, or production Firebase |

The Flutter integration workflow signs in a seeded student, browses a deterministic catalog record, opens its details, submits the existing borrow confirmation, verifies the pending request, signs in as a seeded librarian, approves it, checks the active loan from the student screen, and returns the loan as the librarian. Test users, profile documents, one book, and library settings are recreated in the local emulators on each run. The runner refuses to start unless the explicit `demo-smart-library` project and emulator-test defines are present. It uses a named Firebase app with demo options and emulator hosts.

The app currently has no end-to-end coverage for Google OAuth, device notifications, network loss, or physical-device accessibility services. Those need manual/device-lab coverage. The integration workflow does not claim to exercise live Firebase.

## Tool versions

CI pins Flutter `3.47.5`, Node.js `24.24.0`, Java `25`, Python `3.14.11`, and Firebase CLI `15.38.1`. These versions match the available local toolchain used for the checks. Firebase's current emulator documentation lists Node.js 22+ and JDK 25+ for the Auth and Firestore emulator suite: [Firebase emulator installation requirements](https://firebase.google.com/docs/emulator-suite/install_and_configure).

Install project dependencies:

```sh
flutter pub get --enforce-lockfile
npm ci
npm install --global firebase-tools@15.38.1
```

## Run checks separately

### Flutter unit, provider, service, and utility tests

```sh
flutter test test/models test/providers test/services test/utils
```

### Flutter widget and screen tests

```sh
flutter test test/screens test/widgets test/widget_test.dart
```

### Golden tests

```sh
flutter test \
  test/screens/theme_visual_golden_test.dart \
  test/screens/borrow_request_confirmation_test.dart \
  test/widgets/brand_widgets_test.dart
```

Golden tests compare against checked-in images. Review actual rendered output before changing any golden; do not use `--update-goldens` to make a failing comparison pass without inspection.

### Python catalog tests

```sh
PYTHONPATH=scripts python3 -m unittest test_catalog_enrich test_catalog_cover_tools
```

### Node catalog tests

```sh
node scripts/catalog_import.test.mjs
node scripts/catalog_description_update.test.mjs
node scripts/catalog_cover_update.test.mjs
```

### Firestore rules emulator suite

```sh
npm run test:firestore-rules
```

This starts only the Firestore emulator, explicitly under `demo-smart-library`, and then runs the existing JavaScript rules-unit-testing fixtures. It does not test the Flutter app.

### Android integration workflow

1. Install Android Studio's Android SDK, platform tools, and an Android API 35 `Google APIs` x86_64 system image.
2. Create and boot an Android Virtual Device (AVD). Do not use a phone that has the permanently signed release APK installed; use a disposable emulator or a separately isolated debug install.
3. Confirm Flutter sees it:

   ```sh
   flutter emulators
   flutter devices
   adb wait-for-device
   adb shell getprop sys.boot_completed
   ```

4. Start Auth and Firestore emulators, seed deterministic local fixtures, and run the app integration test on the booted device (replace `emulator-5554` with the ID shown by `flutter devices`):

   ```sh
   firebase emulators:exec --only auth,firestore --project demo-smart-library \
     "node test/integration/seed_emulators.mjs && flutter test integration_test/library_workflow_test.dart -d emulator-5554 --dart-define=FIREBASE_EMULATOR_TEST=true --dart-define=FIREBASE_EMULATOR_PROJECT=demo-smart-library"
   ```

   Android emulators reach host emulator services at `10.0.2.2`; override only when your emulator uses a different host bridge:

   ```sh
   --dart-define=FIREBASE_EMULATOR_HOST=10.0.2.2
   ```

The integration test is run on the emulator rather than installed over a physical device's release APK. The test uses a named Firebase app and explicit emulator endpoints. The fixture script refuses a non-local Auth emulator host and a project other than `demo-smart-library`.

## CI

`.github/workflows/ci.yml` is named **Smart Library CI**. Pushes to `development` and `main`, pull requests targeting either branch, and manual dispatch run the checks. The checks job installs locked Flutter/Node dependencies, analyzes Dart, runs Flutter tests including goldens, runs Python and Node catalog tests, and runs the Firestore rules suite. Separate jobs build and upload the debug APK (14-day retention) and run Flutter integration tests against demo emulators. Jobs reclaim unrelated runner image payloads while retaining Android platform/build tools, Java, Flutter, Gradle, and NDK; they log available disk at major stages. The integration job enables and checks KVM, uses a headless API 35 `aosp_atd` x86_64 image with a 900-second boot limit, and captures failure screenshots plus Android logcat before the emulator runner stops the device. Jobs have read-only repository permissions and no release signing secrets. The integration job writes a temporary demo-only Android Google Services file into its ephemeral checkout.

To inspect the workflow in GitHub, open **Actions → Smart Library CI → a run**. Open each job to review command output and use **Artifacts** to download `smart-library-debug-apk`. The Android integration job uploads `smart-library-integration-diagnostics` on completion; if the integration job fails, it attempts to include an emulator screen capture. A CI artifact or screenshot is evidence of that runner's state, not a physical-device performance measurement.

## DevTools Inspector, Performance, and Memory screenshots

Run a debug build on a disposable emulator and start Flutter DevTools from the IDE or `flutter run`. For a device screenshot, use the Android emulator's screenshot control or:

```sh
mkdir -p docs/screenshots
adb exec-out screencap -p > docs/screenshots/testing-lab-screen.png
```

In DevTools, open **Inspector**, select the production screen/widget tree, and capture the Inspector pane with the OS screenshot utility. Open **Performance** while scrolling and switching tabs, then capture the timeline/frame chart. Open **Memory**, record a baseline, navigate between representative screens, and capture the memory chart. Keep screenshots and traces local unless they are intentionally reviewed and added to the lab evidence; avoid including account credentials or non-test data.

## Observed results for this revision

Observed locally on 2026-12-29:

- `flutter analyze`: passed, no issues.
- `flutter test`: passed, 118 tests, including the checked-in golden comparisons.
- Python catalog tests: passed, 34 tests.
- Node catalog test files: all three passed; importer reported 10 passing cases and cover updater reported 4 passing cases.
- Firestore emulator rules tests: passed, all 25 groups against the `demo-smart-library` emulator project.
- Integration fixture seeder: passed against local Auth and Firestore emulators; created the deterministic accounts and documents in `demo-smart-library`.
- `flutter build apk --debug`: passed. Output: `build/app/outputs/flutter-apk/app-debug.apk` (198 MB / 207,413,492 bytes).
- Android integration test: not run locally. The available AVD launch did not register as an ADB device; only the attached physical phone appeared, and it was left untouched. The Android emulator CI job has not run yet.
- GitHub Actions run: not yet observed.
