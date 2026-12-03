# P2 Android apply gate — implementation plan

The existing SettingsScreen writes SharedPreferencesWithCache one field at a
time, then GeolocationService.setConfig applies base SDK config followed by
EnhancedTrackingService.apply. These calls are not one atomic transaction.
Do not wire the remote review directly to those setters or treat a completed
method call as a durable applied ACK.

## Readback

Client 3c5aab2 adds getConfiguredSettings on the existing enhanced tracking
bridge, returning only the nine reviewed base settings from the pinned SDK.
Dart checks complete keys, exact types, local value compatibility and every
requested value. No network, persistence or apply is connected. SDK
LocationConfig.effective in pin 528bb32a sets distance/interval to zero for
highest accuracy, and interval to zero when distance is positive. Therefore
configured intervals are not promises of observed GPS cadence. Adaptive
profiles may also alter effective sampling. Measure field behavior separately.

## Next implementation slice

1. One local configuration owner shared by manual edits and authorized remote
   review. Preserve the legacy settings until migration is verified. Do not
   add a competing writer or change watchdog, identity, queue or permissions.
2. Persist a scoped pending intent containing the exact reviewed fields,
   baseline, target, prior revision and scope generation in a transactional
   store; no credential or location payload. Test process interruption at every
   transition. The synthetic SQLite reference is not the Android store.
3. Serialize the actual mutation with manual settings and scope changes.
   Recheck local approval and current consent before mutation. Preserve
   non-reviewed fields. Initially restrict apply to an explicitly stopped
   authorized test tracker; never stop or start it automatically. Verify the
   pinned SDK update path and stopped-state preservation before enabling.
4. Read back all nine configured settings and compare the reviewed target.
   Also verify identity/URL/queue/tracking invariants locally without exporting
   private values. Unknown readback fails closed. A mismatch, interrupted apply
   or persistence failure is recovery-required, not success.
5. Recovery must not blindly overwrite manual edits or apply an old scope.
   Retain known-good values and present a local recovery choice if state is
   ambiguous; never restart tracking. Only a durable verified commit can
   enqueue an applied ACK, with idempotent delivery scoped to that revision.
6. Require isolated Android integration tests and physical acceptance before
   wiring any live management API. No change to the immutable beta.6 candidate.

This is a design gate; actual journal storage, SDK mutation, crash recovery
and ACK delivery are unimplemented. Five Dart readback tests await CI.

## Native pending journal increment

Client a0a1ae8 introduces an isolated Android SQLiteOpenHelper journal,
ConfigIntentJournal. It stores a single scoped pending intent (full nine-field
baseline and allowlisted partial patch), with an increasing target revision.
It rejects a second pending intent rather than replacing it, validates data
when reading, and supports explicit discard only when the expected record
matches. No preferences, SDK mutation, startup recovery, MethodChannel
exposure or ACK is connected. The caller must provide actual scope/consent and
serialize with all local writers before staging. Do not use the journal as
authorization. A pending record on startup means recovery required, not
permission to resume a mutation or start tracking.

Three local Python tests exercise the exact native table DDL for uniqueness,
revision/size constraints, rollback and reopen. These are SQLite schema tests,
not Android instrumented tests of Kotlin validation, lifecycle or crash
durability. Hosted compilation and real Android journal/recovery tests remain
required. No automatic discard/overwrite or applied ACK.

## Recovery classifier checkpoint (2026-11-30)

At b1995abb the read-only Dart classifier and native journal instrumentation
compile passed hosted CI. It distinguishes unchanged, target observed, divergent,
changed scope, active tracker and invalid inputs. Missing or malformed readback,
invalid scope/revision and corrupt persisted data must fail closed. No outcome
authorizes automatic rollback, apply, discard, ACK or tracking restart.
Run the isolated Android journal tests on a disposable emulator before the
next integration gate; helper reopen is not a full process-death test.
The physical beta.6 upgrade and Stop/reboot/queue tests remain independent.

## Isolated process-death harness — baseline verified, new test pending

The next local increment adds a dedicated instrumented test class using a
random synthetic journal filename. After a durable stage and readback, the
test leaves SQLite open and writes a PID readiness marker. The host confirms
the process is alive, force-stops only the disposable emulator app, confirms
the process stopped, and runs recovery in a different process. Recovery checks
the exact pending record and matching-discard rules before removing only the
synthetic database. The deliberately interrupted stage is not counted as a
passing instrumentation test. The recovery runner must report the exact test.

