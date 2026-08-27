# ft_session_replay_flutter

![](https://img.shields.io/badge/dynamic/json?label=pub.dev&color=orange&query=$.version&uri=https://static.guance.com/ft-sdk-package/badge/flutter/replay/version.json)

Flutter Session Replay plugin for Guance mobile SDK.

Main package: [ft_mobile_agent_flutter](https://pub.dev/packages/ft_mobile_agent_flutter).

Use this package together with `ft_mobile_agent_flutter`. Initialize the base SDK
and RUM before enabling Session Replay.

Android depends on native `ft-session-replay:0.1.8` and `ft-sdk:1.7.5`
or newer compatible versions because Flutter capture uses the native external
recorder bridge.

Values selected with `FTSessionReplayConfig.enableLinkRUMKeys` are attached to
replay records and native replay resource existence checks/uploads. They may be
used for backend routing, so do not select secrets or other sensitive values.
