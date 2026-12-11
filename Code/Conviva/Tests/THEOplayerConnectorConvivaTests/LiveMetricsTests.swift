//
//  LiveMetricsTests.swift
//

import XCTest
import THEOplayerSDK
@testable import THEOplayerConnectorConviva

final class LiveMetricsTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_796_302_800)

    func testLiveLatencyUsesPlayerLatencyInWholeMilliseconds() {
        let latency = LiveMetrics.liveLatency(duration: .infinity, programDateTime: now.addingTimeInterval(-9), currentLatency: 8.2346, now: now)
        XCTAssertEqual(latency, 8235)
    }

    func testLiveLatencyFallsBackToProgramDateTime() {
        let latency = LiveMetrics.liveLatency(duration: .infinity, programDateTime: now.addingTimeInterval(-7.5), currentLatency: nil, now: now)
        XCTAssertEqual(latency, 7500)
    }

    func testLiveLatencyReportsNothingForVodOrUnknownDuration() {
        XCTAssertNil(LiveMetrics.liveLatency(duration: 600, programDateTime: now.addingTimeInterval(-7.5), currentLatency: nil, now: now))
        XCTAssertNil(LiveMetrics.liveLatency(duration: nil, programDateTime: now.addingTimeInterval(-7.5), currentLatency: nil, now: now))
        XCTAssertNil(LiveMetrics.liveLatency(duration: .nan, programDateTime: now.addingTimeInterval(-7.5), currentLatency: nil, now: now))
    }

    func testLiveLatencyReportsNothingWithoutProgramDateTime() {
        XCTAssertNil(LiveMetrics.liveLatency(duration: .infinity, programDateTime: nil, currentLatency: 8, now: now))
    }

    func testLiveLatencyPassesInvalidLatenciesOnForTheConvivaSdkToReject() {
        XCTAssertEqual(LiveMetrics.liveLatency(duration: .infinity, programDateTime: now, currentLatency: nil, now: now), 0)
        XCTAssertEqual(LiveMetrics.liveLatency(duration: .infinity, programDateTime: now.addingTimeInterval(2), currentLatency: nil, now: now), -2000)
        XCTAssertNil(LiveMetrics.liveLatency(duration: .infinity, programDateTime: now, currentLatency: .nan, now: now))
    }

    func testLiveLatencyReportsNothingOutsideTheInt64Range() {
        XCTAssertNil(LiveMetrics.liveLatency(duration: .infinity, programDateTime: now, currentLatency: .infinity, now: now))
        XCTAssertNil(LiveMetrics.liveLatency(duration: .infinity, programDateTime: now, currentLatency: 1e20, now: now))
    }

    func testIsAtLiveEdgeWithinTenSecondsOfTheLivePoint() {
        XCTAssertEqual(LiveMetrics.isAtLiveEdge(duration: .infinity, seekable: [TimeRange(start: 0, end: 104)], currentTime: 100, paused: false), true)
        XCTAssertEqual(LiveMetrics.isAtLiveEdge(duration: .infinity, seekable: [TimeRange(start: 0, end: 110)], currentTime: 100, paused: false), true)
    }

    func testIsAtLiveEdgeIsFalseBeyondTenSeconds() {
        XCTAssertEqual(LiveMetrics.isAtLiveEdge(duration: .infinity, seekable: [TimeRange(start: 0, end: 110.5)], currentTime: 100, paused: false), false)
    }

    func testIsAtLiveEdgeIsFalseWhilePaused() {
        XCTAssertEqual(LiveMetrics.isAtLiveEdge(duration: .infinity, seekable: [TimeRange(start: 0, end: 101)], currentTime: 100, paused: true), false)
    }

    func testIsAtLiveEdgeIsUnknownForVodUnknownDurationOrEmptySeekable() {
        XCTAssertNil(LiveMetrics.isAtLiveEdge(duration: 600, seekable: [TimeRange(start: 0, end: 600)], currentTime: 100, paused: false))
        XCTAssertNil(LiveMetrics.isAtLiveEdge(duration: nil, seekable: [TimeRange(start: 0, end: 104)], currentTime: 100, paused: false))
        XCTAssertNil(LiveMetrics.isAtLiveEdge(duration: .infinity, seekable: [], currentTime: 100, paused: false))
    }

    func testIsAtLiveEdgeIsUnknownWhenTimingIsNotReady() {
        XCTAssertNil(LiveMetrics.isAtLiveEdge(duration: .infinity, seekable: [TimeRange(start: 0, end: .nan)], currentTime: 100, paused: false))
        XCTAssertNil(LiveMetrics.isAtLiveEdge(duration: .infinity, seekable: [TimeRange(start: 0, end: 104)], currentTime: .nan, paused: false))
    }
}
