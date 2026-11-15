import 'const.dart';
import 'src/ft_sampling.dart';
import 'ft_mobile_agent_flutter.dart';

class FTLogger {
  static final FTLogger _singleton = FTLogger._internal();

  factory FTLogger() {
    return _singleton;
  }

  FTLogger._internal();

  /// Output log
  /// [content] Log content
  /// [status] Log status
  /// [property] Additional property parameters (optional)
  /// [isSilence]
  Future<void> logging(String content, FTLogStatus status,
      {Map<String, Object?>? property, bool? isSilence}) async {
    Map<String, Object?> mergedProperties =
        _mergeWithGlobalProperties(property);
    Map<String, dynamic> map = {};
    map["content"] = content;
    map["status"] = status.index;
    map["isSilence"] = isSilence;
    map["property"] = mergedProperties;
    await channel.invokeMethod(methodLogging, map);
  }

  /// Output log with a custom string status.
  Future<void> loggingWithStatusString(String content, String status,
      {Map<String, Object?>? property}) async {
    Map<String, Object?> mergedProperties =
        _mergeWithGlobalProperties(property);
    Map<String, dynamic> map = {};
    map["content"] = content;
    map["status"] = status;
    map["property"] = mergedProperties;
    await channel.invokeMethod(methodLoggingWithStatusString, map);
  }

  /// Configure log output configuration
  /// [sampleRate] Sampling rate
  /// [enableLinkRumData] Whether to link with RUM
  /// [enableCustomLog] Whether to enable custom logs
  /// [printCustomLogToConsole] Whether to print custom logs to console
  /// [logCacheDiscard] Log discard strategy
  /// [logLevelFilters] Log level filters
  /// [globalContext] Custom global parameters
  Future<void> logConfig(
      {double? sampleRate,
      double? logSamplingRate,
      bool? enableLinkRumData,
      bool? enableCustomLog,
      bool? enableWebViewLog,
      bool? printCustomLogToConsole,
      FTLogCacheDiscard? logCacheDiscard,
      int? logCacheLimitCount,
      List<FTLogStatus>? logLevelFilters,
      Map<String, String>? globalContext}) async {
    validateSamplingPercentage('logSamplingRate', logSamplingRate);
    Map<String, dynamic> map = {};
    if (logSamplingRate != null) map['logSamplingRate'] = logSamplingRate;
    map["sampleRate"] = sampleRate;
    map["logType"] = logLevelFilters?.map((e) => e.index).toList();
    map["enableLinkRumData"] = enableLinkRumData;
    map["enableCustomLog"] = enableCustomLog;
    if (enableWebViewLog != null) map["enableWebViewLog"] = enableWebViewLog;
    map["logCacheDiscard"] = logCacheDiscard?.index;
    map["logCacheLimitCount"] = logCacheLimitCount;
    map["printCustomLogToConsole"] = printCustomLogToConsole;
    map["globalContext"] = globalContext;
    await channel.invokeMethod(methodLogConfig, map);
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

/// Set log level
enum FTLogStatus {
  /// Info
  info,

  /// Warning
  warning,

  /// Error
  error,

  /// Critical
  critical,

  /// OK
  ok,
}

/// Log discard method
enum FTLogCacheDiscard {
  /// Discard new logs
  discard,

  /// Discard old logs
  discardOldest
}
