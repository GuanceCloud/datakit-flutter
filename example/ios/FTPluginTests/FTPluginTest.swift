//
//  FTPluginTest.swift
//  FTPluginTests
//

import XCTest
import Flutter
#if canImport(ft_mobile_agent_flutter_impl)
@testable import ft_mobile_agent_flutter_impl
#else
@testable import ft_mobile_agent_flutter
#endif
import FTTest
import TrueWatchSDK
import ObjectiveC

final class FTPluginTest: XCTestCase {
    override func setUpWithError() throws {
        FTLog.enable(true)
    }

    override func tearDownWithError() throws {
        SwiftAgentPlugin.setConfigurationObserverForRegistration(nil)
        FTMobileAgent.shutDown()
    }

    func testSdkConfig() throws {
        let event = try configure(SwiftAgentPlugin.METHOD_CONFIG, FTTestUtils.sdkConfigDict())
        guard case let .base(context, config) = event else {
            return XCTFail("Expected a base configuration")
        }
        XCTAssertTrue(FTTypeValidator.validateBase(context, config: config))
        XCTAssertEqual(config.datakitUrl, FTTestUtils.fakeUrl)
        XCTAssertEqual(config.syncPageSize, 100)
        XCTAssertEqual(config.syncSleepTime, 100)
    }

    func testSdkConfigEmpty() throws {
        let event = try configure(SwiftAgentPlugin.METHOD_CONFIG, FTTestUtils.sdkConfigEmptyDict())
        guard case let .base(context, config) = event else {
            return XCTFail("Expected a base configuration")
        }
        XCTAssertTrue(FTTypeValidator.validateBase(context, config: config))
        XCTAssertEqual(config.datakitUrl, FTTestUtils.fakeUrl)
    }

    func testSdkConfigSpecialKey() throws {
        let event = try configure(SwiftAgentPlugin.METHOD_CONFIG, FTTestUtils.sdkConfigSpecialKeyDict())
        guard case let .base(context, config) = event else {
            return XCTFail("Expected a base configuration")
        }
        XCTAssertTrue(FTTypeValidator.validateBase(context, config: config))
        XCTAssertEqual(config.datawayUrl, FTTestUtils.fakeUrl)
        XCTAssertEqual(config.clientToken, "token")
        XCTAssertEqual(config.syncPageSize, 10)
    }

    func testTraceConfig() throws {
        sdkInit()
        let event = try configure(SwiftAgentPlugin.METHOD_TRACE_CONFIG, FTTestUtils.traceConfigDict())
        guard case let .trace(context, config) = event else {
            return XCTFail("Expected a trace configuration")
        }
        XCTAssertTrue(FTTypeValidator.validateTrace(context, config: config))
        XCTAssertEqual(config.sampleRate, 50)
        XCTAssertEqual(config.networkTraceType.rawValue, 1)
    }

    func testTraceConfigEmpty() throws {
        sdkInit()
        let event = try configure(SwiftAgentPlugin.METHOD_TRACE_CONFIG, FTTestUtils.traceConfigEmptyDict())
        guard case let .trace(context, config) = event else {
            return XCTFail("Expected a trace configuration")
        }
        XCTAssertTrue(FTTypeValidator.validateTrace(context, config: config))
    }

    func testLogConfig() throws {
        sdkInit()
        let event = try configure(SwiftAgentPlugin.METHOD_LOG_CONFIG, FTTestUtils.logConfigDict())
        guard case let .log(context, config) = event else {
            return XCTFail("Expected a log configuration")
        }
        XCTAssertTrue(FTTypeValidator.validateLog(context, config: config))
        XCTAssertEqual(config.sampleRate, 40)
        XCTAssertEqual(config.logCacheLimitCount, 10000)
    }

    func testLogConfigEmpty() throws {
        sdkInit()
        let event = try configure(SwiftAgentPlugin.METHOD_LOG_CONFIG, FTTestUtils.logConfigEmptyDict())
        guard case let .log(context, config) = event else {
            return XCTFail("Expected a log configuration")
        }
        XCTAssertTrue(FTTypeValidator.validateLog(context, config: config))
    }

