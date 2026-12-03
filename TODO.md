# ZalGPS Client execution checklist

Current work stays in PR #7; immutable signed beta.7 remains a lab artifact.
Do not use NVMe512 or change production during development.

| Priority | Work | State |
| --- | --- | --- |
| P0 | Credential migration and local authentication | PBKDF2 verifier fe4fd90 Android/Analyze/iOS PASS; persistent retry budget Android/Analyze PASS 5181274; iOS cancelled; physical migration pending |
| P0 | FCM/deep link/QR/quick action review | Strict import/review PASS Android and Analyze at 3a551fc; full policy authorization pending |
| P0 | Scoped local admin authorization | Settings/import/password grants PASS Android/iOS/Analyze at 6749aa6; scoped Start/Enrollment 5362326 Android/Analyze/iOS PASS; Android recovery hold d6665e5 Android/Analyze/iOS PASS; Settings privacy e6da431 Analyze/iOS PASS, Android build PASS but emulator NOT VERIFIED (runner lost); scoped technical logs 18f029a Android/Analyze PASS; iOS failure/cancelled job, later 338bad0 iOS rerun pending |
| P0 | Central defaults, preserve existing installs | Android CI PASS at ee5d373; physical upgrade pending |
| P0 | Samsung same-key upgrade, GPS/queue/Stop | BLOCKED: physical device; offline same-key upgrade lab PASS 46637688010 (five config fields); actual GPS/queue/password and physical device pending |
| P1 | Material 3, Light/Dark | PASS Android/iOS/Analyze c416dc7; system light/dark screenshots verified; manual Dark/Light restart and System default restoration PASS f2acd94; physical test pending |
| P1 | Presets and onboarding | Six Android presets PASS CI c416dc7; guide PASS Android/Analyze dadf58e |
| P1 | Help and diagnostics | Dashboard light/dark PASS; EN/VI help PASS Android/Analyze dadf58e; localized operational status and protected logs 18f029a Android/Analyze PASS; diagnostic advice 338bad0 Android/Analyze PASS incl offline UI smoke; f2acd94 iOS unsigned build and isolated diagnostics preview PASS |
| P1 | Client Policy Engine / field authorization | d36160c Android and Analyze PASS; 4 native policy tests PASS again 338bad0; 0e05be0 policy UI 178 tests PASS / 1 FAIL (Refresh returned Future from setState); fixed refresh 343614f Android/Analyze PASS 181 tests; iOS cancelled; actual managed-device enforcement pending |
| P1 | Android Enterprise policy testing | Native parser and standard emulator 4/4 PASS d36160c; real managed-device tests BLOCKED |
| P1 | iOS Simulator and UI parity | a24e54a Android/Analyze/iOS PASS; isolated iOS native/light/dark evidence SHA256 PASS; full startup/physical runtime pending |
| P0 | Config journal recovery | Android pending/unknown journal blocks new explicit Start/config/enrollment; full durable coordinator and native ownership NOT VERIFIED; native Stop 930486b Android/Analyze PASS (185 tests); iOS rerun pending; app watchdog journal guard 6e7e14f Android/Analyze PASS, iOS cancelled; startup journal gate and restricted Stop screen 762ab9e Android/Analyze/iOS PASS (190 tests); beta.8 signing lab 01bf2aa attempt 2 SUCCESS 46994517131; downloaded checksum and signed smoke PASS; exact beta7-beta8 upgrade lab 47103626189 PASS five config fields and signer/package/version; credential lab 47104864360 blocked before installation by offline guard; bounded offline observation fix, retry pending |
| P2 | Go V2 / MDM | BLOCKED: server prerequisites |
| P2 | Apple signing / TestFlight | BLOCKED: account and bundle ownership |

See docs/SECURITY_ROADMAP.md, docs/ROADMAP.md, docs/BUILD_STATUS.md.
