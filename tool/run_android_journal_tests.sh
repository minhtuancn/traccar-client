#!/usr/bin/env bash
# Hosted CI only; never target a connected physical tracker.
set -euo pipefail
[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]
cd "$(dirname "$0")/.."
sdk="${ANDROID_HOME:?Android SDK not found}"
serial=emulator-5554
# Optional signed candidate is passed only by the trusted beta workflow.
# Debug instrumentation still runs first; the actual release bytes then
# receive a separate fresh-install smoke with no signing secrets in scope.
signed_apk=""
upgrade_pair=false
if [[ "$#" == 1 && "$1" == --upgrade-pair ]]; then
  upgrade_pair=true
elif (( $# > 0 )); then
  [[ $# == 2 && "$1" == --signed-apk ]]
  signed_apk="$(realpath "$2")"
  [[ -f "$signed_apk" && "$signed_apk" == "$PWD"/zalgps-*-beta.*.apk ]]
  signed_sha="$(sha256sum "$signed_apk" | cut -d' ' -f1)"
fi
avd=zalgps-journal-ci
image='system-images;android-35;google_apis;x86_64'
out="${RUNNER_TEMP:?}/zalgps-journal"
if [[ "$upgrade_pair" == true ]]; then
  out="$RUNNER_TEMP/zalgps-upgrade-evidence"
fi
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
# Match both legacy avdmanager and modern emulator directory resolution.
# Keep the disposable AVD outside the uploaded evidence directory.
export ANDROID_SDK_HOME="$RUNNER_TEMP/zalgps-android-home"
export ANDROID_USER_HOME="$ANDROID_SDK_HOME/.android"
export ANDROID_AVD_HOME="$ANDROID_USER_HOME/avd"
mkdir -p "$ANDROID_AVD_HOME"
echo "AVD home: $ANDROID_AVD_HOME"
"$avdmanager_bin" create avd --name "$avd" --package "$image" \
  --device pixel --path "$ANDROID_AVD_HOME/$avd.avd" --force <<< no
# A successful avdmanager exit is not proof the emulator can find the AVD.
ls -la "$ANDROID_AVD_HOME"
test -s "$ANDROID_AVD_HOME/$avd.ini"
test -s "$ANDROID_AVD_HOME/$avd.avd/config.ini"
grep -Fx "path=$ANDROID_AVD_HOME/$avd.avd" "$ANDROID_AVD_HOME/$avd.ini"
emulator="$sdk/emulator/emulator"
"$emulator" -list-avds | tee "$out/avd-list.txt" | grep -Fx "$avd"
"$emulator" -avd "$avd" -port 5554 -no-window -no-audio \
  -no-boot-anim -no-snapshot -wipe-data -gpu swiftshader_indirect -no-metrics \
  >"$out/emulator.log" 2>&1 &
emulator_pid=$!
cleanup() {
  "$adb" -s "$serial" emu kill >/dev/null 2>&1 || true
  kill "$emulator_pid" 2>/dev/null || true
}
trap cleanup EXIT
# Fail immediately if the emulator exits; wait only for a live process.
deadline=$((SECONDS + 360))
until [[ "$(timeout 10 "$adb" -s "$serial" get-state 2>/dev/null || true)" == device ]] &&
      [[ "$(timeout 10 "$adb" -s "$serial" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true)" == 1 ]] &&
      timeout 10 "$adb" -s "$serial" shell cmd package list packages >/dev/null 2>&1; do
  if ! kill -0 "$emulator_pid" 2>/dev/null; then
    echo "Emulator exited before boot" >&2
    tail -80 "$out/emulator.log" >&2
    exit 1
  fi
  if (( SECONDS >= deadline )); then
    echo "Emulator boot timed out" >&2
    tail -80 "$out/emulator.log" >&2
    exit 1
  fi
  sleep 3
done
[[ "$("$adb" -s "$serial" shell getprop ro.kernel.qemu | tr -d '\r')" == 1 ]]
# Tests use synthetic local SQLite only; don't start the activity or enroll.
"$adb" -s "$serial" shell svc wifi disable
"$adb" -s "$serial" shell svc data disable
if [[ "$upgrade_pair" == true ]]; then
  args=(--pair "${ZALGPS_UPGRADE_PAIR:-beta6-beta7}")
  case "${ZALGPS_UPGRADE_CREDENTIAL_CHECK:-false}" in
    true) args+=(--credential-check) ;;
    false) ;;
    *) exit 1 ;;
  esac
  /usr/bin/python3 tool/run_android_signed_upgrade.py "${args[@]}"
  exit 0
fi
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

# Observe the real standard-device restrictions and test synthetic Bundle
# decoding. Do not provision a device owner or apply any system policy.
timeout 180 "$adb" -s "$serial" shell am instrument -w -r \
  -e class org.traccar.client.ManagedFieldRestrictionsTest \
  org.traccar.client.test/androidx.test.runner.AndroidJUnitRunner \
  | tee "$out/managed-policy-instrumentation.txt"
python3 tool/verify_android_journal_result.py --managed-policy "$out/managed-policy-instrumentation.txt"


# Only after all baseline tests have passed.
./tool/run_android_journal_process_death.sh
./tool/run_android_journal_process_death.sh insert
./tool/run_android_journal_process_death.sh discard

# Launch the real debug app only after the isolated journal gates pass.
/usr/bin/python3 tool/run_android_ui_smoke.py

if [[ -n "$signed_apk" ]]; then
  # Recheck the isolated target immediately before any uninstall. Never
  # remove an app on a physical phone or reuse debug-signed app data.
  [[ "$("$adb" devices | awk 'NR>1 && NF {print $1}')" == "$serial" ]]
  [[ "$("$adb" -s "$serial" shell getprop ro.kernel.qemu | tr -d '\r')" == 1 ]]
  [[ "$("$adb" -s "$serial" shell settings get global airplane_mode_on | tr -d '\r')" == 1 ]]
  [[ "$("$adb" -s "$serial" shell settings get global wifi_on | tr -d '\r')" == 0 ]]
  "$adb" -s "$serial" uninstall org.traccar.client.test
  "$adb" -s "$serial" uninstall org.traccar.client
  "$adb" -s "$serial" install "$signed_apk"
  /usr/bin/python3 tool/run_android_ui_smoke.py --signed
  grep -Fx 'ui_smoke=PASS' "$out/signed-apk/ui-smoke.txt"
  [[ "$(sha256sum "$signed_apk" | cut -d' ' -f1)" == "$signed_sha" ]]
  printf '%s\n' "$signed_sha" > "$out/signed-apk/apk.sha256"
fi
