# iOS readiness — 2026-11-30

The Flutter application includes an iOS Runner with its own native project,
background location declarations, URL scheme, Firebase configuration and
existing upstream SDK dependency. This is source evidence, not runtime
acceptance. The iOS app target currently declares iOS 15.0 minimum.
The existing Android-specific enhanced bridge is not wired on iOS.

| Capability | iOS state |
| --- | --- |
| Shared Flutter UI, base SDK and settings | Source present; unsigned build pending |
| Background GPS and queue | Existing SDK path; physical acceptance pending |
| Enhanced profiles and Smart Sync diagnostics | Android-only bridge |
| Enrollment / existing-ID linking | Android-only UI/service |
| Config journal / native comparison | Android-only |
| Distribution | Requires Apple team, bundle ownership, signing and TestFlight |

The upstream bundle ID is org.traccar.client.TraccarClient. Do not assume
the fork owns this identifier or the upstream Apple development team.
Verify ownership before selecting a unique app identifier, registering
Firebase/APNs, configuring entitlements and reviewing any SDK licensing.
Do not copy upstream credentials or bypass Apple signing.

## Next gates

1. Run the separate read-only macOS PR workflow: Flutter analysis/tests and
   unsigned simulator application build. No Apple credentials, no uploads to
   App Store Connect. The simulator artifact cannot be installed on an iPhone.
2. Verify SDK API compatibility and the pinned fork's iOS distribution path;
   explicitly map supported enhanced functions and do not report Android
   features as implemented on iOS.
3. Choose an authorized Apple team/bundle ID and matching Firebase/APNs
   configuration; validate permissions, background modes, privacy manifest
   and license requirements.
4. Build a signed TestFlight candidate and test genuine GPS/history,
   background location, permission withdrawal, explicit Stop, offline queue,
   app restart and OS-specific restrictions on an authorized iPhone.
   iOS does not guarantee Android-style watchdog or post-force-quit behavior.

The production release workflow is not a test workflow: it contains signing
and App Store Connect publication steps. Do not dispatch it for build-only
validation. Existing repository signing secrets are Android-only at this
checkpoint; iOS signing is blocked.

## First macOS CI result — 2026-11-30

[Run 46442285544](https://github.com/minhtuancn/traccar-client/actions/runs/46442285544)
passed Flutter analysis/tests and reached Xcode build, but failed in the
Crashlytics symbol upload phase: flutterfire command not found.
The simulator-only guard skips this network upload for iphonesimulator
while preserving the existing physical-device/release build behavior.
A new unsigned simulator build is required to verify the fix. There is
still no signed IPA, device GPS evidence or Apple distribution approval.

### Follow-up

Run 46455767088 attempt 1 was cancelled without available job logs; attempt
2 was requested and queued. No new iOS build result is established.
The shared device dashboard now uses a read-only TrackingDiagnosticsPort.
On iOS only shared SDK tracking state and configured URL classification are
read; Android native queue, battery, permission and network observations
remain unknown on iOS. This is a capability boundary, not feature parity.
Apple signing and physical iPhone acceptance remain BLOCKED.

### Unsigned simulator build verified

7ca6f88 passed [iOS Build](https://github.com/minhtuancn/traccar-client/actions/runs/46461960095).
The zip checksum was independently verified. This confirms compilation and
packaging only. No simulator launch/UI screenshot, physical GPS, signed
IPA or TestFlight has been verified. iOS enrollment remains disabled.

### Native diagnostics increment (2026-12-01)

The Swift bridge registers zalgps/device_info during implicit engine
initialization using Flutter's application registrar. It reports the
current Core Location authorization, Always authorization, global
location-services availability, Low Power Mode and battery level if
available. Battery monitoring is restored to its prior app-local state.
No permission requests, location fixes, background starts or network
probes. Always authorization is not evidence of background execution.
Simulator battery, validated internet, enhanced queue/sync and any
unavailable values remain unknown. Dart reads are bounded by five seconds
per SDK/bridge observation (timeout does not cancel native work).
New shared parser test added. Swift compilation and native iOS runtime
are pending CI; no physical iPhone, signing or TestFlight acceptance.
References:
- https://docs.flutter.dev/platform-integration/platform-channels
- https://developer.apple.com/documentation/corelocation/cllocationmanager

### Isolated simulator UI lane

The unsigned main application artifact is uploaded before building a
separate debug simulator target (tool/ios_dashboard_preview.dart).
A fresh hosted iPhone simulator is created and deleted by the test
script. The preview launch skips GeneratedPluginRegistrant only in
DEBUG simulator builds with the explicit environment marker; the Dart
preview requires confirmation from the native channel that plugin
registration was skipped. No production Dart startup, tracking SDK,
Firebase, enrollment or configured destination is initialized by the
preview. This is not a general network sandbox.

The real Swift channel must return typed authorization/location-service/
power observations; optional battery is range checked. Tracking and HTTPS
flags are explicitly synthetic; queue and validated network remain unknown.
Both OS appearances are tested in separate launches; an atomic sandbox
marker confirms native response, frame completion and expected appearance
before each screenshot. Evidence contains only simulator screenshots and
test markers, not app data or raw identifiers. Screenshots still require
visual review; this does not validate the complete production startup or
background operation. The workflow and native compilation await hosted CI.
