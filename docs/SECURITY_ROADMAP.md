# Client security and enterprise roadmap

## P0 — local credential and command boundary

Development only, not a released change. Password migration now copies legacy
SharedPreferences or legacy Secure Storage credentials into a versioned Secure
Storage key, verifies the copy, then removes legacy values. Conflicting values
or storage failures deny protected actions. The UI remains available for local
Stop even if credential storage fails. The current password is required to
change it. Five incorrect submissions cause a 30-second in-process lockout;
this is not persistent across process restart. Secure Storage protects the
credential at rest; a salted slow verifier and persistent rate limiting remain
future hardening. Do not store or log credential values in evidence.

Legacy FCM mutations (positionSingle, positionPeriodic, positionStop,
factoryReset) and token registration are disabled in this increment: the
current command channel has no scoped application authorization or replay
protection. This intentionally changes compatibility for remote commands,
not local tracking, queue upload, explicit Stop or notification visibility.
Restore individual commands only after reviewed V2 authentication/consent.
Deep-link Start requires local authentication and explicit confirmation;
external Stop requires confirmation, local Stop remains available. Quick
Action Start requires authentication. Configuration QR requires authentication
and confirmation. Strict imported configuration validation, authorization at
the write owner, managed-policy enforcement and session expiry remain open.

## P0 — defaults

Fresh-install and enhanced defaults use TrackingDefaults. Historical missing
key fallbacks remain explicit and unchanged for existing installations.
No reset, ID regeneration, queue deletion or version promotion was added.

## P1/P2 — follow-up gates

- [ ] Negative tests of every local/managed/remote write path, including
  competing authentication prompts and OS lifecycle transitions.
- [ ] Salted password verifier, durable throttling, credential recovery flow.
- [ ] Strict QR/deep-link field validation and preview; local vs managed policy.
- [ ] Material 3 navigation, explicit status, accessibility, EN/VI help.
- [ ] User-reviewed profiles and onboarding; no auto start.
- [ ] Read-only enterprise policy observation, deny unauthorized writes at
  service boundary; separate standard/BYOD/company-owned device tests.
- [ ] Android Enterprise/MDM integration only on authorized managed devices.
  Preserve OS privacy indicators, permissions and local emergency controls.
- [ ] iOS native diagnostics and simulator screenshots; no signed distribution
  until bundle ownership, Apple signing and TestFlight are available.
- [ ] Go V2 scoped per-installation credentials, RBAC, consent/revoke,
  signed/replay-protected policy, audit, durable verified apply/ACK.
  Blocked until AUTH-01/API-01/CTRL-02 are implemented and accepted.

## Strict configuration import increment (2026-12-01)

Android Build 46469780297 and Flutter Analyze 46469780123 passed at
ee5d373; iOS job 46469780333 was cancelled. The new import path accepts
org.traccar.client://config or an HTTPS URI with exactly the existing
ingestion endpoint. Only nine bounded tuning fields from RemoteConfigPolicy
are allowed. Repeated parameters, unknown keys, credential-like URL
userinfo, fragments, invalid values and proposed identity or server changes
are rejected. Unchanged ID/URL may be repeated but are not written.
Local authentication and explicit old-to-new value review precede apply.
The serialized write path revalidates the allowlist, identity, reviewed
baseline and stopped state. No automatic Start or remote ACK is added.

Legacy managed payload auto-application is temporarily disabled in this
development branch until the MDM policy/ownership gate exists. This is an
intentional compatibility restriction: existing production remains unchanged.
The strict import bounds are narrower than individual manual settings;
for example zero heartbeat and highest accuracy remain manual options.
The reviewed import is not a durable atomic SDK transaction and does not
establish native/cross-isolate ownership or a complete authorization boundary.
The public review model is not a security capability token. Session expiry,
single-use authorization, managed field locks, identity migration/queue
preservation, durable recovery and signed device acceptance remain open.
Four new pure Dart tests await CI. No production enrollment or tracking test.

