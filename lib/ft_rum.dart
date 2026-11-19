library ft_mobile_agent_flutter;

import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:ft_mobile_agent_flutter/ft_http_override_config.dart';
import 'package:ft_mobile_agent_flutter/ft_rum_long_task_observer.dart';

import 'const.dart';
import 'src/ft_sampling.dart';
import 'ft_mobile_agent_flutter.dart' show FTMobileFlutter;

class FTRUMManager {
  static final FTRUMManager _singleton = FTRUMManager._internal();
  AppState appState = AppState.run;
  FTRUMLongTaskObserver? _longTaskObserver;

  factory FTRUMManager() {
    return _singleton;
  }

  FTRUMManager._internal();

  /// Set RUM tracking conditions
  /// [androidAppId] app_id, apply through application monitoring console
  /// [iOSAppId] app_id, apply through application monitoring console
  /// [sampleRate] Sampling rate, range [0,1], 0 means no collection, 1 means full collection, default value is 1. Scope is all View, Action, LongTask, Error data under the same session_id
  /// [sessionOnErrorSampleRate] Set error sampling rate, when session is not sampled by setSamplingRate, if error occurs during session, data from 1 minute before error can be collected, range [0,1], 0 means no collection, 1 means full collection, default value is 0. Scope is all View, Action, LongTask, Error data under the same session_id
  /// [launchPrewarmInterval] iOS only. Native launch prewarm inference threshold in milliseconds. Omission preserves the native default 0, which disables duration inference. Requires native automatic Action tracking. Negative values and values above 9223372036854 are ignored by native. Does not replace early native prewarm detection markers.
  /// [enableNativeUserAction] Whether to perform Native Action tracking, Button click events, pure flutter applications recommend turning off
  /// [enableNativeUserView] Whether to perform Native View automatic tracking, pure Flutter applications recommend turning off
  /// [enableNativeUserViewLoadingTime] iOS only. Automatically collect native UIKit and SwiftUI View loading time when [enableNativeUserView] is enabled. Defaults to true. Configure before RUM initialization; does not affect Flutter route timing or View tracking.
  /// [nativeViewLoadingTimeClassNameExcludes] iOS only. Full runtime controller class names excluded from automatic loading-time collection. Exact, case-sensitive matching; no inheritance or custom View-name matching. Defaults to empty. Configure before RUM initialization.
  /// [enableNativeSwiftUIUserView] iOS only. Enable native SwiftUI automatic View tracking. Requires [enableNativeUserView].
  /// [enableNativeUserViewInFragment] Whether to automatically track Native Fragment type page data, default is false. Android only
  /// [enableNativeUserResource] Whether to perform Native Resource automatic tracking, including supported native WebSocket opening handshakes. Pure Flutter applications recommend turning off; this does not instrument Dart WebSocket traffic.
  /// [enableWebSocketResource] Whether to collect Dart WebSocket opening handshakes as RUM Resources. Requires [enableUserResource] and defaults to false. Configure it before the first standard WebSocket connection because Dart caches its default HTTP client. Transparent collection also cannot observe protocol or compression validation errors thrown before Dart calls detachSocket; use the FTWebSocket.connect facade when complete opening-failure coverage must be guaranteed.
  /// [enableNativeAppUIBlock] Whether to perform Native Freeze automatic tracking
  /// [uiBlockDurationMS] Whether to set time range for Freeze uiBlockDurationMS
  /// [enableLongTask] Whether to detect Flutter main-isolate long tasks.
  /// [dartLongTaskThreshold] Dart long task threshold in seconds, default is 0.1.
  /// [enableTrackNativeAppANR] Whether to enable Native ANR monitoring
  /// [enableTrackNativeCrash] Whether to enable Android Java Crash and C/C++ crash monitoring
  /// [errorMonitorType] Monitoring supplement type
  /// [deviceMonitorType] Monitoring supplement type
  /// [globalContext] Custom global parameters
  /// [rumCacheLimitCount] RUM maximum cache amount, default 100_000
  /// [rumCacheDiscard] RUM data discard strategy
  /// [isInTakeUrl] RUM resource url filter, true means accept data collection
  Future<void> setConfig(
      {String? androidAppId,
      String? iOSAppId,
      double? sampleRate,
      double? sessionSamplingRate,
      double? sessionOnErrorSampleRate,
      double? sessionOnErrorSamplingRate,
      bool enableUserResource = false,
      bool enableWebSocketResource = false,
      int? launchPrewarmInterval,
      bool? enableNativeUserAction,
      bool? enableNativeUserView,
      bool? enableNativeUserViewLoadingTime,
      List<String>? nativeViewLoadingTimeClassNameExcludes,
      bool? enableNativeSwiftUIUserView,
      bool? enableNativeUserViewInFragment,
      bool? enableNativeUserResource,
      bool? enableNativeAppUIBlock,
      int? nativeUiBlockDurationMS,
      bool enableLongTask = false,
      double dartLongTaskThreshold = 0.1,
      bool? enableTrackNativeAppANR,
      bool? enableTrackNativeCrash,
      int? errorMonitorType,
      int? deviceMetricsMonitorType,
      DetectFrequency? detectFrequency,
      Map<String, String>? globalContext,
      int? rumCacheLimitCount,
      FTRUMCacheDiscard? rumCacheDiscard,
      bool Function(String url)? isInTakeUrl,
      bool? enableTraceWebView,
      List<String>? allowWebViewHost,
      bool? enableResourceHostIP,
      IOSCrashMonitoringType? iosCrashMonitoringType}) async {
    validateSamplingPercentage('sessionSamplingRate', sessionSamplingRate);
    validateSamplingPercentage(
        'sessionOnErrorSamplingRate', sessionOnErrorSamplingRate);
    Map<String, dynamic> map = {};
    if (sessionSamplingRate != null)
      map['sessionSamplingRate'] = sessionSamplingRate;
    if (sessionOnErrorSamplingRate != null)
      map['sessionOnErrorSamplingRate'] = sessionOnErrorSamplingRate;
    if (Platform.isAndroid) {
      map["rumAppId"] = androidAppId;
    } else if (Platform.isIOS) {
      map["rumAppId"] = iOSAppId;
    }
    map["sampleRate"] = sampleRate;
    map["sessionOnErrorSampleRate"] = sessionOnErrorSampleRate;
    if (launchPrewarmInterval != null) {
      map["launchPrewarmInterval"] = launchPrewarmInterval;
    }
    map["enableUserAction"] = enableNativeUserAction;
    map["enableUserView"] = enableNativeUserView;
    if (enableNativeUserViewLoadingTime != null) {
      map["enableNativeUserViewLoadingTime"] = enableNativeUserViewLoadingTime;
    }
    if (nativeViewLoadingTimeClassNameExcludes != null) {
      map["nativeViewLoadingTimeClassNameExcludes"] =
          nativeViewLoadingTimeClassNameExcludes;
    }
    map["enableNativeSwiftUIUserView"] = enableNativeSwiftUIUserView;
    map["enableUserViewInFragment"] = enableNativeUserViewInFragment;
    map["enableUserResource"] = enableNativeUserResource;
    map["enableAppUIBlock"] = enableNativeAppUIBlock;
    map["nativeUiBlockDurationMS"] = nativeUiBlockDurationMS;
    map["enableTrackNativeAppANR"] = enableTrackNativeAppANR;
    map["enableTrackNativeCrash"] = enableTrackNativeCrash;
    map["errorMonitorType"] = errorMonitorType;
    map["deviceMetricsMonitorType"] = deviceMetricsMonitorType;
    map["detectFrequency"] = detectFrequency?.index;
    map["globalContext"] = globalContext;
    map["rumCacheLimitCount"] = rumCacheLimitCount;
    map["rumCacheDiscard"] = rumCacheDiscard?.index;
    map["enableTraceWebView"] = enableTraceWebView;
    map["allowWebViewHost"] = allowWebViewHost;
    map["enableResourceHostIP"] = enableResourceHostIP;
    map["iosCrashMonitoringType"] = iosCrashMonitoringType?.value;
    FTHttpOverrideConfig.global.webSocketResource = enableWebSocketResource;
    FTHttpOverrideConfig.global.traceResource = enableUserResource;
    FTHttpOverrideConfig.global.isInTakeUrl = isInTakeUrl;
    await channel.invokeMethod(methodRumConfig, map);
    _updateLongTaskDetection(enableLongTask, dartLongTaskThreshold);
  }

