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
