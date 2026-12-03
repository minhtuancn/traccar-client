#!/usr/bin/env bash
# Disposable GitHub-hosted simulator. No physical devices or production app.
set -euo pipefail
[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]
[[ "$(uname -s)" == Darwin ]]
cd "$(dirname "$0")/.."
out="${RUNNER_TEMP:?}/zalgps-ios-preview"
mkdir -p "$out"
app="$PWD/build/ios/iphonesimulator/Runner.app"
[[ -d "$app" ]]
bundle="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")"
[[ -n "$bundle" ]]
# Create a dedicated simulator using an available iPhone/runtime pair.
selection="$(xcrun simctl list devices available -j | python3 -c '
import json,sys
data=json.load(sys.stdin)["devices"]
for runtime,devices in reversed(list(data.items())):
    if "iOS-" not in runtime: continue
    for device in devices:
        kind=device.get("deviceTypeIdentifier","")
        if device.get("isAvailable") and ".iPhone-" in kind:
            print(kind+" "+runtime)
            sys.exit(0)
sys.exit("No available iPhone runtime")
')"
read -r kind runtime <<< "$selection"
udid="$(xcrun simctl create "ZalGPS-CI-Preview" "$kind" "$runtime")"
[[ "$udid" =~ ^[0-9A-Fa-f-]{36}$ ]]
cleanup() {
  xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
  xcrun simctl delete "$udid" >/dev/null 2>&1 || true
}
trap cleanup EXIT
xcrun simctl boot "$udid"
xcrun simctl bootstatus "$udid" -b
xcrun simctl install "$udid" "$app"
data="$(xcrun simctl get_app_container "$udid" "$bundle" data)"
[[ -d "$data" ]]
marker="$data/tmp/zalgps-preview-ready.json"
for appearance in light dark; do
  xcrun simctl ui "$udid" appearance "$appearance"
  rm -f "$marker"
  SIMCTL_CHILD_ZALGPS_DIAGNOSTICS_PREVIEW=1 xcrun simctl launch "$udid" "$bundle"
  deadline=$((SECONDS+90))
  while [[ ! -s "$marker" ]]; do
    if (( SECONDS >= deadline )); then
      echo "Preview marker missing ($appearance)" >&2
      exit 1
    fi
    sleep 2
  done
  python3 - "$marker" "$appearance" <<'PY'
import json,sys
with open(sys.argv[1]) as f:
    result=json.load(f)
assert result == {
    "nativeDiagnosticsValidated":True,
    "frameCompleted":True,
    "appearance":sys.argv[2],
    "syntheticTrackingAndTransport":True,
}, "Incorrect preview observations"
print("native_diagnostics_validated=true appearance="+sys.argv[2])
PY
  cp "$marker" "$out/$appearance.json"
  xcrun simctl io "$udid" screenshot "$out/dashboard-$appearance.png"
  test -s "$out/dashboard-$appearance.png"
  xcrun simctl terminate "$udid" "$bundle"
done
printf '%s\n' 'simulator_preview=PASS' 'tracking_and_transport=synthetic' 'production_sdk_not_initialized=true' > "$out/result.txt"
(cd "$out" && shasum -a 256 dashboard-*.png *.json result.txt > SHA256SUMS)