    func testRumConfig() throws {
        sdkInit()
        let event = try configure(SwiftAgentPlugin.METHOD_RUM_CONFIG, FTTestUtils.rumConfigDict())
        guard case let .rum(context, config) = event else {
            return XCTFail("Expected a RUM configuration")
        }
        XCTAssertTrue(FTTypeValidator.validateRUM(context, config: config))
        XCTAssertEqual(config.appid, "app_id")
        XCTAssertEqual(config.sampleRate, 70)
        XCTAssertEqual(config.sessionOnErrorSampleRate, 100)
        XCTAssertEqual(config.freezeDurationMs, 1000)
    }

    func testRumConfigEmpty() throws {
        sdkInit()
        let event = try configure(SwiftAgentPlugin.METHOD_RUM_CONFIG, FTTestUtils.rumConfigEmptyDict())
        guard case let .rum(context, config) = event else {
            return XCTFail("Expected a RUM configuration")
        }
        XCTAssertTrue(FTTypeValidator.validateRUM(context, config: config))
        XCTAssertEqual(config.appid, "app_id")
    }

    func testLaunchPrewarmIntervalDefault() throws {
        sdkInit()
        let event = try configure(SwiftAgentPlugin.METHOD_RUM_CONFIG, ["rumAppId": "app"])
        guard case let .rum(_, config) = event else { return XCTFail("Expected RUM") }
        XCTAssertEqual(config.launchPrewarmInterval, 0)
    }

    func testLaunchPrewarmIntervalMillisecondsAndBoundary() throws {
        sdkInit()
        for interval in [0, 1500, 9_223_372_036_854] {
            let event = try configure(SwiftAgentPlugin.METHOD_RUM_CONFIG,
                ["rumAppId": "app", "launchPrewarmInterval": interval])
            guard case let .rum(_, config) = event else { return XCTFail("Expected RUM") }
            XCTAssertEqual(config.launchPrewarmInterval, interval)
            XCTAssertEqual((config.copy() as? FTRumConfig)?.launchPrewarmInterval, interval)
        }
    }

    func testLaunchPrewarmIntervalInvalidValuesKeepNativeDefault() throws {
        sdkInit()
        for interval in [-1, 9_223_372_036_855] {
            let event = try configure(SwiftAgentPlugin.METHOD_RUM_CONFIG,
                ["rumAppId": "app", "launchPrewarmInterval": interval])
            guard case let .rum(_, config) = event else { return XCTFail("Expected RUM") }
            XCTAssertEqual(config.launchPrewarmInterval, 0)
        }
    }

    func testNativeViewLoadingDefaults() throws {
        sdkInit()
        let event = try configure(SwiftAgentPlugin.METHOD_RUM_CONFIG, ["rumAppId": "app"])
        guard case let .rum(_, config) = event else { return XCTFail("Expected RUM") }
        XCTAssertTrue(config.enableTraceUserViewLoadingTime)
        XCTAssertEqual(config.viewLoadingTimeClassNameExcludes, [String]())
    }

    func testNativeViewLoadingCanBeDisabledWithoutDisablingViews() throws {
        sdkInit()
        let event = try configure(SwiftAgentPlugin.METHOD_RUM_CONFIG,
            ["rumAppId": "app", "enableUserView": true,
             "enableNativeUserViewLoadingTime": false,
             "nativeViewLoadingTimeClassNameExcludes": ["MyApp.SlowController", "OtherController", "MyApp.SlowController", ""]])
        guard case let .rum(_, config) = event else { return XCTFail("Expected RUM") }
        XCTAssertTrue(config.enableTraceUserView)
        XCTAssertFalse(config.enableTraceUserViewLoadingTime)
        XCTAssertEqual(config.viewLoadingTimeClassNameExcludes,
                       ["MyApp.SlowController", "OtherController", "MyApp.SlowController"])
    }

    func testNativeViewLoadingExplicitTrueAndEmptyExclusions() throws {
        sdkInit()
        let event = try configure(SwiftAgentPlugin.METHOD_RUM_CONFIG,
            ["rumAppId": "app", "enableNativeUserViewLoadingTime": true,
             "nativeViewLoadingTimeClassNameExcludes": [String]()])
        guard case let .rum(_, config) = event else { return XCTFail("Expected RUM") }
        XCTAssertTrue(config.enableTraceUserViewLoadingTime)
        XCTAssertEqual(config.viewLoadingTimeClassNameExcludes, [String]())
    }

