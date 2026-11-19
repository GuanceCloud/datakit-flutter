# ft_session_replay_flutter

[![pub.dev](https://img.shields.io/pub/v/ft_session_replay_flutter?color=orange)](https://pub.dev/packages/ft_session_replay_flutter)

Flutter Session Replay plugin for TrueWatch mobile SDK.

Main package: [ft_mobile_agent_flutter](https://pub.dev/packages/ft_mobile_agent_flutter).

Use this package together with `ft_mobile_agent_flutter`. Initialize the base SDK
and RUM before enabling Session Replay.

This package currently depends on Android `ft-session-replay:0.1.9`
with `ft-sdk:1.7.6` and `ft-native:1.1.4`. On iOS, it uses
`TrueWatchSDK/SessionReplay` with CocoaPods or `TrueWatchSessionReplay` with
Swift Package Manager, both from version `1.6.9`.
Flutter capture uses their native external-recorder APIs for sampling, RUM
linkage, persistence, and upload.

For Add-to-App applications, tell the SDK when the Flutter surface stops or
starts capturing so native Session Replay can resume without duplicate frames:

```dart
await FTSessionReplayManager().setCaptureActive(false); // Before native UI.
await FTSessionReplayManager().setCaptureActive(true);  // Back to Flutter UI.
```

Calls are idempotent. Each Flutter engine owns a distinct native recorder token,
so releasing one engine does not resume native capture while another Flutter
engine remains active.

Values selected with `FTSessionReplayConfig.enableLinkRUMKeys` are attached to
replay records and native replay resource existence checks/uploads. They may be
used for backend routing, so do not select secrets or other sensitive values.
