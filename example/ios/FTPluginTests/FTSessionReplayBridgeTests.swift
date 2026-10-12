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