    func testEndpointlessInitializationAndSharedHosts() throws {
        let event = try configure(SwiftAgentPlugin.METHOD_CONFIG,
                                  ["autoSync": false, "allowWebViewHost": []])
        guard case let .base(_, config) = event else { return XCTFail("Expected base") }
        XCTAssertEqual(config.datakitUrl, "")
        XCTAssertEqual(config.datawayUrl, "")
        XCTAssertEqual(config.allowWebViewHost, [])
    }

    func testFractionalSamplingAndNewFieldPrecedence() throws {
        sdkInit()
        let log = try configure(SwiftAgentPlugin.METHOD_LOG_CONFIG,
            ["sampleRate": 0.9, "logSamplingRate": 12.5, "enableWebViewLog": true])
        guard case let .log(_, logConfig) = log else { return XCTFail("Expected log") }
        XCTAssertEqual(logConfig.logSamplingRate, 12.5)
        XCTAssertTrue(logConfig.enableWebViewLog)
        let trace = try configure(SwiftAgentPlugin.METHOD_TRACE_CONFIG,
            ["sampleRate": 0.9, "traceSamplingRate": 0])
        guard case let .trace(_, traceConfig) = trace else { return XCTFail("Expected trace") }
        XCTAssertEqual(traceConfig.traceSamplingRate, 0)
        let rum = try configure(SwiftAgentPlugin.METHOD_RUM_CONFIG,
            ["rumAppId": "app", "sampleRate": 0.9, "sessionSamplingRate": 12.5,
             "sessionOnErrorSampleRate": 0.9, "sessionOnErrorSamplingRate": 0])
        guard case let .rum(_, rumConfig) = rum else { return XCTFail("Expected RUM") }
        XCTAssertEqual(rumConfig.sessionSamplingRate, 12.5)
        XCTAssertEqual(rumConfig.sessionOnErrorSamplingRate, 0)
        XCTAssertNil(rumConfig.nextViewActionPredicate)
        XCTAssertTrue(rumConfig.networkSettledResourcePredicate is FTRUMTimeBasedNetworkSettledPredicate)
    }

    func testLegacyFractionalProbabilityDoesNotTruncate() throws {
        sdkInit()
        let event = try configure(SwiftAgentPlugin.METHOD_RUM_CONFIG,
            ["rumAppId": "app", "sampleRate": 0.125,
             "sessionOnErrorSampleRate": 0.005])
        guard case let .rum(_, config) = event else { return XCTFail("Expected RUM") }
        XCTAssertEqual(config.sessionSamplingRate, 12.5)
        XCTAssertEqual(config.sessionOnErrorSamplingRate, 0.5)
        XCTAssertNil(config.nextViewActionPredicate)
    }

    func testDeviceMetricsBitmask() throws {
        sdkInit()
        let event = try configure(SwiftAgentPlugin.METHOD_RUM_CONFIG,
            ["rumAppId": "app", "deviceMetricsMonitorType": 12])
        guard case let .rum(_, config) = event else { return XCTFail("Expected RUM") }
        XCTAssertEqual(config.deviceMetricsMonitorType.rawValue, 12)
    }

    func testNativeFirstBaseHostsWinOverLegacyFlutterRumHosts() throws {
        let base = FTSDKConfig()
        base.autoSync = false
        base.allowWebViewHost = []
        FTSDKAgent.start(withConfigOptions: base)
        _ = try configure(SwiftAgentPlugin.METHOD_RUM_CONFIG,
            ["rumAppId": "app", "allowWebViewHost": ["legacy.example.com"]])
        let hosts = FTSDKAgent.sharedInstance().perform(
            NSSelectorFromString("effectiveAllowWebViewHost"))?.takeUnretainedValue() as? [String]
        XCTAssertEqual(hosts, [])
    }