  void _updateLongTaskDetection(
      bool enableLongTask, double dartLongTaskThreshold) {
    _longTaskObserver?.dispose();
    _longTaskObserver = null;
    if (enableLongTask) {
      _longTaskObserver =
          FTRUMLongTaskObserver(longTaskThreshold: dartLongTaskThreshold);
      _longTaskObserver?.init();
    }
  }

  /// Add long task.
  ///
  /// [stack] Stack or task name.
  /// [duration] Duration in nanoseconds.
  /// [property] Additional property parameters (optional).
  Future<void> addLongTask(String stack, int duration,
      {Map<String, String>? property}) async {
    Map<String, dynamic> map = {};
    map["stack"] = stack;
    map["duration"] = duration;
    map["property"] = property;
    await channel.invokeMethod(methodRumAddLongTask, map);
  }

  /// Add action
  ///
  /// The startAction method includes a duration calculation mechanism and attempts
  /// to associate data with nearby Resource, LongTask, and Error events during that period.
  /// It has a 100 ms frequency protection mechanism and is recommended for user interaction-type events.
  /// If you need to call actions frequently, please use addAction instead. This method does not conflict
  /// with startAction and does not associate with the current Resource, LongTask, or Error events.
  ///
  /// [actionName] Action name
  /// [actionType] Action type
  /// [property] Additional property parameters (optional)
  Future<void> startAction(String actionName, String actionType,
      {Map<String, Object?>? property}) async {
    Map<String, Object?> mergedProperties =
        _mergeWithGlobalProperties(property);
    Map<String, dynamic> map = {};
    map["actionName"] = actionName;
    map["actionType"] = actionType;
    map["property"] = mergedProperties;
    await channel.invokeMethod(methodRumStartAction, map);
  }

