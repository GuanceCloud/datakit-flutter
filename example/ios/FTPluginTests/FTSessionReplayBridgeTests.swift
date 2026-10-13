//
//  FTSessionReplayBridgeTests.swift
//  FTPluginTests
//
//  Created by hulilei on 2026/6/12.
//

import XCTest
#if canImport(ft_session_replay_flutter_bridge)
@testable import ft_session_replay_flutter_bridge
#else
@testable import ft_session_replay_flutter
#endif
@testable import GuanceSDK

final class FTSessionReplayBridgeTests: XCTestCase {
    func testTelemetryPreservesSDKLogLevelsAndMetadata() {
        let marker = UUID().uuidString
        let received = expectation(description: "SDK replay telemetry")
        received.expectedFulfillmentCount = 3
        let logger = ReplayLogCapture(marker: marker) { _ in received.fulfill() }
        let wasEnabled = FTLog.isLoggerEnabled()
        defer {
            FTLog.sharedInstance().shutDown()
            FTLog.enable(wasEnabled)
        }
        FTLog.enable(true)
        FTLog.add(logger)
        let bridge = FTDefaultSessionReplayBridge()

        bridge.telemetryDebug(["id": "debug-id", "message": "\(marker)-debug"])
        bridge.telemetryError(["kind": "error-kind", "message": "\(marker)-error"])
        bridge.telemetryError([
            "kind": "error-kind", "message": "\(marker)-stack", "stack": "stack trace"
        ])

        wait(for: [received], timeout: 1)
        let messages = logger.messages
        XCTAssertEqual(messages.map { $0.message }, [
            "[Flutter Session Replay][debug-id] \(marker)-debug",
            "[Flutter Session Replay][error-kind] \(marker)-error",
            "[Flutter Session Replay][error-kind] \(marker)-stack\nstack trace"
        ])
        // Objective-C LogStatus defines StatusDebug = 5 and StatusError = 2.
        XCTAssertEqual(messages.map { $0.level.rawValue }, [5, 2, 2])
        XCTAssertEqual(messages.map { $0.function }, [
            "-[FTDefaultSessionReplayBridge telemetryDebug:]",
            "-[FTDefaultSessionReplayBridge telemetryError:]",
            "-[FTDefaultSessionReplayBridge telemetryError:]"
        ])
    }

    func testTelemetryHonorsSDKLogSwitch() {
        let marker = UUID().uuidString
        let controlMessage = "[Flutter Session Replay][control] \(marker)-control"
        let received = expectation(description: "SDK log queue reached control message")
        let logger = ReplayLogCapture(marker: marker) { message in
            if message.message == controlMessage { received.fulfill() }
        }
        let wasEnabled = FTLog.isLoggerEnabled()
        defer {
            FTLog.sharedInstance().shutDown()
            FTLog.enable(wasEnabled)
        }
        FTLog.add(logger)
        let bridge = FTDefaultSessionReplayBridge()

        FTLog.enable(false)
        bridge.telemetryDebug(["id": "disabled", "message": "\(marker)-debug"])
        bridge.telemetryError(["kind": "disabled", "message": "\(marker)-error"])
        FTLog.enable(true)
        // The control message follows earlier submissions on the SDK's serial log queue.
        bridge.telemetryDebug(["id": "control", "message": "\(marker)-control"])

        wait(for: [received], timeout: 1)
        XCTAssertEqual(logger.messages.map { $0.message }, [controlMessage])
    }

    func testNativeNormalSampleStateIsForwarded() {
        let bridge = makeSessionReplayBridge()

        postNativeSampleState(sampled: true, sampledForErrorReplay: false)

        XCTAssertEqual(bridge.sampleStateValue(), .normal)
    }

    func testNativeErrorSampleStateIsForwarded() {
        let bridge = makeSessionReplayBridge()

        postNativeSampleState(sampled: true, sampledForErrorReplay: true)

        XCTAssertEqual(bridge.sampleStateValue(), .error)
    }

    func testNativeNotSampledStateIsForwarded() {
        let bridge = makeSessionReplayBridge()
        postNativeSampleState(sampled: true, sampledForErrorReplay: false)

        postNativeSampleState(sampled: false, sampledForErrorReplay: false)

        XCTAssertEqual(bridge.sampleStateValue(), .none)
    }

    func testSampleStateHandlerReceivesNativePayload() {
        let bridge = makeSessionReplayBridge()
        let expectation = expectation(description: "native sample state")
        bridge.setSampleStateChangedHandler { context in
            if context["sampled"] as? Bool == true,
               context["sampledForErrorReplay"] as? Bool == true {
                expectation.fulfill()
            }
        }

        postNativeSampleState(sampled: true, sampledForErrorReplay: true)

        wait(for: [expectation], timeout: 1)
    }