    func testRemotePercentageAndWebViewLogOverrides() {
        let model = FTRemoteConfigModel()
        SwiftAgentPlugin().applyRemoteConfigOverride(model: model, override: [
            "sessionSamplingRate": 12.5, "sessionOnErrorSamplingRate": 0,
            "traceSamplingRate": 0.5, "logSamplingRate": 25.5,
            "sessionReplaySamplingRate": 12.5, "sessionReplayOnErrorSamplingRate": 0,
            "logEnableWebViewLog": true
        ])
        XCTAssertEqual(model.sessionSamplingRate, 12.5)
        XCTAssertEqual(model.sessionOnErrorSamplingRate, 0)
        XCTAssertEqual(model.traceSamplingRate, 0.5)
        XCTAssertEqual(model.logSamplingRate, 25.5)
        XCTAssertEqual(model.sessionReplaySamplingRate, 12.5)
        XCTAssertEqual(model.sessionReplayOnErrorSamplingRate, 0)
        XCTAssertEqual(model.logEnableWebViewLog, true)
    }

    func testConfigurationCallbackIsNilWhenFTTestIsLinked() {
        let plugin = SwiftAgentPlugin()
        let calls: [(String, [String: Any])] = [
            (SwiftAgentPlugin.METHOD_CONFIG, ["datakitUrl": FTTestUtils.fakeUrl, "autoSync": false]),
            (SwiftAgentPlugin.METHOD_LOG_CONFIG, ["sampleRate": 0.4]),
            (SwiftAgentPlugin.METHOD_TRACE_CONFIG, ["sampleRate": 0.5]),
            (SwiftAgentPlugin.METHOD_RUM_CONFIG, ["rumAppId": "app_id", "sampleRate": 0.7])
        ]

        for (method, arguments) in calls {
            var callbackCount = 0
            plugin.handle(FlutterMethodCall(methodName: method, arguments: arguments)) { result in
                callbackCount += 1
                XCTAssertNil(result)
            }
            XCTAssertEqual(callbackCount, 1, method)
        }
    }

    func testMissingRequiredConfigDoesNotNotifyObserver() {
        var observationCount = 0
        let plugin = SwiftAgentPlugin(configurationObserver: { _ in observationCount += 1 })
        let calls: [(String, [String: Any])] = [
            (SwiftAgentPlugin.METHOD_RUM_CONFIG, [:]),
            (SwiftAgentPlugin.METHOD_RUM_CONFIG, ["rumAppId": NSNull()])
        ]

        for (method, arguments) in calls {
            var callbackCount = 0
            plugin.handle(FlutterMethodCall(methodName: method, arguments: arguments)) { result in
                callbackCount += 1
                XCTAssertNil(result)
            }
            XCTAssertEqual(callbackCount, 1)
        }
        XCTAssertEqual(observationCount, 0)
    }

    func testRegistrationObserverIsCapturedByEachInstance() {
        sdkInit()
        var firstCount = 0
        var secondCount = 0
        SwiftAgentPlugin.setConfigurationObserverForRegistration { _ in firstCount += 1 }
        let first = SwiftAgentPlugin.makeRegistrationInstance()
        SwiftAgentPlugin.setConfigurationObserverForRegistration { _ in secondCount += 1 }
        let second = SwiftAgentPlugin.makeRegistrationInstance()

        let call = FlutterMethodCall(methodName: SwiftAgentPlugin.METHOD_LOG_CONFIG, arguments: [:])
        first.handle(call) { XCTAssertNil($0) }
        XCTAssertEqual(firstCount, 1)
        XCTAssertEqual(secondCount, 0)
        second.handle(call) { XCTAssertNil($0) }
        XCTAssertEqual(firstCount, 1)
        XCTAssertEqual(secondCount, 1)

        // Direct initialization does not inherit the observer installed by the host.
        SwiftAgentPlugin().handle(call) { XCTAssertNil($0) }
        XCTAssertEqual(firstCount, 1)
        XCTAssertEqual(secondCount, 1)

        SwiftAgentPlugin.setConfigurationObserverForRegistration(nil)
        SwiftAgentPlugin.makeRegistrationInstance().handle(call) { XCTAssertNil($0) }
        XCTAssertEqual(firstCount, 1)
        XCTAssertEqual(secondCount, 1)
    }

