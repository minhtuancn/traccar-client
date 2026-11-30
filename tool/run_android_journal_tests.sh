#!/usr/bin/env bash
# Hosted CI only; never target a connected physical tracker.
set -euo pipefail
[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]
cd "$(dirname "$0")/.."
sdk="${ANDROID_HOME:?Android SDK not found}"
serial=emulator-5554
avd=zalgps-journal-ci
image='system-images;android-35;google_apis;x86_64'
out="${RUNNER_TEMP:?}/zalgps-journal"
mkdir -p "$out"
# Retain setup failures too, not just output from a successfully booted AVD.
exec > >(tee -a "$out/setup.log") 2>&1
trap 'echo "Journal setup/test failed at line $LINENO (exit $?)" >&2' ERR
# Hosted runner images may have an SDK but omit platform-tools from PATH.
export PATH="$sdk/platform-tools:$sdk/emulator:$sdk/cmdline-tools/latest/bin:$PATH"
sdkmanager_bin="$sdk/cmdline-tools/latest/bin/sdkmanager"
if [[ ! -x "$sdkmanager_bin" ]]; then
  sdkmanager_bin="$(find "$sdk/cmdline-tools" -maxdepth 3 -type f -name sdkmanager -print | sort -V | tail -1)"
fi
if [[ ! -x "$sdkmanager_bin" ]]; then
  echo "Android SDK command-line tools not found under $sdk" >&2
  exit 1
fi
echo "Android SDK: $sdk"
"$sdkmanager_bin" --sdk_root="$sdk" --install platform-tools emulator "$image"
adb="$sdk/platform-tools/adb"
avdmanager_bin="$(dirname "$sdkmanager_bin")/avdmanager"
[[ -x "$adb" && -x "$avdmanager_bin" ]]
"$adb" version
test -c /dev/kvm
sudo chgrp "$(id -gn)" /dev/kvm
sudo chmod g+rw /dev/kvm
test -r /dev/kvm && test -w /dev/kvm
# Require an isolated runner with no attached devices.
"$adb" start-server
[[ "$( "$adb" devices | awk 'NR>1 && NF {print $1}')" == "" ]]
"$avdmanager_bin" create avd --name "$avd" --package "$image" --force <<< no
"$sdk/emulator/emulator" -avd "$avd" -port 5554 -no-window -no-audio \
  -no-boot-anim -no-snapshot -wipe-data -gpu swiftshader_indirect -no-metrics \
  >"$out/emulator.log" 2>&1 &
emulator_pid=$!
cleanup() {
  "$adb" -s "$serial" emu kill >/dev/null 2>&1 || true
  kill "$emulator_pid" 2>/dev/null || true
}
trap cleanup EXIT
timeout 240 "$adb" -s "$serial" wait-for-device
timeout 240 bash -c 'until [[ "$("$1" -s "$2" shell getprop sys.boot_completed | tr -d "\r")" == 1 ]] && "$1" -s "$2" shell cmd package list packages >/dev/null 2>&1; do sleep 3; done' _ "$adb" "$serial"
[[ "$("$adb" -s "$serial" shell getprop ro.kernel.qemu | tr -d '\r')" == 1 ]]
# Tests use synthetic local SQLite only; don't start the activity or enroll.
"$adb" -s "$serial" shell svc wifi disable
"$adb" -s "$serial" shell svc data disable
mapfile -t test_apks < <(find build/app/outputs/apk/androidTest -type f -name '*.apk')
[[ "${#test_apks[@]}" == 1 ]]
"$adb" -s "$serial" install build/app/outputs/flutter-apk/app-debug.apk
"$adb" -s "$serial" install "${test_apks[0]}"
"$adb" -s "$serial" shell pm list instrumentation
timeout 180 "$adb" -s "$serial" shell am instrument -w -r \
  -e class org.traccar.client.ConfigIntentJournalTest \
  org.traccar.client.test/androidx.test.runner.AndroidJUnitRunner \
  | tee "$out/instrumentation.txt"
python3 tool/verify_android_journal_result.py "$out/instrumentation.txt"