  /// Add action, this type of data cannot be associated with Error, Resource, LongTask data
  /// [actionName] Action name
  /// [actionType] Action type
  /// [property] Additional property parameters (optional)
  Future<void> addAction(String actionName, String actionType,
      {Map<String, Object?>? property}) async {
    Map<String, Object?> mergedProperties =
        _mergeWithGlobalProperties(property);
    Map<String, dynamic> map = {};
    map["actionName"] = actionName;
    map["actionType"] = actionType;
    map["property"] = mergedProperties;
    await channel.invokeMethod(methodRumAddAction, map);
  }

  /// View start
  /// [viewName] Interface name
  /// [viewReferer] Previous interface name
  /// [property] Additional property parameters (optional)
  Future<void> starView(String viewName,
      {Map<String, Object?>? property}) async {
    Map<String, Object?> mergedProperties =
        _mergeWithGlobalProperties(property);
    Map<String, dynamic> map = {};
    map["viewName"] = viewName;
    map["property"] = mergedProperties;
    await channel.invokeMethod(methodRumStartView, map);
  }

  /// View creation, this method needs to be called before [starView], currently not available in flutter route
  /// [viewName] Interface name
  /// [duration] Creation time, nanoseconds
  Future<void> createView(String viewName, int duration) async {
    Map<String, dynamic> map = {};
    map["viewName"] = viewName;
    map["duration"] = duration;
    await channel.invokeMethod(methodRumCreateView, map);
  }

  /// Update the current View loading duration in nanoseconds, between start and stop.
  Future<void> updateViewLoadingTime(int duration) async {
    if (duration < 0)
      throw ArgumentError.value(duration, 'duration', 'must be non-negative');
    await channel
        .invokeMethod(methodRumUpdateViewLoadingTime, {'duration': duration});
  }

  /// View end
  /// [property] Additional property parameters (optional)
  Future<void> stopView({Map<String, Object?>? property}) async {
    Map<String, Object?> mergedProperties =
        _mergeWithGlobalProperties(property);
    Map<String, dynamic> map = {};
    map["property"] = mergedProperties;
    await channel.invokeMethod(methodRumStopView, map);
  }

  /// Other exception capture and log collection
  /// [obj] Error content
  /// [stack] Stack log
  void addError(Object obj, StackTrace stack) {
    if (obj is FlutterErrorDetails) {
      return addFlutterError(obj);
    }
    addCustomError(stack.toString(), obj.toString());
  }

