# ZalGPS Client execution checklist

Current work stays in PR #7; immutable signed beta.7 remains a lab artifact.
Do not use NVMe512 or change production during development.

| Priority | Work | State |
| --- | --- | --- |
| P0 | Credential migration and local authentication | Android CI and Flutter Analyze PASS at ee5d373; physical migration pending |
| P0 | FCM/deep link/QR/quick action review | Strict import/review PASS Android and Analyze at 3a551fc; full policy authorization pending |
| P0 | Scoped local admin authorization | Settings/import/password grants PASS Android/iOS/Analyze at 6749aa6; enrollment/start grants pending |
| P0 | Central defaults, preserve existing installs | Android CI PASS at ee5d373; physical upgrade pending |
| P0 | Samsung same-key upgrade, GPS/queue/Stop | BLOCKED: physical device |
| P1 | Material 3, Light/Dark | Shared theme and persisted appearance implemented; 096c585 CI in progress; new system-theme screenshot gate added |
| P1 | Presets and onboarding | Six Android presets with reviewed apply implemented; CI pending; onboarding TODO |
| P1 | Help and diagnostics | Dashboard baseline PASS; help TODO |
| P1 | Client Policy Engine / field authorization | TODO |
| P1 | Android Enterprise policy testing | TODO; authorized managed device required for field tests |
| P1 | iOS Simulator and UI parity | Unsigned build PASS at 6749aa6; runtime screenshots TODO |
| P2 | Go V2 / MDM | BLOCKED: server prerequisites |
| P2 | Apple signing / TestFlight | BLOCKED: account and bundle ownership |

See docs/SECURITY_ROADMAP.md, docs/ROADMAP.md, docs/BUILD_STATUS.md.