## Local admin grant increment (2026-12-01)

3a551fc passed Android Build 46479182357 and Flutter Analyze 46479182468.
iOS 46479182505 was cancelled; no iOS acceptance for that head.

Settings, reviewed import and password replacement now require a scoped
in-memory AdminGrant issued after PasswordService authentication. Grants
expire after three minutes using a monotonic clock, with no sliding renewal.
The write owner checks Settings authorization when a queued write starts.
Import and password grants are consumed once. Hidden/paused/detached
lifecycle transitions invalidate existing grants and in-flight login;
resuming does not restore old grants. Leaving Settings revokes its grant.
Password replacement revokes all outstanding grants. Settings requests
fresh authentication when its grant expires. Local Stop remains independent.

Six new tests cover scope, issuer, expiry, background invalidation,
single-use, revocation and expiration while queued. Hosted CI is pending.
This is not an OS/native security boundary or server authorization.
Devices without a configured local password still allow local access.
Grants do not cancel an already-started SDK/storage transaction and
do not implement a complete role policy, persistent rate limiting or
password hashing. Enrollment, Start, identity migration, diagnostic log
access, native/cross-isolate enforcement and MDM policies still need
separate acceptance. Do not claim full enterprise lock-down.

### Scoped authorization CI checkpoint

6749aa6 passed Android Build 46540914707, Flutter Analyze 46540914722
and unsigned iOS Build 46540914700. This establishes compilation and
automated regression results, not native enforcement or physical
device upgrade acceptance. The appearance preference is separate
from administrator-controlled GPS configuration.

### Preset boundary

Local presets reuse the strict allowlist and reviewed import write owner.
Only five tuning keys are proposed. They cannot change identity, destination,
consent, buffering or tracking enablement. Batch/Offline needs existing
buffering. This does not establish atomic SDK rollback, cancellation of an
already-started write or native policy enforcement. No enterprise policy
or remote writes enabled.

### Android configuration policy boundary

OS-delivered boolean field locks are read fresh at the local configuration
write owner and enrollment preflight/finalization. Invalid or unavailable
Android observations deny edits. The grant is checked again after the
policy observation for manual edits. No automatic managed value writes,
remote commands, permission changes or Stop controls are introduced.
iOS reports unsupported (local authentication remains). Owner flags
describe ZalGPS only; do not infer an external DPC's identity or global
management coverage. There is no durable atomic policy/write transaction,
policy-generation revocation, native enforcement, signed server policy or
verified physical MDM scenario yet. Five Dart tests and native build await CI.

### Native policy regression correction

Use UserManager.KEY_RESTRICTIONS_PENDING, as documented in
https://developer.android.com/reference/android/os/UserManager#KEY_RESTRICTIONS_PENDING.
Extract and test the same Bundle parser called by the production bridge.
Keep pending/invalid observations fail closed; do not remove the guard to
make builds pass. New native tests use synthetic Bundles and read-only
standard-emulator observation. Actual authorized MDM policy delivery,
policy/write atomicity and native enforcement remain unverified.

### Credential loss detection checkpoint

Protect migration and explicit changes with a non-secret expected-record
marker in the existing preference backend. The secure credential copy
and marker must be confirmed before deleting legacy records; both
legacy deletions are independently read back. Expected-but-missing
secure record rejects local authentication; authorized password disable
uses an explicit empty record. This guards record loss when the marker
survives, not a hostile OS, simultaneous store loss, malicious rollback,
or a transaction across the two stores. Interrupted writes may fail
closed and require supported recovery. No new remote reset or bypass.
Existing password is still recoverable plaintext inside OS Secure
Storage; KDF verifier, durable retry limit and physical migration are
next gates. New Dart tests await CI.

### P0 local password verifier migration

