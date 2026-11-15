
# GuanceCloud SDK Flutter


# Introduction
![](https://img.shields.io/badge/dynamic/json?label=pub.dev&color=blue&query=$.version&uri=https://static.guance.com/ft-sdk-package/badge/flutter/version.json) 
![](https://img.shields.io/badge/dynamic/json?label=legacy.github.tag&color=blue&query=$.version&uri=https://static.guance.com/ft-sdk-package/badge/flutter/legacy/version.json)
![](https://img.shields.io/badge/dynamic/json?label=platform&color=lightgrey&query=$.platform&uri=https://static.guance.com/ft-sdk-package/badge/flutter/info.json)

Based on **Guance iOS Android** SDK **Plugin**

# How to use

Please refer to the official documentation [click here](https://docs.guance.com/real-user-monitoring/flutter/app-access/)

# Flutter Web

`ft_mobile_agent_flutter` currently provides native bridge support for Android and iOS only. It does not provide a Flutter Web bridge.

If your app runs on Flutter Web, use the Guance Browser RUM SDK instead. In a Flutter Web project, load the Browser RUM SDK or your bundled initialization script from `web/index.html` before Flutter starts. This is a Browser RUM SDK integration, not a Flutter plugin integration.

For details, see the [Flutter Web notes](https://docs.guance.com/real-user-monitoring/flutter/app-access/#flutter-web) and the [Web RUM integration guide](https://docs.guance.com/real-user-monitoring/web/app-access/).

## iOS native View loading time (Unreleased)

Configure these optional settings before initializing RUM with
`FTRUMManager().setConfig()`:

```dart
await FTRUMManager().setConfig(
  iOSAppId: 'YOUR_IOS_APP_ID',
  enableNativeUserView: true,
  enableNativeUserViewLoadingTime: true,
  nativeViewLoadingTimeClassNameExcludes: ['MyApp.ExpensiveViewController'],
);
```

`enableNativeUserViewLoadingTime` defaults to true and controls automatic UIKit
and SwiftUI View loading-time collection when native View tracking is enabled.
Set it to false to disable loading-time collection while keeping View tracking.
The exclusion list defaults to empty and matches full runtime controller class
names exactly and case-sensitively, including the module name for Swift classes.
It does not match subclasses, regular expressions or custom View names.
Both settings apply only to iOS. They do not change Flutter route timing or
manual `updateViewLoadingTime` calls. Requires the iOS GuanceSDK 1.6.9
dependency included in this unreleased change.

## iOS launch prewarm inference (Unreleased)

Configure an optional threshold in milliseconds when initializing RUM:

```dart
await FTRUMManager().setConfig(
  iOSAppId: 'YOUR_IOS_APP_ID',
  enableNativeUserAction: true,
  launchPrewarmInterval: 1500,
);
```

This setting applies only to iOS native automatic launch Actions. Omission keeps
0; an explicit 0 disables duration-based prewarm inference. Native ignores negative
values and values above 9223372036854. Android ignores this setting. A long startup
interval alone does not prove OS prewarming. System-detected prewarming retains its
native duration trimming even when this inference is disabled.

The `prewarmCheckStart()` and `prewarmCheckEnd()` calls remain in iOS native code:
start at native main before UIApplicationMain, and end at the beginning of
`application:willFinishLaunchingWithOptions:`. Do not call them from Dart or
bridge-ready callbacks. The Flutter SDK exposes only the threshold configuration.
