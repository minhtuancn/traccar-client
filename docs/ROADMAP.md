# ZalGps — parallel roadmap and handoff

Updated 2026-11-30. This is the current client/provisioning roadmap; the older resilient tracking plan records historical SDK work. See [BUILD_STATUS](BUILD_STATUS.md) for verified evidence and [CHANGELOG](../CHANGELOG.md) for implemented features.

P0–P3 development may proceed in parallel by operator direction. Release and deployment gates remain independent; no unverified runtime changes to production.

## Approved cross-repository architecture (2026-11-28)

The product owner approved a single Go V2 management API and Next.js dashboard in [ZalGPS-server](https://github.com/vietkeynet/ZalGPS-server). Read the authoritative [control-plane ADR](https://github.com/vietkeynet/ZalGPS-server/blob/0e633016a/v2/docs/client-control-plane.md), [V2 TODO](https://github.com/vietkeynet/ZalGPS-server/blob/feat/zalgps-v2-go/v2/TODO.md) and CTRL-01–CTRL-05. Server owns enrollment, config profiles/revisions/ack, release catalog, diagnostics and management UI; Client owns local consent, independent validation, GPS, queue, APK verification and normal OS installer. Existing Python/SQLite production provisioning remains unchanged; its isolated P2 prototype is a contract/test reference, not a competing permanent API. Coordinate schema and synthetic contract fixtures with CTRL-01 before adding any live config endpoint or automatic apply. Preserve beta.5 and existing IDs/history until explicit migration approval. P0/P1/P3 can continue independently. The earlier installer CI failure at 25db87e is historical. The verified PR #7 baseline 8b3cae8 passed Build and Analyze on 2026-11-30, including actual native instrumentation execution. Physical acceptance remains open; see BUILD_STATUS.

## P0 — close physical acceptance (beta.5 and signed beta.6)

- [x] PR #6 merged, Android CI passed, 17 provisioning tests passed.
- [x] Deploy existing-device linking backend; verify readiness and database integrity.
- [x] Signed beta.5 draft built; verify certificate and checksum.
- [x] Functional upgrade from beta.4 to beta.5 on a Samsung phone — operator confirmed normal operation.
- [ ] Confirm upgrade preserved ID, settings and queued positions without clearing data.
- [ ] Link its existing device ID and verify no duplicate.
- [ ] New-device enrollment on separate authorized fresh installation.
- [x] Genuine GPS delivery/history on beta.5 — operator confirmed.
- [x] Isolated HTTP integration: new/link retry after restart, no duplicates, invalid/expired code and upstream failure (23/23 total provisioning tests).
- [ ] Confirm explicit Stop, reboot recovery and queue preservation on a physical phone.
- [ ] Record evidence and promote the exact tested artifact (no rebuild).

P0 recheck: full APK download checksum verified; latest main CI green; live HTTPS health/readiness 200; malformed enrollment rejected.

P0 follow-up: operator reports successful use on two physical Samsung phones; backend independently confirms one completed new-device enrollment. Existing-device linking still has zero completed records. Operator initially confirmed one phone on beta.4 and one on beta.5, with history viewable for both; subsequently upgraded the remaining beta.4 phone and confirmed normal operation. Both now run beta.5. Real-device GPS/history and functional upgrade are operator-confirmed; explicit identity/configuration/queue preservation, existing-ID linking and remaining tracking acceptance checks are pending. Manual dashboard registration is not proof of API success. The operator must test on a physical phone. Do not fabricate GPS or create test devices in production without explicit authorization.

Automated acceptance: PASS at runtime candidate and main CI; release-integrity checks passed with real artifact and mocked draft creation. Physical-device acceptance remains the release gate. No new signed build is needed solely for documentation or test-only changes.

## P1 — in-app update check

Status: implemented in the parallel development branch: manifest generation, manual published-beta check, version-code comparison, bounded download, native archive identity/signature and SHA-256 checks, explicit download/install confirmations, and normal Android installer handoff. Exact beta.6 candidate CI and artifact verification passed (269c08a, run 46209498063). Physical Android upgrade and installer acceptance are pending; see BUILD_STATUS and FIELD_ACCEPTANCE. No background install; Android unknown-app install permission must be granted by the user. Public rollout remains gated by acceptance.

- Use published, non-draft releases from the fixed official fork repository; opt-in beta channel, compare Android version codes rather than timestamps or lexicographic versions.
- Use HTTPS, reject untrusted URLs/redirects, cap response/download size, handle network errors and no update without blocking startup.
- Bind update metadata to the specific APK, verify SHA-256 and the expected release signing certificate/application ID before presenting the Android installer. Validate package version and reject downgrades.
- User explicitly confirms installation using normal Android installation UI. No silent installation or bypass of OS policies.
- Cover malformed metadata, wrong package/signature, checksum mismatch, offline, downgrade, and valid signed upgrade in tests. Verify on physical Android before publishing.

## P2 — remote configuration

Status: independent server/client validation and isolated staging SQLite prototype implemented. The prototype tests per-installation random credentials, hashed storage, consent, revocation, ordered revisions and isolation. No production authentication integration, network endpoint, remote application or production deployment yet. Requires reviewed enrollment/link lifecycle and explicit informed consent. Do not treat a public device identifier as an authentication secret.

- Design a scoped authenticated per-installation channel and explicit administrator/device assignment with revocation, audit, and retry/rollback.
- Define versioned allowlisted tracking parameters with type/range validation, stale/replayed revision rejection, local safe defaults, and previous known-good config.
- Keep identity, server URL, enrollment credentials, tracking enable/disable, Android permissions and notification visibility outside automatic remote configuration.
- Apply only to the authorized installation without replacing its ID or losing queued positions. Show the user the source/status of configuration.
- Prototype against a fake/staging upstream; test authorization isolation and offline behavior before any production rollout.

## P3 — reliability and battery acceptance

Initial diagnostic refresh coalescing and stale-data warning implemented; see [field acceptance](FIELD_ACCEPTANCE.md). Real-device measurements and remaining gates are pending.

- Long-running stationary and motion tests, charging/Battery Saver profiles, Doze and OEM restrictions.
- Offline/Batch/Instant queue delivery, stale heartbeat protection, ordinary process/reboot recovery and explicit Stop persistence.
- Measure battery use, sync latency and queue integrity on actual target phones; document device model and OS without personal identifiers.
- iOS enhanced SDK integration remains a separate scope.

## Agent workflow

Read current source and CI evidence before making changes. Develop independent P0–P3 changes in parallel worktrees, consolidate compatible changes into a reviewed PR, and avoid speculative PRs. Work on shared storage, keep credentials and device data outside public repositories. Use immutable SDK pins, test exact SHAs, keep signed draft releases until physical acceptance. Never change unrelated services, bypass Android permissions, restart explicitly stopped tracking, or report unverified steps as passed.

### P2 local preference compatibility (review)

All nine current remote policy keys correspond to existing preference keys.
Base SDK uses accuracy, distance (metres), interval/heartbeat (seconds);
the Android enhanced bridge uses adaptive_tracking, sync_mode, sync_batch_size,
sync_batch_interval and heartbeat_max_age. Local UI supports additional values
such as highest accuracy and heartbeat disabled (0); the remote draft is
intentionally narrower. Do not normalize or overwrite these local values as a
side effect of enrollment, fetch or preview. The complete recovery snapshot may
require explicit choice when local settings are outside remote policy. Local
preview is pure/read-only and displays only the requested changed fields; no
automatic preference writes or SDK application. Production apply still requires
consent, conflict recheck, atomic persistence/recovery and server authorization.

### P2 transaction reference — next implementation gate

At 91d9a4e, tool/config_transaction_reference.py is an isolated synthetic
SQLite reference, not an Android persistence adapter. Its transaction rechecks
consent, scope generation, revision and all requested baseline values, then
commits a configuration snapshot and local receipt together. Injected failure
rolls back both; reopening preserves the committed state. The receipt is not
an applied ACK and must never be sent to a live server. All six reference
tests passed locally. Actual Android integration must coordinate existing
preferences and native SDK configuration, prevent concurrent local edits,
verify SDK application, recover after interruption and produce an applied ACK
only after durable verified success. Do not start tracking or alter identity,
ingestion URL, permissions, notifications or queue. Keep beta.6 immutable.

P2 next implementation gate: [Android apply and recovery plan](CONFIG_APPLY_GATE.md).
Native SDK readback (3c5aab2) verifies configured base settings only. Keep
configured/effective GPS cadence distinct; do not infer battery life or actual
sampling interval from stored config. Existing manual preference writes are
not atomic with SDK updates. Do not connect remote apply until one writer,
durable intent, conflict recheck and stopped-state/identity/queue preservation
are verified.

## Deployment-first checkpoint (2026-11-30)

| Work item | Evidence / current gate |
| --- | --- |
| P0 legacy provisioning public HTTPS | health/readiness 200 observed; physical enrollment/link evidence still incomplete |
| P1 signed beta.6 | verified immutable draft; on-device installer/upgrade pending |
| P2.1–P2.6 policy/readback/journal/recovery | development CI and isolated tests PASS; not field acceptance |
| P2.7 main-isolate write owner/Stop | hosted tests PASS; FCM/native watchdog not coordinated |
| P2.8 SQLite rollback and journal status | 8b3cae8, eight journal tests plus three recovery tests PASS on Android; real transaction adapter and durable revision/ACK incomplete |
| P2.9 Go V2 integration | BLOCKED by server AUTH-01/API-01/CTRL-02; no duplicate API |
| P3 real-device reliability | physical Stop/reboot/queue/battery checks pending |
| Preferences/SDK comparison | 3971c8e CI PASS; 8b8ef57 fresh-install Android UI PASS |
| Offline APK startup and UI screenshots | 8b8ef57 PASS, actual screenshots retained; physical device and signed upgrade pending |

Execution priority: verify new PR head, exercise existing signed candidate on
one authorized phone without uninstall or clear data, record field evidence,
and only then choose a new versioned signed candidate for post-beta.6 runtime
changes. Implement the actual durable native adapter and ownership gates in
parallel with the Server V2 authorization/API prerequisites. Do not publish
or promote a candidate to make a test pass. See DEPLOYMENT_RUNBOOK.

## Deployment priorities approved by operator (2026-11-30)

| Priority | Current status | Next acceptance |
| --- | --- | --- |
| 1. Android beta.7 on Samsung | BLOCKED: no connected physical Android in development host; signed lab artifact verified | Operator tests on one authorized phone |
| 2. Same-key upgrade and preservation | Certificate continuity PASS in lab; actual upgrade and data preservation NOT VERIFIED | Compare ID/settings/queue before and after, no uninstall or clear data |
| 3. iOS simulator and UI | Unsigned build PASS at 7ca6f88 (46461960095), artifact checksum verified | Isolated simulator UI runtime/screenshots still pending |
| 4. Dashboard and self-diagnostics | Android UI smoke PASS at 7ca6f88 (46461960026), 04-dashboard.png retained | Verify native iOS observations and physical usability |
| 5. SDK interface | Initial read-only TrackingDiagnosticsPort, Android adapter, shared base tracking state; full iOS native capabilities not implemented | Define/test capabilities before enabling platform-specific operations |
| 6. QR enrollment and profiles | Android activation QR implemented with explicit review, CI pending; profiles pending | Real camera test, profiles with review and validated settings ownership; iOS enrollment remains disabled |
| 7. Go V2 control plane | BLOCKED: server AUTH-01/API-01/CTRL-02 still TODO | Single authorized management API and staging contract tests |
| 8. Apple signing / TestFlight | BLOCKED: no Apple Developer membership/signing credentials supplied | Authorized bundle ID/team, Firebase/APNs, signing and physical acceptance |

Do not rebuild or overwrite the verified beta.7 lab artifact merely to include
post-candidate changes. New runtime changes require a new candidate version
and separate acceptance. No new PR is needed for these increments.

## Security-first product increment (operator approved)

See [TODO](../TODO.md) and [SECURITY_ROADMAP](SECURITY_ROADMAP.md).
The first P0 increment migrates local credentials into verified Secure Storage,
throttles incorrect submissions in process, gates deep-link/shortcut Start
and QR configuration, and disables unauthenticated legacy FCM commands/token
registration. Explicit local Stop remains available. Existing defaults are
centralized without changing historical missing-field behavior.
Strict import validation, service-level authorization, persistent throttling,
enterprise policies, UX redesign, profiles and help remain follow-up gates.
Signed beta.7 and production remain unchanged.

### 2026-12-01 P0 import checkpoint

ee5d373 Android Build and Analyze PASS, iOS cancelled. Strict QR/deep-link
tuning import and review implemented; CI pending. Managed auto-apply is
held until verified policy ownership. Keep explicit local Stop and existing
signed beta.7. Next: validate the new commit, close local authorization
and durable credential/recovery gaps, then Material 3 and reviewed profiles.

### P0 local authorization follow-up

Strict import 3a551fc passed Android and Flutter CI. Scoped grants are
implemented for Settings/import/password; new CI pending. Enrollment/Start,
persistent credential throttling and enterprise field-policy enforcement
remain open. UI redesign/profile work follows the accepted P0 baseline.

### P1 appearance

6749aa6 passed Android, Flutter and unsigned iOS CI. Shared Material 3
theme and persistent system/light/dark selector implemented with a
read-only Home state summary and adaptive width. New CI pending.
Next: verify actual light/dark UI, review profiles and onboarding,
then help center and verified enterprise field policy. Native iOS
runtime smoke, device acceptance, enrollment/start authorization and
persistent credential hardening remain open.

### P1 tracking preset increment (2026-12-01)

Six Android-only starter presets are available in Settings. Balanced uses
TrackingDefaults. Car/truck, motorcycle, walking, stationary and battery
saver are suggested initial values, not field-measured guarantees. The
preview is shared with the reviewed import workflow and is authenticated
with a single-use grant. Only interval, distance, heartbeat, accuracy and
sync mode are proposed; identity, endpoint, buffering and permission
settings are excluded. Stop is required and the write owner rechecks
identity, reviewed values and authorization; Batch/Offline with disabled
buffer is rejected. No auto Start or auto-application. Native atomic
apply/recovery and real device profile tests remain pending.
iOS preset UI is deferred until enhanced SDK parity is verified.

The new hosted Android smoke checks actual light/dark dashboard pixels
after toggling the disposable emulator OS theme while offline and retains
04-dashboard.png and 05-dashboard-dark.png. Manual app appearance selection
and persistence are not exercised by this smoke. No new UI evidence yet.
Next: accept CI, add onboarding and help, then enterprise field policy
and iOS runtime screenshot lane.

### P1 onboarding and help (2026-12-01)

096c585 and c416dc7 passed all Android, Flutter and unsigned iOS CI.
Android evidence 46544643502 includes light_palette_observed=true,
dark_palette_observed=true, dashboard_observed=true and ui_smoke=PASS.
Preset catalog tests passed; physical application, battery and native
atomic rollback remain unverified.

Optional getting-started guide and permanent Help icon are implemented
for Android/iOS. Eight localized EN/VI expandable topics cover enrollment,
permissions, profiles, explicit Start/Stop, offline queue, battery, privacy
and approved updates. The guide cannot start tracking, request permissions,
modify GPS settings or perform enrollment. Marking it read only changes
zalgps_guide_read_v1. No blocking startup wizard on upgraded installations.
iOS unsupported features are disclosed. Three widget tests and new CI
pending. Next: policy engine, read-only MDM ownership observation and
isolated iOS runtime evidence.

### P1 configuration policy checkpoint

dadf58e Android Build 46549862490 and Analyze 46549862601 PASS; iOS
46549862734 cancelled. Onboarding/help baseline accepted on Android CI.
Next increment: 16 Android OS-managed boolean field locks and read-only
policy diagnostics, checked at configuration write boundary and enrollment.
No automatic managed writes or location-control policies. New CI and real
managed-device acceptance pending. iOS enforcement not implemented.
Next: verify standard-device CI, authorized managed-device test harness,
iOS runtime UI evidence and native diagnostics.

### Policy correction and acceptance gate

d9b3da1 iOS Build PASS; both Android workflows failed at the same Kotlin
constant reference. Fixed with UserManager.KEY_RESTRICTIONS_PENDING and
isolated native parser tests. CI pending; do not promote or create a
new signed candidate until Android passes. Next: actual standard emulator
evidence, authorized managed-device acceptance, iOS diagnostics/runtime.

### P1 native iOS diagnostics checkpoint

d36160c Android and Analyze PASS, native restriction decoder 4/4 PASS,
offline dashboard palettes PASS. Actual managed-device test is BLOCKED.
iOS native diagnostics bridge implemented; new CI and simulator runtime
screenshots pending. Next: isolated simulator UI runtime test, then
immutable same-key Android upgrade evidence and signed candidate gates.

### Isolated iOS runtime checkpoint

Dedicated diagnostics preview target and hosted simulator capture lane
implemented, CI pending. Native channel data is real simulator
observation; tracking and HTTPS are synthetic. No production startup.
Next: accept both build and runtime evidence, then Android same-key
upgrade lab and beta.8 gates. Apple signing and field acceptance remain
blocked; do not promote the preview artifact.

### Runtime evidence and upgrade gate

a24e54a all three workflows PASS; isolated simulator native/light/dark
evidence and unsigned app checksums verified. Pinned beta.6 and
beta.7 original bytes verified. Opt-in hosted signed-upgrade lab
implemented and local parser tests PASS; actual upgrade pending.
Next: accept upgrade transcript, fix any lab or app regressions,
then harden credential persistence and Start/Enrollment authorization,
before beta.8 release candidate. Real-device and MDM gates remain.

### Signed upgrade and security checkpoint

Immutable beta.6 to beta.7 offline upgrade PASS 46637688010; five
configuration observations preserved. P0 record-loss guard and verified
legacy removal implemented, CI pending. Next: KDF/password verifier,
durable attempt limiter, scoped Start/Enrollment, transactional
configuration recovery, then beta.8 candidate gates. Physical device,
iOS latest-head CI, MDM and V2 integration gates remain.

### P0 verifier checkpoint

4a99f4c Android/Analyze PASS. Versioned salted PBKDF2 local
credential verifier implemented with migration/readback and regression
tests; new CI pending. Next accept CI, measure real-device latency
and credential migration, persistent retry limiter, scoped Start/
Enrollment and config recovery. Existing signed artifacts untouched;
beta.8 is not yet release-ready.

### Durable retry checkpoint

fe4fd90 all Android/Analyze/iOS workflows PASS. Persistent retry
budget implemented; new CI pending. Next accept CI, scoped
Start/Enrollment authorization and configuration recovery, then
beta.8 candidate gates. Real-device credential migration, OS process
death and clock behavior remain unverified.

### Scoped authorization checkpoint

5181274 retry budget Android/Analyze PASS, iOS cancelled.
Scoped Start/Enrollment implemented; latest CI and native runtime
pending. Next accept exact CI, review configuration transaction
recovery and field/upgrade gates before beta.8 candidate. Server
acceptance and local finalization are not a distributed transaction.

### Recovery preparation checkpoint

5362326 Android/Analyze/iOS PASS. Explicit Android configuration,
enrollment and continuous Start now require an observed clear journal.
New guard tests and localized message await hosted CI. No production
intent staging or automatic repair; next independently verify startup
and native writer ownership before wiring a durable adapter. Real
device recovery and beta.8 release gates remain.

### Settings visibility checkpoint

d6665e5 all Android/Analyze/iOS workflows PASS. Product-owner
requirement: protected settings are not rendered without a valid
grant. Lock screen, private editor navigator, grant-gated import
preview, hidden home URL and widget tests implemented. New CI and
physical UI acceptance pending. Full native transaction ownership,
recovery and beta.8 acceptance remain subsequent gates.

### P0/P1 checkpoint

Settings visibility widget tests and iOS PASS; Android runner lost
communication after build, runtime NOT VERIFIED. Protect raw logs
behind a separate grant while localizing public operational status
(P1 diagnostics polish). Continue independent P1 help/presets/UI
verification only; P0 full recovery, physical migration and latest
Android runtime remain open. No release gate waived.

### P1 guided diagnostics

Add a read-only What to check card based on explicit device observations.
Do not equate an unknown observation with failure or stopped tracking
with a defect; give optional system-setting guidance, not automatic
changes. Latest CI, physical validation and P0 recovery remain open.

### P1 policy UI checkpoint

338bad0 Android/Analyze and emulator evidence PASS; iOS exact-SHA
rerun requested. P1 policy details require separate authorization
and use localized field names. Continue CI and managed-device gates;
no release or full P0 recovery acceptance inferred from UI smoke.

### P1 policy refresh correction

Fix the CI-proven policy refresh regression before further UI expansion.
Retain all previous privacy gates and verify failure/overlap behavior.
Manual theme persistence remains a separate next acceptance task.

### P1 appearance acceptance

343614f Android/Analyze PASS. Add manual appearance persistence and
system-follow restoration to offline debug emulator smoke; current
signed beta.7 stays unchanged. Latest iOS simulator, real device and
P0 recovery gates remain open. New CI required before acceptance.

### Appearance accepted; Stop fault isolation

f2acd94 all three CI jobs PASS. Android explicit Light/Dark selection
survives force-stop and relaunch and System default resumes both OS
palettes. iOS synthetic preview is not full native startup acceptance.
Keep beta.8 release HOLD; fix explicit Stop dispatch independence
before a candidate signing lab. New CI and P0 native ownership gates
remain pending.

### P0 watchdog boundary

930486b Android/Analyze PASS 185 tests. App watchdog recovery now
checks journal before reconstructing SDK and before requesting service
start; new CI required. Native SDK startup/ownership and beta.8
signing/release gates remain HOLD.

### Startup safety increment

6e7e14f Android/Analyze PASS. Add restricted startup recovery screen
and pre-preference/pre-SDK checks; five new tests pending CI. Beta.8
signing remains HOLD pending exact candidate CI and native safety review.
