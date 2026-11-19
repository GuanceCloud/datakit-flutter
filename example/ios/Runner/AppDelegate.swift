import UIKit
import Flutter
import FTTest
#if canImport(ft_mobile_agent_flutter_impl)
import ft_mobile_agent_flutter_impl
#else
import ft_mobile_agent_flutter
#endif
//import TrueWatchSDK

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
      // Native hybrid initialization
//      var config:FTSDKConfig = FTSDKConfig.init(datakitUrl: "http://datakit.url")
//      config.enableSDKDebugLog = true
//      FTMobileAgent.start(withConfigOptions: config)
//      let rum = FTRumConfig(appid:"ios_app_id")
//      rum.enableTrackAppANR = true
//      rum.enableTraceUserView = true
//      rum.enableTraceUserAction = true
//      rum.enableTraceUserResource = true
//      rum.enableTrackAppCrash = true
//      rum.enableTrackAppFreeze = true
//      rum.deviceMetricsMonitorType = .all
//      rum.errorMonitorType = .all
//      FTMobileAgent.sharedInstance().startRum(withConfigOptions: rum)
//      
//      let trace = FTTraceConfig()
//      trace.enableAutoTrace = true
//      trace.enableLinkRumData = true
//      FTMobileAgent.sharedInstance().startTrace(withConfigOptions: trace)
//      
//      let logger = FTLoggerConfig()
//      logger.enableCustomLog = true
//      logger.enableLinkRumData = true
//      logger.printCustomLogToConsole = true
//      FTMobileAgent.sharedInstance().startLogger(withConfigOptions: logger)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    SwiftAgentPlugin.setConfigurationObserverForRegistration { event in
      switch event {
      case let .base(context, config):
        _ = FTTypeValidator.validateBase(context, config: config)
      case let .log(context, config):
        _ = FTTypeValidator.validateLog(context, config: config)
      case let .trace(context, config):
        _ = FTTypeValidator.validateTrace(context, config: config)
      case let .rum(context, config):
        _ = FTTypeValidator.validateRUM(context, config: config)
      }
    }
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
