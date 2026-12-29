#!/usr/bin/env bash

set -uo pipefail

mkdir -p artifacts
df -h / "${RUNNER_TEMP:-/tmp}" > artifacts/disk-space-before-integration.txt 2>&1 || true

set +e
firebase emulators:exec --only auth,firestore --project demo-smart-library \
  "node test/integration/seed_emulators.mjs && flutter test integration_test/library_workflow_test.dart -d emulator-5554 --dart-define=FIREBASE_EMULATOR_TEST=true --dart-define=FIREBASE_EMULATOR_PROJECT=demo-smart-library"
test_status=$?
set -e

if [ "$test_status" -ne 0 ]; then
  adb -s emulator-5554 exec-out screencap -p > artifacts/integration-failure.png 2>/dev/null || true
fi
adb -s emulator-5554 logcat -d -v threadtime -t 3000 > artifacts/android-logcat.txt 2>&1 || true
df -h / "${RUNNER_TEMP:-/tmp}" > artifacts/disk-space-after-integration.txt 2>&1 || true

exit "$test_status"