    func testInjectedObserversAreIsolatedBetweenInstances() {
        sdkInit()
        var firstRates: [Int32] = []
        var secondRates: [Int32] = []
        let first = SwiftAgentPlugin(configurationObserver: { event in
            guard case let .log(_, config) = event else { return XCTFail("Expected log") }
            firstRates.append(config.sampleRate)
        })
        let second = SwiftAgentPlugin(configurationObserver: { event in
            guard case let .log(_, config) = event else { return XCTFail("Expected log") }
            secondRates.append(config.sampleRate)
        })

        first.handle(FlutterMethodCall(methodName: SwiftAgentPlugin.METHOD_LOG_CONFIG,
                                      arguments: ["sampleRate": 0.2])) { XCTAssertNil($0) }
        second.handle(FlutterMethodCall(methodName: SwiftAgentPlugin.METHOD_LOG_CONFIG,
                                       arguments: ["sampleRate": 0.8])) { XCTAssertNil($0) }
        XCTAssertEqual(firstRates, [20])
        XCTAssertEqual(secondRates, [80])
    }

    func testValidationFailureDoesNotChangeFlutterCallback() throws {
        sdkInit()
        var validationCount = 0
        _ = try configure(SwiftAgentPlugin.METHOD_RUM_CONFIG, FTTestUtils.rumConfigDict()) { event in
            guard case let .rum(context, config) = event else {
                return XCTFail("Expected a RUM configuration")
            }
            var mismatchedContext = context
            mismatchedContext["sampleRate"] = NSNumber(value: 0.5)
            XCTAssertFalse(FTTypeValidator.validateRUM(mismatchedContext, config: config))
            XCTAssertEqual(config.sampleRate, 70)
            validationCount += 1
        }
        XCTAssertEqual(validationCount, 1)
    }

    func testAutomaticViewsUseNativeIDsAcrossBridgeInstances() throws {
        sdkInit()
        _ = try configure(SwiftAgentPlugin.METHOD_RUM_CONFIG,
                          ["rumAppId": "app", "enableUserView": false])
        try withNativeViewProbe { probe in
            let first = SwiftAgentPlugin()
            let second = SwiftAgentPlugin()
            let firstID = try XCTUnwrap(viewCall(first, SwiftAgentPlugin.METHOD_RUM_START_VIEW,
                ["viewName": "A", "isAutomatic": true, "property": ["route": "A"]]) as? String)
            let secondID = try XCTUnwrap(viewCall(second, SwiftAgentPlugin.METHOD_RUM_START_VIEW,
                ["viewName": "B", "isAutomatic": true]) as? String)
            XCTAssertEqual(probe.starts.count, 2)
            guard probe.starts.count == 2 else { return }
            XCTAssertEqual(probe.starts.map { $0.id }, [firstID, secondID])
            XCTAssertEqual(probe.starts.map { $0.name }, ["A", "B"])
            XCTAssertEqual(probe.starts.map { $0.trackingType }, [1, 1])
            XCTAssertEqual(probe.starts[0].property?["route"] as? String, "A")
            XCTAssertNotEqual(firstID, secondID)

            XCTAssertNil(viewCall(first, SwiftAgentPlugin.METHOD_RUM_STOP_VIEW,
                ["viewId": firstID, "isAutomatic": true]))
            XCTAssertNil(viewCall(second, SwiftAgentPlugin.METHOD_RUM_STOP_VIEW,
                ["viewId": secondID, "isAutomatic": true]))
            XCTAssertEqual(probe.stops, [firstID, secondID])
        }
    }

    func testManualViewCallsKeepNativeManualBehavior() throws {
        sdkInit()
        _ = try configure(SwiftAgentPlugin.METHOD_RUM_CONFIG, ["rumAppId": "app"])
        try withNativeViewProbe { probe in
            let plugin = SwiftAgentPlugin()
            XCTAssertNil(viewCall(plugin, SwiftAgentPlugin.METHOD_RUM_START_VIEW,
                ["viewName": "Manual"]))
            XCTAssertNil(viewCall(plugin, SwiftAgentPlugin.METHOD_RUM_STOP_VIEW, [:]))
            XCTAssertEqual(probe.starts.map { $0.name }, ["Manual"])
            XCTAssertEqual(probe.starts.map { $0.trackingType }, [0])
            XCTAssertEqual(probe.stops, [nil])
        }
    }