    func testSampleStateHandlerReceivesLatestStateWhenAttachedLater() {
        let bridge = makeSessionReplayBridge()
        postNativeSampleState(sampled: true, sampledForErrorReplay: false)
        let expectation = expectation(description: "latest sample state")

        bridge.setSampleStateChangedHandler { context in
            if context["sampled"] as? Bool == true,
               context["sampledForErrorReplay"] as? Bool == false {
                expectation.fulfill()
            }
        }

        wait(for: [expectation], timeout: 1)
    }

    func testNewBridgeReceivesProcessLatestSampleState() {
        let sourceBridge = makeSessionReplayBridge()
        postNativeSampleState(sampled: true, sampledForErrorReplay: true)
        XCTAssertEqual(sourceBridge.sampleStateValue(), .error)

        let newBridge = FTDefaultSessionReplayBridge()

        XCTAssertEqual(newBridge.sampleStateValue(), .error)
    }

    func testUnrelatedMessagesDoNotChangeSampleState() {
        let bridge = makeSessionReplayBridge()
        postNativeSampleState(sampled: true, sampledForErrorReplay: false)

        FTModuleManager.sharedInstance().postMessage(
            withKey: "unrelated_message",
            message: ["session_has_replay": false],
            sync: true
        )

        XCTAssertEqual(bridge.sampleStateValue(), .normal)
    }

    func testEachBridgeUsesADistinctExternalRecorderOwner() throws {
        let first = FTDefaultSessionReplayBridge()
        let second = FTDefaultSessionReplayBridge()

        let firstOwner = try XCTUnwrap(
            first.value(forKey: "externalRecorderOwner") as? String
        )
        let secondOwner = try XCTUnwrap(
            second.value(forKey: "externalRecorderOwner") as? String
        )

        XCTAssertTrue(firstOwner.hasPrefix("flutter:"))
        XCTAssertTrue(secondOwner.hasPrefix("flutter:"))
        XCTAssertNotEqual(firstOwner, secondOwner)
    }

    func testExternalRecorderOwnershipIsIdempotent() {
        let bridge = FTDefaultSessionReplayBridge()

        bridge.setExternalRecorderActive(true)
        bridge.setExternalRecorderActive(true)
        XCTAssertEqual(
            bridge.value(forKey: "externalRecorderActive") as? Bool,
            true
        )

        bridge.setExternalRecorderActive(false)
        bridge.setExternalRecorderActive(false)
        XCTAssertEqual(
            bridge.value(forKey: "externalRecorderActive") as? Bool,
            false
        )
    }

    func testSegmentNormalizationMapsFlutterContextAndSource() throws {
        let bridge = makeSessionReplayBridge()
        let segment = """
        {"applicationID":"app-id","sessionID":"session-id","viewID":"view-id","globalContext":{"wgt_id":"widget-id"},"records":[{"type":10,"timestamp":1}]}
        """

        let normalized = try XCTUnwrap(
            bridge.perform(
                NSSelectorFromString("normalizedSegmentFromSegment:viewID:"),
                with: segment,
                with: "view-id"
            )?.takeUnretainedValue() as? String
        )
        let data = try XCTUnwrap(normalized.data(using: .utf8))
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(json["source"] as? String, "flutter")
        XCTAssertNil(json["globalContext"])
        XCTAssertEqual(
            json["bindInfo"] as? [String: String],
            ["wgt_id": "widget-id"]
        )
    }

    private func makeSessionReplayBridge() -> FTDefaultSessionReplayBridge {
        let bridge = FTDefaultSessionReplayBridge()
        postNativeSampleState(sampled: false, sampledForErrorReplay: false)
        return bridge
    }

    private func postNativeSampleState(
        sampled: Bool,
        sampledForErrorReplay: Bool
    ) {
        FTModuleManager.sharedInstance().postMessage(
            withKey: "sr_has_replay",
            message: [
                "session_has_replay": sampled,
                "sampled_for_error_replay": sampledForErrorReplay,
            ],
            sync: true
        )
    }
}

private final class ReplayLogCapture: FTAbstractLogger {
    private let marker: String
    private let onMessage: (FTLogMessage) -> Void
    private let lock = NSLock()
    private var captured: [FTLogMessage] = []

    init(marker: String, onMessage: @escaping (FTLogMessage) -> Void) {
        self.marker = marker
        self.onMessage = onMessage
        super.init()
        loggerQueue = DispatchQueue(label: "test.flutter.replay.log.\(marker)")
    }

    var messages: [FTLogMessage] {
        lock.lock()
        defer { lock.unlock() }
        return captured
    }

    override func log(message: FTLogMessage) {
        guard message.message.contains(marker) else { return }
        lock.lock()
        captured.append(message)
        lock.unlock()
        onMessage(message)
    }
}