Use package:cryptography PBKDF2-HMAC-SHA256, 600,000 iterations,
128-bit CSPRNG salt, 256-bit digest, fixed version/work factor and
canonical bounded record format. KDF runs in a Dart isolate and digest
comparison traverses all 32 bytes. No password is included in the new
record. Store the verifier inside OS Secure Storage under a distinct
v2 key; preserve a separate non-secret expected-record marker. A
passwordless state after explicit disable has its own record. Fresh
passwordless installs remain unchanged.

The migration first uses the verified v1 migration path, writes and
reads back the v2 verifier, verifies any surviving old plaintext copies
against that verifier, persists and re-reads both markers, then deletes
old copies with readback. Retry on partial cleanup; mismatch, missing
expected record, invalid format or storage errors deny authentication.
The v1 expected marker is retained for marker-aware downgrade versions;
older builds that ignore it are not covered. Do not downgrade/clear
data to recover credentials. No remote password reset. Stop unchanged.

Ten tests cover fresh/disabled states, migration/reopen, write/marker/
deletion failures, conflicting and missing data, salt/record validation
and one 600,000-round known-answer fixture independently calculated
using Python hashlib. CI and phone performance/secure-storage migration
remain unverified for this increment. PBKDF2 chosen for maintained
portable library availability, not a FIPS certification. OWASP prefers
Argon2id generally and lists PBKDF2-HMAC-SHA256 at 600,000 iterations:
https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html
API: https://pub.dev/documentation/cryptography/latest/cryptography/Pbkdf2-class.html

No claim of tamper-proof storage, memory zeroization, cross-store
atomicity or protection against simultaneous store erasure. Credential
derivation in an isolate does not eliminate all transient plaintext in
memory. Persistent retry throttling, scoped Start/Enrollment and physical
upgrade remain open gates.

### Persistent local retry budget

fe4fd90 PBKDF2 migration passed Android, Analyze and iOS hosted
workflows. Replace the process-only counter with a strict versioned
Secure Storage budget and independent non-secret expected marker.
Persist and read back an attempt reservation before KDF; canceling a
dialog before submission consumes nothing, but interruption after
reservation cannot refund it. Fifth submitted attempt is allowed;
further attempts wait 30 seconds. Successful comparison in the current
foreground session resets the budget before a grant is returned.
Invalid/missing expected record, failed write/readback and backwards
wall-clock movement deny authentication. Same-process monotonic
cooldown protects against forward wall-clock jumps while alive.
Clock manipulation across process restarts, store erasure/rollback,
rooted devices and multi-isolate writers are not a trusted security
boundary. The cooldown starts at reservation, not KDF completion.
Do not clear data to recover access; explicit Stop is unchanged.
Ten regression tests added; latest CI and physical process-death,
storage behavior and timing acceptance pending.

### Scoped Start and Enrollment

5181274 Android 46768634842 and Analyze 46768634966 PASS; iOS
46768635022 cancelled. Extend local grants with Start and Enrollment
scopes. Home, deep link and Quick Actions Start paths require a
single-use grant at SDK dispatch. Capture Stop epoch before confirmation
or authentication; reject a prior intent after any Stop. Explicit Stop
revokes pending local grants and remains credential-free, including an
explicit Stop button when tracking status is unknown. In-flight native
Start retains the existing Stop-reassertion mechanism; this is not
native cancellation.

Enrollment code review precedes authentication; serialize concurrent
enrollment requests in the main isolate. Check grant and managed policy
before dispatch, recheck identity, stopped state, Stop epoch and grant
after the network response inside the write owner, consume once before
local mutation. Expired or revoked grant refuses finalization; server may
already have consumed a code, requiring separately authorized recovery.
No automatic retry, no remote reset, no new server contract. No guarantee
of atomicity across remote acceptance and local storage or between
SDK calls. Existing explicitly requested single-position and SOS flows
unchanged; native watchdog and cross-isolate work remain outside this
local authorization boundary. Three new unit regression tests; native
runtime and physical verification pending.

### Android journal hold