    func testAutomaticViewWithoutRUMDoesNotReturnAFakeID() {
        FTMobileAgent.shutDown()
        let result = viewCall(SwiftAgentPlugin(), SwiftAgentPlugin.METHOD_RUM_START_VIEW,
                              ["viewName": "Unavailable", "isAutomatic": true])
        XCTAssertEqual((result as? FlutterError)?.code, "RUM_NOT_READY")
    }

    func testAutomaticStopRequiresAnExplicitViewID() throws {
        sdkInit()
        _ = try configure(SwiftAgentPlugin.METHOD_RUM_CONFIG, ["rumAppId": "app"])
        try withNativeViewProbe { probe in
            let result = viewCall(SwiftAgentPlugin(), SwiftAgentPlugin.METHOD_RUM_STOP_VIEW,
                                  ["isAutomatic": true])
            XCTAssertEqual((result as? FlutterError)?.code, "INVALID_ARGUMENT")
            XCTAssertTrue(probe.stops.isEmpty)
        }
    }

    private final class NativeViewProbe {
        struct Start {
            let id: String
            let name: String
            let property: NSDictionary?
            let trackingType: UInt
        }
        var starts: [Start] = []
        var stops: [String?] = []
    }

    private func withNativeViewProbe(_ body: (NativeViewProbe) throws -> Void) throws {
        let manager = try XCTUnwrap(NSClassFromString("FTRUMManager"))
        let start = try XCTUnwrap(class_getInstanceMethod(manager,
            NSSelectorFromString("startViewWithViewID:viewName:property:trackingType:")))
        let stop = try XCTUnwrap(class_getInstanceMethod(manager,
            NSSelectorFromString("stopViewWithViewID:property:")))
        let probe = NativeViewProbe()
        let startBlock: @convention(block) (AnyObject, NSString, NSString, NSDictionary?, UInt) -> Void = {
            _, id, name, property, type in
            probe.starts.append(.init(id: id as String, name: name as String,
                                      property: property, trackingType: type))
        }
        let stopBlock: @convention(block) (AnyObject, NSString?, NSDictionary?) -> Void = { _, id, _ in
            probe.stops.append(id as String?)
        }
        let startReplacement = imp_implementationWithBlock(startBlock)
        let stopReplacement = imp_implementationWithBlock(stopBlock)
        let originalStart = method_setImplementation(start, startReplacement)
        let originalStop = method_setImplementation(stop, stopReplacement)
        defer {
            method_setImplementation(start, originalStart)
            method_setImplementation(stop, originalStop)
            imp_removeBlock(startReplacement)
            imp_removeBlock(stopReplacement)
        }
        try body(probe)
    }

    private func viewCall(_ plugin: SwiftAgentPlugin, _ method: String,
                          _ arguments: [String: Any]) -> Any? {
        var count = 0
        var value: Any?
        plugin.handle(FlutterMethodCall(methodName: method, arguments: arguments)) {
            count += 1
            value = $0
        }
        XCTAssertEqual(count, 1)
        return value
    }

    private func configure(
        _ method: String,
        _ arguments: [String: Any],
        observer: FTConfigurationObserver? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> FTConfigurationEvent {
        var events: [FTConfigurationEvent] = []
        let plugin = SwiftAgentPlugin(configurationObserver: { event in
            events.append(event)
            observer?(event)
        })
        var callbackCount = 0
        plugin.handle(FlutterMethodCall(methodName: method, arguments: arguments)) { result in
            callbackCount += 1
            XCTAssertNil(result, file: file, line: line)
            XCTAssertEqual(events.count, 1, "Observe before completing the Flutter call", file: file, line: line)
        }

        XCTAssertEqual(callbackCount, 1, file: file, line: line)
        XCTAssertEqual(events.count, 1, file: file, line: line)
        let event = try XCTUnwrap(events.first, file: file, line: line)
        let observedContext: [String: Any]
        switch event {
        case let .base(context, _), let .log(context, _),
             let .trace(context, _), let .rum(context, _):
            observedContext = context
        }
        XCTAssertEqual(observedContext as NSDictionary, arguments as NSDictionary, file: file, line: line)
        return event
    }

    private func sdkInit() {
        let config = FTSDKConfig(datakitUrl: FTTestUtils.fakeUrl)
        config.autoSync = false
        FTMobileAgent.start(withConfigOptions: config)
    }
}
