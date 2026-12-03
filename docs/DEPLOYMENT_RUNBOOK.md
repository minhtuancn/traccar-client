# ZalGps Client deployment-first runbook

Updated 2026-11-30. Existing Android/Traccar deployment remains operational;
this is an acceptance procedure, not production deployment approval.

## Artifact lanes

| Lane | Artifact | Permitted use |
| --- | --- | --- |
| Current working installs | Existing signed beta.5 or installed version | Keep stable while testing |
| Signed candidate | Immutable beta.6+164 draft | Normal same-key upgrade on one authorized test phone |
| Development | Exact CI-green PR #7 debug APK | Disposable emulator or separate lab installation only |
| Next signed candidate | New version and higher build code, after review | Authorized field acceptance before promotion |

Never overwrite the signed beta.6 tag or APK. Development APK filenames still
reflect the development pubspec version; do not confuse them with the signed
candidate. Check exact SHA, APK digest, package, signer, version/build and CI.
Refer to BUILD_STATUS and BETA_RELEASE. Use GitHub Releases as the signed
distribution source; GitHub Actions artifacts are lab evidence.

## Current operational checks

Public HTTPS provisioning health/readiness responded 200 on 2026-11-30.
This is a read-only readiness check, not proof that enrollment, linking or
tracking works on a phone. Keep the current backend, credentials and routing
unchanged. Do not create a new registration merely to test readiness.

## Field checklist (one authorized Android phone)

1. Record installed version, OS, model, tracking state, settings and queue
   count locally. No personal identifiers, coordinates, tokens or raw logs
   in Git or public CI.
2. Download the exact signed beta.6 draft from authorized Releases access.
   Verify the release checksum/signing identity in BUILD_STATUS.
3. Use the normal Android installer. If the certificate or upgrade is
   incompatible, stop; do not uninstall or clear data to force installation.
4. Verify unchanged identity, configuration, queue and normal visible
   notifications. Test genuine GPS/history and explicit Stop across reboot
   and watchdog. Test recovery only with tracking explicitly enabled.
5. Test authorized existing-ID linking and fresh enrollment separately,
   without duplicate devices. Confirm aggregate delivery and queue counts.
6. Record PASS/FAIL/NOT VERIFIED against FIELD_ACCEPTANCE. Compare battery
   under equivalent screen/motion/network conditions. Keep other phones on
   their current working versions. Stop testing if identity/queue is lost.

## Next runtime release gate

Require CI on exact candidate SHA, native journal evidence, signing checks,
field acceptance and explicit promotion approval. An in-app upgrade to a
newer signed version needs an authorized test publication/channel; the
immutable draft is not discoverable through published-release lookup.

## Server V2 integration

Use the existing Go V2 modular backend and Next.js dashboard. AUTH-01,
API-01 and CTRL-02 precede live configuration integration. Do not deploy a
duplicate Python control plane. Use isolated staging data, independent scoped
credentials, explicit consent and tested restore/rollback. Client journal,
Preferences and SDK must coordinate all writers, including FCM/background
and native watchdog. An observed matching snapshot is not an applied ACK.
No configuration change may silently restart tracking or alter identity,
URL, queue, OS permissions or notification visibility.

## Rollback

Stop rollout at the first failure; keep the working installed artifact on
other devices. Preserve local and server data; do not force downgrade,
clear application data or restore a stale database. A configuration recovery
requires explicit review and a forward revision. Use supported same-key
upgrade/recovery with an approved artifact; document unresolved evidence.

## Automated UI smoke gate (development)

After the native journal and process recovery tests, the hosted emulator
runs an offline smoke of the installed APK. Verify the app starts and
Status displays a missing journal and all nine configured values matching
on a fresh install. A failed or unavailable observation fails the smoke;
no fake healthy status. This does not validate tracking, enrollment, signed
upgrade, live connectivity or actual physical-device behavior. Sanitized boolean evidence and emulator PNG screenshots are uploaded to the
Android journal evidence artifact. Never capture real device identifiers or
production data with this harness. Do not run the harness on a physical phone.

### Verified UI reference and remaining field gate

[8b8ef57 emulator evidence](https://github.com/minhtuancn/traccar-client/actions/runs/46423540214)
passed the offline Home/Status walkthrough and produced PNG screenshots.
The screenshots use synthetic data and may mask merged UI nodes. They are
not evidence of an actual GPS upload or a production installation.

Record one authorized physical test run with the following public-safe fields
before considering a new signed candidate. Keep the private identity and
queue comparison evidence off Git; record only whether preservation passed.

| Check | Result |
| --- | --- |
| Model, OS, installed/candidate version | NOT VERIFIED |
| Same-key upgrade without clearing data | NOT VERIFIED |
| Identity, configuration and queue preserved | NOT VERIFIED |
| Visible tracking notification and genuine GPS history | NOT VERIFIED |
| Explicit Stop remains stopped after reboot | NOT VERIFIED |
| Offline queue drains after network recovery | NOT VERIFIED |
| Existing-ID linking creates no duplicate | NOT VERIFIED |

Do not infer these results from green hosted CI or replace the existing
signed draft. Proceed with one authorized device and keep the other stable.

## Future beta build: mandatory signed artifact smoke

The beta workflow preserves the signed candidate bytes and SHA-256 before
building the debug instrumentation APK. On a disposable hosted emulator,
require all native journal tests, recovery tests and debug UI smoke, then
remove only the emulator's synthetic debug/test installs. Install the exact
signed candidate and repeat offline Home/Status smoke. Require matching
journal/SDK observations and identical candidate digest before creating a
new draft. Signed evidence is separated under signed-apk in the beta emulator
artifact. Never run this uninstall path against a physical device.

This is a fresh-install check; it does not replace same-key upgrade,
physical GPS/queue/Stop tests, or operator approval. The signed lane
has not yet been executed. Keep beta.6 immutable.
