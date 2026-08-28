# ft_session_replay_flutter

![](https://img.shields.io/badge/dynamic/json?label=pub.dev&color=orange&query=$.version&uri=https://static.guance.com/ft-sdk-package/badge/flutter/replay/version.json)

Flutter Session Replay plugin for Guance mobile SDK.

Main package: [ft_mobile_agent_flutter](https://pub.dev/packages/ft_mobile_agent_flutter).

Use this package together with `ft_mobile_agent_flutter`. Initialize the base SDK
and RUM before enabling Session Replay.

This package currently depends on Android `ft-session-replay:0.1.9-alpha01`
with `ft-sdk:1.7.6-alpha01`, and iOS `GuanceSDK/SessionReplay:1.6.8-alpha.2`.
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
