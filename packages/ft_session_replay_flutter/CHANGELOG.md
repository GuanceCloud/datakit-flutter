# ft_session_replay_flutter
## 0.1.2

* Updated Android dependencies to `ft-sdk` 1.7.7 and `ft-native` 1.1.5.
* Updated the iOS Session Replay SDK to 1.6.10.
* Requires `ft_mobile_agent_flutter ^0.5.9`.

---
## 0.1.2-pre.1

* Updated the Android Core dependencies to ft-sdk 1.7.7 and ft-native 1.1.5.
* Updated the iOS Session Replay SDK to 1.6.10. Requires `ft_mobile_agent_flutter ^0.5.9-pre.1`.

---
## 0.1.2-dev.1

* Updated the iOS dependency to GuanceSDK/SessionReplay 1.6.10-alpha.1. Requires `ft_mobile_agent_flutter >= 0.5.9-dev.1`.

---
## 0.1.1

* Compatible with iOS GuanceSDK/SessionReplay 1.6.9 and Android ft-session-replay 0.1.9, ft-sdk 1.7.6, and ft-native 1.1.4. **The minimum supported iOS version is now 15.0.**
* Added Swift Package Manager support for iOS alongside CocoaPods.
* Added `sessionReplaySamplingRate` and `sessionReplayOnErrorSamplingRate` percentage fields with fractional values, explicit zero, and precedence over legacy probabilities.
* Unified Replay sampling, RUM linkage, persistence, image resources, and upload through the native SDKs' external recorder integration.
* Added `FTSessionReplayManager().setCaptureActive(...)` to coordinate Replay capture when switching between Flutter and native pages.
* Applied `enableLinkRUMKeys` to Replay records and native image-resource existence checks, uploads, and backend routing.
* Linked `FTMobileFlutter.shutDown()` to Dart Replay cleanup and supported explicit reinitialization after shutdown.
* Fixed iOS Replay data writes that could produce replay indicators without playable recordings.

---
## 0.1.1-pre.2

* Compatible with Android ft-session-replay 0.1.9, ft-sdk 1.7.6, ft-native 1.1.4, and iOS GuanceSDK/SessionReplay 1.6.9.
* Added Swift Package Manager support for iOS alongside CocoaPods.
* Added `sessionReplaySamplingRate` and `sessionReplayOnErrorSamplingRate` percentage fields with fractional values, explicit zero, and precedence over legacy probabilities.
* Linked `FTMobileFlutter.shutDown()` to Dart Replay cleanup and allowed explicit reinitialization, ignoring delayed results from an old recording runtime. Requires `ft_mobile_agent_flutter >= 0.5.8-pre.1`.

---
## 0.1.1-dev.2
* Compatible with Android ft-session-replay 0.1.9-alpha01, ft-sdk 1.7.6-alpha01, ft-native 1.1.3, and iOS GuanceSDK/SessionReplay 1.6.8-alpha.2.
* Moved Flutter Session Replay sampling, RUM linkage, persistence, resources, and upload behind the native External Replay APIs.
* Added `FTSessionReplayManager().setCaptureActive(...)` for native/Flutter Add-to-App transitions and multi-engine recorder ownership.
* `enableLinkRUMKeys` values now participate in native replay resource existence checks, uploads, and backend routing.

---
## 0.1.1-pre.1
* Fixed iOS Session Replay segment and image-resource writes with FTMobileSDK 1.6.5, preventing sessions from showing a replay marker without playable data.
---
## 0.1.0
* Added `FTSessionReplayManager().setConfig(FTSessionReplayConfig(...))` and `SessionReplayCapture` for Flutter Session Replay collection.
* Added Session Replay privacy configuration fields: `touchPrivacy`, `textAndInputPrivacy`, and `imagePrivacy`.
* Added `FTSessionReplayConfig(enableSwiftUI)` to enable iOS native SwiftUI Session Replay recording.
* Android bridge uses `ft-session-replay:0.1.6` with `ft-sdk:1.7.3` and `ft-native:1.1.3`.
* iOS bridge uses `FTMobileSDK` and `FTMobileSDK/FTSessionReplay` 1.6.5.
* SessionReplayCapture now registers with Session Replay when configuration is applied after the widget is already mounted.

---
## 0.1.0-pre.1
* Added `FTSessionReplayConfig(enableSwiftUI)` to enable iOS native SwiftUI Session Replay recording.
* Android bridge uses `ft-session-replay:0.1.6-beta01` with `ft-sdk:1.7.3`
  so Flutter external recorder mode and segment writing APIs are available.

---
## 0.1.0-dev.1
* Initial Session Replay package split from `ft_mobile_agent_flutter`.
* Android bridge uses `ft-session-replay:0.1.6-alpha02` with `ft-sdk:1.7.3`
  so Flutter external recorder mode and segment writing APIs are available.
* SessionReplayCapture now registers with Session Replay when configuration is
  applied after the widget is already mounted.