  /// Flutter framework exception capture
  /// [error] Error log
  void addFlutterError(FlutterErrorDetails error) {
    addCustomError(error.stack.toString(), error.exceptionAsString());
  }

  /// Add custom error
  /// [stack] Stack log
  /// [message] Error message
  /// [appState] Application state
  /// [errorType] Custom errorType
  /// [property] Additional property parameters (optional)
  Future<void> addCustomError(String stack, String message,
      {Map<String, Object>? property, String? errorType}) async {
    Map<String, Object?> mergedProperties =
        _mergeWithGlobalProperties(property);
    Map<String, dynamic> map = {};
    map["stack"] = stack;
    map["message"] = message;
    map["appState"] = appState.index;
    map["errorType"] = errorType;
    map["property"] = mergedProperties;
    await channel.invokeMethod(methodRumAddError, map);
  }

  /// Start resource request
  /// [key] Unique id
  /// [property] Additional property parameters (optional)
  Future<void> startResource(String key,
      {Map<String, Object?>? property}) async {
    Map<String, Object?> mergedProperties =
        _mergeWithGlobalProperties(property);
    Map<String, dynamic> map = {};
    map["key"] = key;
    map["property"] = mergedProperties;
    await channel.invokeMethod(methodRumStartResource, map);
  }

  /// End resource request
  /// [key] Unique id
  /// [property] Additional property parameters (optional)
  Future<void> stopResource(String key,
      {Map<String, Object?>? property}) async {
    Map<String, Object?> mergedProperties =
        _mergeWithGlobalProperties(property);
    Map<String, dynamic> map = {};
    map["key"] = key;
    map["property"] = mergedProperties;
    await channel.invokeMethod(methodRumStopResource, map);
  }

  /// Send resource data metrics
  /// [key] Unique id
  /// [url] Request address
  /// [httpMethod] Request method
  /// [requestHeader] Request header parameters
  /// [responseHeader] Response header parameters
  /// [responseBody] Response content
  /// [resourceStatus] Response status code
  /// [resourceType] Resource type, such as native, image, media, font, css, js
  /// [webSocketHandshake] Whether this Resource is a WebSocket opening handshake.
  /// [webSocketHandshakeState] WebSocket handshake result: success, rejected, or failed.
  Future<void> addResource(
      {required String key,
      required String url,
      required String httpMethod,
      required Map<String, Object?> requestHeader,
      Map<String, Object?>? responseHeader,
      String? responseBody = "",
      int? resourceStatus,
      int? resourceSize,
      String? resourceType,
      bool webSocketHandshake = false,
      String? webSocketHandshakeState,
      String? errorMessage,
      String? errorStack,
      bool forceNetworkError = false,
      FTRUMResourceMetrics? metrics}) async {
    Map<String, dynamic> map = {};
    map["key"] = key;
    map["url"] = url;
    map["resourceMethod"] = httpMethod;
    map["requestHeader"] = requestHeader;
    map["responseHeader"] = responseHeader;
    if (responseBody != null) {
      map["responseBody"] = responseBody;
    }
    map["resourceStatus"] = resourceStatus;
    if (resourceSize != null) {
      map["resourceSize"] = resourceSize;
    }
    map["resourceType"] = resourceType;
    if (webSocketHandshake) {
      map["webSocketHandshake"] = true;
      map["webSocketHandshakeState"] = webSocketHandshakeState;
    }
    if (errorMessage != null) {
      map["errorMessage"] = errorMessage;
    }
    if (errorStack != null) {
      map["errorStack"] = errorStack;
    }
    if (forceNetworkError) {
      map["forceNetworkError"] = true;
    }
    map["metrics"] = metrics?.toMap();
    await channel.invokeMethod(methodRumAddResource, map);
  }

  /// Helper method to merge global properties with local properties
  /// [localProperties] Local properties passed to the method
  /// Returns merged properties map with global properties included
  Map<String, Object?> _mergeWithGlobalProperties(
      Map<String, Object?>? localProperties) {
    Map<String, Object?> merged =
        Map<String, Object?>.from(FTMobileFlutter.globalProperties);
    if (localProperties != null) {
      merged.addAll(localProperties);
    }
    return merged;
  }
}

