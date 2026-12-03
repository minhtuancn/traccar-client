#!/usr/bin/env bash
# Requires the already-booted fresh GitHub-hosted emulator from the journal gate.
set -euo pipefail
[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]
cd "$(dirname "$0")/.."
adb="${ANDROID_HOME:?}/platform-tools/adb"
serial=emulator-5554
out="${RUNNER_TEMP:?}/zalgps-journal"
package=org.traccar.client
class=org.traccar.client.ConfigIntentProcessDeathTest
runner="$package.test/androidx.test.runner.AndroidJUnitRunner"
case "${1:-committed}" in
  committed)
    stage_test=stageAndHold; stage_phase=stage
    recover_test=recoverInNewProcess; recover_phase=recover
    prefix=process-death; verify_flag=--process-death ;;
  insert)
    stage_test=holdUncommittedInsert; stage_phase=insert
    recover_test=recoverUncommittedInsert; recover_phase=recoverInsert
    prefix=uncommitted-insert; verify_flag=--uncommitted-insert ;;
  discard)
    stage_test=holdUncommittedDiscard; stage_phase=discard
    recover_test=recoverUncommittedDiscard; recover_phase=recoverDiscard
    prefix=uncommitted-discard; verify_flag=--uncommitted-discard ;;
  *) echo "Unsupported journal fault scenario" >&2; exit 2 ;;
esac
[[ "$("$adb" devices | awk 'NR>1 && NF {print $1}')" == "$serial" ]]
[[ "$("$adb" -s "$serial" shell getprop ro.kernel.qemu | tr -d '\r')" == 1 ]]
nonce="$(python3 -c 'import uuid; print(uuid.uuid4().hex)')"
mkdir -p "$out"
marker="files/test-process-death-$nonce.ready"
# Stage the chosen synthetic scenario and wait for an explicit kill.
timeout 150 "$adb" -s "$serial" shell am instrument -w -r \
  -e class "$class#$stage_test" -e journalNonce "$nonce" -e journalPhase "$stage_phase" \
  "$runner" >"$out/$prefix-stage.txt" 2>&1 &
stage_pid=$!
cleanup() {
  kill "$stage_pid" 2>/dev/null || true
}
trap cleanup EXIT
deadline=$((SECONDS + 60))
old_pid=
until [[ "$old_pid" =~ ^[1-9][0-9]*$ ]]; do
  if ! kill -0 "$stage_pid" 2>/dev/null || (( SECONDS >= deadline )); then
    cat "$out/$prefix-stage.txt" >&2
    echo "Stage did not reach durable readiness" >&2
    exit 1
  fi
  old_pid="$("$adb" -s "$serial" shell run-as "$package" cat "$marker" 2>/dev/null | tr -d '\r' || true)"
  sleep 1
done
# Confirm the stage process is still alive before forcing it to stop.
"$adb" -s "$serial" shell pidof "$package" | tr -d '\r' | tr ' ' '\n' | grep -Fx "$old_pid"
printf 'staged_pid=%s\n' "$old_pid" | tee "$out/$prefix-host.txt"
"$adb" -s "$serial" shell am force-stop "$package"
deadline=$((SECONDS + 20))
while "$adb" -s "$serial" shell pidof "$package" >/dev/null 2>&1; do
  (( SECONDS < deadline )) || { echo "Process did not stop" >&2; exit 1; }
  sleep 1
done
echo 'stage_process_stopped=true' | tee -a "$out/$prefix-host.txt"
# The stage invocation is intentionally interrupted. Never count it as a pass.
deadline=$((SECONDS + 15))
while kill -0 "$stage_pid" 2>/dev/null; do
  (( SECONDS < deadline )) || { echo "Stage instrumentation did not exit" >&2; exit 1; }
  sleep 1
done
wait "$stage_pid" || true
timeout 90 "$adb" -s "$serial" shell am instrument -w -r \
  -e class "$class#$recover_test" -e journalNonce "$nonce" -e journalPhase "$recover_phase" \
  "$runner" | tee "$out/$prefix-recover.txt"
python3 tool/verify_android_journal_result.py "$out/$prefix-recover.txt" \
  "$verify_flag"
