# Physical Android acceptance (P0/P3)

Use an explicitly authorized test device with the operator's knowledge and normal Android notifications. Do not interrupt deployed phones just to obtain evidence. Record only version, Android version, model, aggregate timing and pass/fail; exclude device IDs, coordinates and tokens.

| Test | Evidence required | Status |
| --- | --- | --- |
| Beta.4 to beta.5 upgrade | App works after upgrade | Operator confirmed |
| Identity/config/queue preservation | Compare before/after, no clear data | Pending |
| Existing-ID linking | Same identifier, no duplicate in dashboard | Pending |
| New-device enrollment | API count and on-device registration | One completed API enrollment; separate device evidence pending |
| GPS/history | Genuine history visible | Operator confirmed |
| Explicit Stop | Stop; verify no resumed tracking after reboot or watchdog | Pending |
| Ordinary reboot recovery | With tracking enabled, reboot with consent; inspect visible notification and sync | Pending |
| Offline queue | Record counts before/after short controlled outage and recovery | Pending |
| Stationary heartbeat | Confirm stale fix is not represented as fresh | Pending |
| Battery baseline | Measure battery drop, duration and profile on test device | Pending |

For battery comparisons use similar screen-on time, network and motion conditions; record starting/ending charge, hours, queue depth, profile, last successful sync and device power-saving setting. Compare battery percentage points/hour, not a projected runtime from a single reading. Keep the same app build when comparing settings. Do not disable Android protections or hide tracking indicators.

Diagnostics should never report stale values as fresh. Periodic refresh and manual refresh must not overlap; failed refresh should preserve last data and visibly mark it stale. No automatic changes to tracking settings or permissions during this diagnostic work.

## Candidate update installer acceptance (P1/P3)

On a separate authorized Android test phone, install the signed candidate with the normal installer. Check the official published-beta update source; confirm download is explicit and the second confirmation opens the Android installer only. Exercise missing install permission, network failure, low free space, mismatched SHA-256, wrong certificate/package, stale version, cancellation, and actual same-key upgrade. Verify tracking ID/settings/queue and visible notification are preserved after upgrade. Source-wiring tests and successful compilation alone do not establish installer behavior. The update feature adds REQUEST_INSTALL_PACKAGES for sideload use; any future Play-distributed variant needs a separate policy review and distribution-specific update path.

### Beta.6 field sequence (pending)

Use the exact authorized signed draft and verify SHA-256 against BUILD_STATUS. On an authorized test phone, record current beta.5 version, settings and queue count privately; upgrade without uninstall/clear data. Verify unchanged ID/settings/queue, visible notification, genuine GPS/history, explicit Stop and ordinary reboot recovery. Keep other phones on the working beta.5 while testing. The draft is intentionally excluded from update discovery: the beta.6 client cannot prove its own in-app upgrade by discovering itself. Test a newer compatible signed candidate via a separately approved test channel before declaring P1 end-to-end PASS. No real identifiers, location traces or credentials in Git.

### Automated same-key upgrade supplement

Run the existing Build workflow on the development branch with
run_upgrade_lab=true. This is an opt-in hosted offline emulator lab
for immutable beta.6 and beta.7 bytes, not a release or rebuild.
Verify independent apksigner certificate equality, exact pinned
SHA256/size/version/package, non-default setting persistence before
upgrade, adb install -r without uninstall/clear-data, unchanged
firstInstallTime and observed ID/URL/accuracy/distance/heartbeat.
Review zalgps-signed-upgrade-evidence/upgrade.txt; no raw ID or UI
tree retained. If draft/artifact access fails or evidence is missing,
mark BLOCKED/NOT VERIFIED, never fetch replacement unpinned bytes.
Actual GPS/queue, protected credentials, physical Samsung upgrade
and OS background behavior remain separate field gates.

For read-only CI access, use the immutable beta.6 original build
artifact 15289051844 from run 46209498063, not the draft download.
The artifact APK was independently byte-compared with the original
draft on shared500. If either pinned run or artifact is unavailable,
HOLD; do not publish the draft or increase token privileges.

### Offline upgrade lab accepted

Run 46637688010, artifact 15483176509: both pinned APK hashes,
certificate and version PASS; non-default distance persisted before
upgrade; adb install -r and firstInstallTime PASS; Device ID, URL,
accuracy, distance and heartbeat unchanged. Actual queue, GPS,
password migration and Samsung physical behavior remain unverified.
Do not represent this as approval to deploy beta.8 or production.

### Beta.8 lab preparation

Candidate version 10.2.0-beta.8+166 is artifact-only on signing-lab/beta.8.
Do not publish a draft to enable testing. First require exact successful
run and artifact identity, checksum, signer and package/version.
The upgrade harness can now accept a source-reviewed successor pair;
its command-line entry still runs only the original immutable pair.
Pin beta.8 size/digest only after independent download verification;
then add the exact run/SHA/artifact fetch and explicit opt-in mode.
Existing beta.7 bytes, original upgrade pair and field gates remain
unchanged. Synthetic metadata tests are not APK acceptance.

### Pinned beta.7 to beta.8 offline lab

Dispatch Build with run_upgrade_lab=true and upgrade_pair=beta7-beta8.
Fetch exact successful beta.8 attempt 2 and artifact 15697069693,
verify size, SHA256 and signer/package/version independently in hosted
emulator before installation. Original beta6-beta7 remains the default.
The new pair is authorized for disposable offline testing only.

### Beta.7 to beta.8 offline lab accepted

Run 47103626189 artifact 15715977978: pinned bytes, signer, package,
version, in-place install and five fields PASS. No queue, GPS or
password evidence yet. Run separate explicit credential_check=true
with beta7-beta8 pair on fresh offline emulator to verify migration
through normal UI. Synthetic random password stays in runner memory
and transient adb input; never log or upload password or UI tree.
Encrypted-record inspection, physical Samsung and queue/GPS still
separate acceptance. Preserve original signed artifacts.
