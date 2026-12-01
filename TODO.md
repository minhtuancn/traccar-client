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
| P1 | Material 3, Light/Dark | PASS Android/iOS/Analyze c416dc7; system light/dark screenshots verified; manual preference persistence field test pending |
| P1 | Presets and onboarding | Six Android presets PASS CI c416dc7; guide PASS Android/Analyze dadf58e |
| P1 | Help and diagnostics | Dashboard light/dark PASS; EN/VI help PASS Android/Analyze dadf58e |
| P1 | Client Policy Engine / field authorization | d9b3da1 iOS PASS, Android Kotlin compile FAIL; public API correction and native parser tests implemented, CI pending |
| P1 | Android Enterprise policy testing | OS restriction schema/ownership observation implemented; unmanaged-emulator observation and synthetic Bundle tests added; real managed-device tests BLOCKED |
| P1 | iOS Simulator and UI parity | Unsigned build PASS at d9b3da1; runtime screenshots TODO |
| P2 | Go V2 / MDM | BLOCKED: server prerequisites |
| P2 | Apple signing / TestFlight | BLOCKED: account and bundle ownership |

See docs/SECURITY_ROADMAP.md, docs/ROADMAP.md, docs/BUILD_STATUS.md.