class FTRUMResourceMetrics {
  const FTRUMResourceMetrics({
    this.duration,
    this.resourceDns,
    this.resourceTcp,
    this.resourceSsl,
    this.resourceTtfb,
    this.resourceTrans,
    this.resourceFirstByte,
    this.requestSize,
    this.resourceHttpProtocol,
    this.reusedConnection,
  });

  final num? duration;
  final num? resourceDns;
  final num? resourceTcp;
  final num? resourceSsl;
  final num? resourceTtfb;
  final num? resourceTrans;
  final num? resourceFirstByte;
  final num? requestSize;
  final String? resourceHttpProtocol;
  final bool? reusedConnection;

  Map<String, Object?> toMap() => <String, Object?>{
        'duration': duration,
        'resource_dns': resourceDns,
        'resource_tcp': resourceTcp,
        'resource_ssl': resourceSsl,
        'resource_ttfb': resourceTtfb,
        'resource_trans': resourceTrans,
        'resource_first_byte': resourceFirstByte,
        'requestSize': requestSize,
        'resourceHttpProtocol': resourceHttpProtocol,
        'reusedConnection': reusedConnection,
        'connectionReuse': reusedConnection,
      };
}

/// App running state
enum AppState {
  /// Unknown
  unknown,

  /// Startup
  startup,

  /// Running
  run
}

/// Set auxiliary monitoring information, add additional monitoring data to RUM Error data
enum ErrorMonitorType {
  /// All data
  all,

  /// Battery level
  battery,

  /// Memory usage
  memory,

  /// CPU usage
  cpu
}

extension ErrorMonitorTypeExt on ErrorMonitorType {
  int get value {
    switch (this) {
      case ErrorMonitorType.all:
        return 0xffffffff;
      case ErrorMonitorType.battery:
        return 1 << 1;
      case ErrorMonitorType.memory:
        return 1 << 2;
      case ErrorMonitorType.cpu:
        return 1 << 3;
    }
  }
}

/// Add monitoring data during View cycle
enum DeviceMetricsMonitorType {
  /// All data
  all,

  /// Monitor current page's maximum current output
  battery,

  /// Monitor current application memory usage
  memory,

  /// Monitor CPU jump count
  cpu,

  /// Monitor screen frame rate
  fps
}

extension DeviceMetricsMonitorTypeExt on DeviceMetricsMonitorType {
  int get value {
    switch (this) {
      case DeviceMetricsMonitorType.all:
        return 0xffffffff;
      case DeviceMetricsMonitorType.battery:
        return 1 << 1;
      case DeviceMetricsMonitorType.memory:
        return 1 << 2;
      case DeviceMetricsMonitorType.cpu:
        return 1 << 3;
      case DeviceMetricsMonitorType.fps:
        return 1 << 4;
    }
  }
}

///
/// Detection cycle, unit milliseconds MS
///
enum DetectFrequency {
  /// Default detection frequency 500 ms once
  normal,

  /// High frequency collection, 100 ms once
  frequent,

  /// Low frequency collection 1000 ms once
  rare
}

/// RUM discard method
enum FTRUMCacheDiscard {
  /// Discard new logs
  discard,

  /// Discard old logs
  discardOldest
}

/// iOS crash monitoring type.
enum IOSCrashMonitoringType {
  machException,
  signal,
  cppException,
  nsException,
  system,
  applicationState,
  all,
  highCompatibility
}

extension IOSCrashMonitoringTypeExt on IOSCrashMonitoringType {
  int get value {
    switch (this) {
      case IOSCrashMonitoringType.machException:
        return 0x01;
      case IOSCrashMonitoringType.signal:
        return 0x02;
      case IOSCrashMonitoringType.cppException:
        return 0x04;
      case IOSCrashMonitoringType.nsException:
        return 0x08;
      case IOSCrashMonitoringType.system:
        return 0x40;
      case IOSCrashMonitoringType.applicationState:
        return 0x80;
      case IOSCrashMonitoringType.all:
        return 0x01 | 0x02 | 0x04 | 0x08 | 0x40 | 0x80;
      case IOSCrashMonitoringType.highCompatibility:
        return (0x01 | 0x02 | 0x04 | 0x08 | 0x40 | 0x80) & ~0x01;
    }
  }
}
