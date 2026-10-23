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
import GuanceSDK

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
            (SwiftAgentPlugin.METHOD_CONFIG, [:]),
            (SwiftAgentPlugin.METHOD_CONFIG, ["datakitUrl": NSNull()]),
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