This proves persistence across process termination AFTER the committed
journal stage if the hosted run passes; it does not establish interruption
during SQLite commit, power-loss durability, actual SDK mutation, consent
or tracking invariants. No production apply/ACK is wired. The existing six-test emulator gate passed at e905a32; the new process-death
test is now integrated into the PR workflow but still requires execution.

## P2.7 first local write-owner increment

P2.6 passed at b361aff (see BUILD_STATUS). ConfigurationWriteGate now queues
existing main-isolate settings writes and QR/deep-link/managed parameter
application through one ConfigurationService owner, holding ownership across
preference and SDK calls. Manual enhanced-only changes retain their previous
SDK path. Identity comparison for manual edits occurs inside the queue.
Errors propagate to callers and do not poison subsequent work. Enrollment finalization rechecks identity and eligibility inside the same
queue and retains metadata writes there; network I/O remains outside. Startup
initialization, tracking Start/Stop,
native/background writers and durable journal integration remain separate
gates; this FIFO is not atomic persistence or cross-isolate mutual exclusion.
No new remote apply, ACK or auto tracking operation is introduced. Tests for
the new Dart owner require hosted Flutter CI and existing UI field acceptance.

### Start/Stop main-isolate coordination increment

The same FIFO now coordinates existing local Start calls. Do not silently
replay Start behind a busy write or Stop. Stop bypasses the write queue;
subsequent writes wait for outstanding Stop operations. If an already-running
Start races Stop, the owner repeats Stop after Start completes, before a new
Start or write can enter. Errors remain visible to callers. This is limited to
one Dart isolate, does not interrupt native calls, and does not prove a
stopped tracker cannot emit positions in an in-flight race. Background FCM,
watchdog, explicit single-position/SOS and native SDK behavior require
separate verification. No new tracking command or remote apply is enabled.

### P2.8 interrupted journal transaction increment

The emulator now additionally stages a journal insert within an uncommitted
outer SQLite transaction, and separately discards a committed pending record
within another uncommitted outer transaction. The host confirms each process
is alive, force-stops only the synthetic emulator package, then verifies the
exact expected recovery test in a new process. Insert must roll back to
empty; discard must roll back to the original intent. This is a test of
SQLite transaction rollback, not an atomic commit across preferences, SDK
and journal, nor a simulated power failure. No production hooks are added.
Native watchdog checks persisted SDK enabled state; FCM background initializes
its own tracker and Dart isolate. Both remain outside the main-isolate write
owner and can race its observations. Keep remote apply disabled until these
paths, explicit consent/scope and durable commit are covered.

### P2.8 reference transaction coordinator (local increment)

An unwired Dart coordinator with an injected synthetic port exercises the
order: explicit review, full nine-field baseline equality, stage, recheck
scope/stopped/protected state, write preferences, readback, write SDK,
readback. Failure after a stage attempt is recovery-required even if the
stage response is lost; the coordinator never clears a pending record or
commits a revision/ACK. A no-op never stages. Fake port tests cover partial
writes, existing intent, revoked scope, missing fields, and unrelated edits.
This is not an Android adapter; the main-isolate gate does not yet own FCM,
watchdog or native writers. Do not call this from the application until an
actual durable adapter and all-writer ownership are independently verified.

### Real Android diagnostic increment

At 0124e51, all nine executed journal/recovery tests passed. The next
increment exposes only a read-only journal status via the existing Android
bridge and Status screen. A missing database is explicitly absent, an
existing empty database is empty, a validated record is pending, and
unreadable/invalid data is unknown. These are point-in-time observations,
not permission to apply, clear, commit, restart tracking or send an ACK.
The inspection does not initialize a missing journal and uses the native
read-only open mode on existing databases. No raw configuration or identity
is exposed. The coordinator remains unwired until cross-isolate/native
ownership, durable revision and protected-state checks are implemented.
Go V2 control-plane APIs remain gated by CTRL-01, AUTH-01, API-01 and CTRL-02.
Do not create a duplicate long-lived provisioning/config service.

### Persisted settings versus SDK diagnostic

8b3cae8 passed actual journal inspection and all three recovery scenarios.
The next runtime increment compares the nine persisted Android preference
values against native configured SDK values. It uses a separate uncached
read of the same preference backend, repeats the read, and rejects an
observation if the main-isolate operation generation changes. Missing legacy
preferences remain unknown rather than silently filled with defaults.
This diagnostic cannot prove atomicity across background/native writers or
the absence of ABA changes. No values are exported, no automatic repair,
no configuration applied ACK, and no tracking mutation is introduced.
