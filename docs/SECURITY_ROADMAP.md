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
