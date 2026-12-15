//
//  LiveReportingTests.swift
//

import XCTest
import THEOplayerSDK
import ConvivaSDK
@testable import THEOplayerConnectorConviva

@MainActor
final class LiveReportingTests: XCTestCase {
    private func liveEdgeValues(_ harness: ConvivaHarness) -> [Bool?] {
        harness.video.metricValues(CIS_SSDK_PLAYBACK_METRIC_IS_AT_LIVE_EDGE).map { ($0 as? NSNumber)?.boolValue }
    }

    func testReportsLiveEdgeOnPlayPauseAndResume() throws {
        let endpoint = try fetchTHEOliveDemoEndpoint()
        let harness = makeHarness()

        waitForEvent(PlayerEventTypes.PLAYING, on: harness.player) {
            harness.player.source = TestSources.hls(endpoint.hlsSrc)
            harness.player.play()
        }
        waitUntil("IS_AT_LIVE_EDGE true reported") { self.liveEdgeValues(harness) == [true] }

        waitForEvent(PlayerEventTypes.PAUSE, on: harness.player) { harness.player.pause() }
        XCTAssertEqual(liveEdgeValues(harness), [true, false])

        waitForEvent(PlayerEventTypes.PLAYING, on: harness.player) { harness.player.play() }
        XCTAssertEqual(liveEdgeValues(harness), [true, false, true])
    }

    func testRechecksLiveEdgeWhenAClientSideAdBreakEndsBehindLive() throws {
        let endpoint = try fetchTHEOliveDemoEndpoint()
        // A standalone LiveHandler that treats the test's custom ad breaks as client-side.
        let player = THEOplayer(with: nil)
        let analytics = RecordingAnalytics()
        let endpoints = ConvivaEndpoints(analytics: analytics)
        let handler = LiveHandler(player: player, endpoints: endpoints, isClientSideAdBreak: { _ in true })
        addTeardownBlock {
            handler.onSessionEnded()
            withExtendedLifetime(endpoints) {}
            player.stop()
        }
        var controller: ServerSideAdIntegrationController!
        player.ads.registerServerSideIntegration(integrationId: "live-reporting-tests") {
            controller = $0
            return NoopAdIntegrationHandler()
        }
        let liveEdgeValues = { analytics.video.metricValues(CIS_SSDK_PLAYBACK_METRIC_IS_AT_LIVE_EDGE).map { ($0 as? NSNumber)?.boolValue } }

        handler.onSessionStarted()
        waitForEvent(PlayerEventTypes.PLAYING, on: player) {
            player.source = TestSources.hls(endpoint.hlsSrc)
            player.play()
        }
        waitUntil("IS_AT_LIVE_EDGE true reported") { liveEdgeValues() == [true] }
        let window = (player.seekable.last?.end ?? 0) - (player.seekable.first?.start ?? 0)
        try XCTSkipIf(window < 25, "The THEOlive demo stream's DVR window is too short to seek 20 s behind live")

        let adBreak = controller.createAdBreak(params: AdBreakInit(timeOffset: 0, maxDuration: 30))
        let ad = controller.createAd(params: AdInit(type: "linear", duration: 30), adBreak: adBreak)
        waitForEvent(AdsEventTypes.AD_BREAK_BEGIN, on: player.ads) { controller.beginAd(ad: ad) }
        waitForEvent(PlayerEventTypes.SEEKED, on: player) { player.currentTime = player.currentTime - 20 }
        XCTAssertEqual(liveEdgeValues(), [true], "changes are ignored during a client-side ad break")

        waitForEvent(AdsEventTypes.AD_BREAK_END, on: player.ads) { controller.endAd(ad: ad) }
        XCTAssertEqual(liveEdgeValues(), [true, false])
    }

    func testReportsNoLiveEdgeForVod() {
        let harness = makeHarness()

        waitForEvent(PlayerEventTypes.PLAYING, on: harness.player) {
            harness.player.source = TestSources.hls()
            harness.player.play()
        }
        waitForEvent(PlayerEventTypes.PAUSE, on: harness.player) { harness.player.pause() }

        XCTAssertTrue(liveEdgeValues(harness).isEmpty)
    }

    func testReportsLiveLatencyEveryFiveSeconds() throws {
        let endpoint = try fetchTHEOliveDemoEndpoint()
        let harness = makeHarness()

        waitForEvent(PlayerEventTypes.PLAYING, on: harness.player) {
            harness.player.source = TestSources.hls(endpoint.hlsSrc)
            harness.player.play()
        }
        try XCTSkipIf(harness.player.currentProgramDateTime == nil, "The THEOlive demo stream has no program date time")

        waitUntil("LIVE_LATENCY reported", timeout: 12) {
            !harness.video.metricValues(CIS_SSDK_PLAYBACK_METRIC_LIVE_LATENCY).isEmpty
        }
        let latency = try XCTUnwrap(harness.video.metricValues(CIS_SSDK_PLAYBACK_METRIC_LIVE_LATENCY).first as? NSNumber)
        XCTAssertGreaterThan(latency.int64Value, 0)
    }
}