At explicit Start and local configuration mutation boundaries, require
an observed absent or empty journal. Pending or unavailable fails
closed; timeout is bounded and late native responses cannot authorize
the abandoned operation. Repeat checks before enrollment dispatch and
finalization; grant is rechecked after asynchronous observations.
No automatic rollback, discard, data reset or journal creation.
Existing explicit Stop is never gated. This is not an atomic
cross-isolate/native lock, does not stop existing tracking, does not
change startup SDK initialization or manual SOS/one-shot location,
and has no iOS journal equivalent. Do not stage live intents until
startup/SDK/watchdog ownership, protected identity/queue invariants,
durable commit/recovery and operator acceptance are verified.

### Protected Settings visibility

Product owner requires configuration layers to be absent from the UI
while authorization is missing, expired or revoked, not merely
disabled controls. A grant-gated subtree builds settings only while
the three-minute grant is valid; an exact-expiry timer and issuer
notifications replace it with a minimal lock screen. A private
navigator owns settings editors, QR and review dialogs; invalidation
removes the subtree. Owned dialog routes complete pending dialog
futures as cancellation on disposal. No automatic grant renewal or
replay of the prior edit. Import review uses a separately gated
dialog, including deep-link entry. Home no longer displays the server
URL even on passwordless installs. Password change, Stop, and
background/hidden/detached transitions revoke grants. Existing
tracking and the credential-free Stop path remain independent.
This is app-layer visibility, not a platform screenshot/recents
protection guarantee. Read-only operational ID, diagnostics and logs
are not converted into administrator-only screens in this increment.
Native OS lifecycle/camera permission behavior and actual device
privacy acceptance remain pending.

### Technical log visibility

Pinned SDK source inspection found raw log messages may contain URL,
device ID and coordinates. Public status no longer retrieves raw logs.
Separate logs grant protects technical screen and operations; deletion
requires explicit in-page confirmation. Share is an explicit admin
action; exported data is sensitive and cannot be recalled once handed
to the OS. No claim of native log redaction, screenshot/recents
protection, memory zeroization or cancellation of a native operation
already dispatched. SDK queue and configuration are not cleared.
Native startup/watchdog/queue ownership review remains a blocker to
live journal staging; no automatic rollback or remote apply/ACK.

### Policy observation visibility

Public read-only policy screen reports observation/ownership and total
observed locks without listing individual settings fields. The details
subtree is gated by a separate short-lived local policy grant; manual
lock, expiry and revocation remove it. Field labels are allowlisted
and localized; unexpected keys are never rendered verbatim. This
presentation is not an MDM enforcement change. Existing per-write
OS policy checks remain authoritative. Actual managed-device tests
and native journal ownership/recovery remain open.

### Explicit Stop under preference faults

Native Stop must dispatch independently of preference write success.
Watchdog cancellation is attempted after native completion, including
failure. Do not report native success when unconfirmed; show localized
cleanup warning when ancillary actions fail. Retain serialized Stop
ownership until dispatched work settles rather than releasing on a
timeout and allowing late cleanup to race a new Start. This does not
cancel a hung native call, prove persisted SDK state, stop in-flight
queue uploads, or guarantee watchdog/boot exclusion. No grant or
journal check on Stop.

### App-layer watchdog recovery boundary

Inspect journal before watchdog calls sharedTracker(), and again before
requesting service recovery. Pending/unknown hold automatic recovery
without discarding the journal; do not reschedule from that watchdog
tick. No journal check on user Stop. Existing SDK boot/service paths
and startup writes remain outside this observation; check/use races
remain possible. This is not native atomic recovery or a privacy
guarantee. No changes to OS permission controls.

### Startup configuration observations

Before Dart startup configuration writes, require absent/empty journal;
repeat before SDK initialization. Pending/unknown holds normal UI with
localized recovery guidance and an explicit Stop request. No auto
discard, retry, enrollment or Start from the hold screen. Existing
native boot/service behavior and SDK Stop reconstruction remain
outside the Dart observation boundary; no atomic exclusion claim.
Do not activate journal writers or remote apply/ACK until native
ownership and recovery are independently accepted.
