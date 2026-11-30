# ZalGPS Client execution checklist

Current work stays in PR #7; immutable signed beta.7 remains a lab artifact.
Do not use NVMe512 or change production during development.

| Priority | Work | State |
| --- | --- | --- |
| P0 | Credential migration and local authentication | Implemented; CI and migration device test pending |
| P0 | FCM/deep link/QR/quick action review | Initial hardening implemented; strict import and service-level authorization pending |
| P0 | Central defaults, preserve existing installs | Implemented; CI pending |
| P0 | Samsung same-key upgrade, GPS/queue/Stop | BLOCKED: physical device |
| P1 | Material 3, Light/Dark | TODO |
| P1 | Presets and onboarding | TODO |
| P1 | Help and diagnostics | Dashboard baseline PASS; help TODO |
| P1 | Client Policy Engine / field authorization | TODO |
| P1 | Android Enterprise policy testing | TODO; authorized managed device required for field tests |
| P1 | iOS Simulator and UI parity | Unsigned build PASS baseline; runtime screenshots TODO |
| P2 | Go V2 / MDM | BLOCKED: server prerequisites |
| P2 | Apple signing / TestFlight | BLOCKED: account and bundle ownership |

See docs/SECURITY_ROADMAP.md, docs/ROADMAP.md, docs/BUILD_STATUS.md.
