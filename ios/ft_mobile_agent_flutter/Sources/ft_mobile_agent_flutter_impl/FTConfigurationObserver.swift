import TrueWatchSDK

/// The context received from Flutter and the native configuration passed to the SDK.
public enum FTConfigurationEvent {
    case base(context: [String: Any], config: FTSDKConfig)
    case log(context: [String: Any], config: FTLoggerConfig)
    case trace(context: [String: Any], config: FTTraceConfig)
    case rum(context: [String: Any], config: FTRumConfig)
}

/// Called synchronously after SDK configuration and before the Flutter callback.
/// Observers should only inspect the configuration, without modifying it or reconfiguring the SDK.
public typealias FTConfigurationObserver = (FTConfigurationEvent) -> Void
