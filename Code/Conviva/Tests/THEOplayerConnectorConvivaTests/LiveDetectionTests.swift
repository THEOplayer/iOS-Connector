//
//  LiveDetectionTests.swift
//

import XCTest
import THEOplayerSDK
import ConvivaSDK
@testable import THEOplayerConnectorConviva

@MainActor
final class LiveDetectionTests: XCTestCase {
    private let analytics = RecordingAnalytics()
    private lazy var endpoints = ConvivaEndpoints(analytics: analytics)
    private let storage = ConvivaStorage()
    private lazy var handler = PlayerHandler(endpoints: endpoints, storage: storage, convivaMetadata: [:])

    func testVodMetadataAfterClientSidePreroll() {
        assertPrerollHandoff(duration: 120, isLive: false, integration: .google_ima)
    }

    func testLiveMetadataAfterPrerollWithoutAdBreak() {
        assertPrerollHandoff(duration: .infinity, isLive: true, integration: nil)
    }

    func testUnknownDurationOnFirstContentTickAllowsLaterDurationChange() {
        durationChange(10, adPlaying: true)
        handler.play(event: PlayEvent(currentTime: 0))
        tick(duration: .nan)
        assertNoDerivedContentMetadata()

        durationChange(120, adPlaying: false)
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_IS_LIVE).first as? NSNumber, false)
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).first as? NSNumber, 120)
    }

    func testNilContentTickAllowsLaterFiniteTick() {
        handler.play(event: PlayEvent(currentTime: 0))
        durationChange(10, adPlaying: true)
        tick(duration: nil)
        assertNoDerivedContentMetadata()

        tick(duration: 120)
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_IS_LIVE).first as? NSNumber, false)
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).first as? NSNumber, 120)
    }

    func testNaNContentTickAllowsLaterInfiniteTick() {
        handler.play(event: PlayEvent(currentTime: 0))
        durationChange(10, adPlaying: true)
        tick(duration: .nan)
        assertNoDerivedContentMetadata()

        tick(duration: .infinity)
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_IS_LIVE).first as? NSNumber, true)
        XCTAssertTrue(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).isEmpty)
    }

    func testZeroDurationAfterPrerollAllowsLaterLiveDurationChange() {
        handler.play(event: PlayEvent(currentTime: 0))
        durationChange(10, adPlaying: true)
        tick(duration: 0)
        assertNoDerivedContentMetadata()

        durationChange(0, adPlaying: false)
        assertNoDerivedContentMetadata()

        durationChange(.infinity, adPlaying: false)
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_IS_LIVE).first as? NSNumber, true)
        XCTAssertTrue(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).isEmpty)
    }

    func testZeroContentTickAfterPrerollAllowsLaterFiniteTick() {
        handler.play(event: PlayEvent(currentTime: 0))
        durationChange(10, adPlaying: true)
        tick(duration: 0)
        assertNoDerivedContentMetadata()

        tick(duration: 120)
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_IS_LIVE).first as? NSNumber, false)
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).first as? NSNumber, 120)
    }

    func testAdFreeDurationReportsWithPersistentIsLiveFalse() {
        handler = PlayerHandler(endpoints: endpoints, storage: storage, convivaMetadata: [CIS_SSDK_METADATA_IS_LIVE: false])
        handler.play(event: PlayEvent(currentTime: 0))
        durationChange(120, adPlaying: false)

        XCTAssertEqual(analytics.video.playbackRequested.first??[CIS_SSDK_METADATA_IS_LIVE] as? Bool, false)
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).first as? NSNumber, 120)
    }

    func testSourceChangeClearsPendingPrerollMetadata() {
        handler.play(event: PlayEvent(currentTime: 0))
        durationChange(10, adPlaying: true)
        handler.sourceChange(event: SourceChangeEvent(source: TestSources.hls()), selectedSource: nil)

        durationChange(120, adPlaying: false)
        XCTAssertEqual(analytics.video.playbackEndedCount, 0)
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).first as? NSNumber, 120)
    }

    func testNormalEndClearsPendingPrerollMetadata() {
        handler.play(event: PlayEvent(currentTime: 0))
        durationChange(10, adPlaying: true)
        handler.ended(event: EndedEvent(currentTime: 0))

        durationChange(120, adPlaying: false)
        XCTAssertEqual(analytics.video.playbackEndedCount, 1)
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).first as? NSNumber, 120)
    }

    func testFatalErrorClearsPendingPrerollMetadata() {
        handler.play(event: PlayEvent(currentTime: 0))
        durationChange(10, adPlaying: true)
        handler.error(event: ErrorEvent(error: "fatal", errorObject: nil))

        durationChange(120, adPlaying: false)
        XCTAssertEqual(analytics.video.playbackFailed, ["fatal"])
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).first as? NSNumber, 120)
    }

    func testReportPlaybackFailedClearsPendingPrerollMetadata() {
        handler.play(event: PlayEvent(currentTime: 0))
        durationChange(10, adPlaying: true)
        handler.reportPlaybackFailed(message: "fatal")

        XCTAssertEqual(analytics.video.playbackFailed, ["fatal"])
        tick(duration: 120)
        assertNoDerivedContentMetadata()
        durationChange(120, adPlaying: false)
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).first as? NSNumber, 120)
    }

    func testPreStartErrorClearsPendingPrerollMetadata() {
        durationChange(10, adPlaying: true)
        handler.error(event: ErrorEvent(error: "fatal", errorObject: nil))

        durationChange(120, adPlaying: false)
        XCTAssertTrue(analytics.video.playbackFailed.isEmpty)
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).first as? NSNumber, 120)
    }

    func testForwarderWaitsForContentTickAndSamplesPlayerDuration() {
        let player = TestPlayerEventSource()
        _ = PlayerEventForwarder.forwardEvents(from: player, to: handler)
        let adEvents = TestPlayerEventSource()
        let adPlayer = THEOplayer(with: nil)
        let adForwarder = AdEventForwarder(
            player: adPlayer,
            externalEventDispatcher: adEvents,
            handler: AdHandler(endpoints: endpoints, storage: storage)
        )
        let adBreak = MockAdBreak(integration: .google_ima)
        player.adActivity = (true, adBreak.integration)
        player.dispatch(DurationChangeEvent(duration: 10))
        assertNoDerivedContentMetadata()

        player.duration = 120
        player.adActivity = (false, nil)
        player.dispatch(PlayEvent(currentTime: 0))
        player.dispatch(DurationChangeEvent(duration: 80))
        assertNoDerivedContentMetadata()

        withExtendedLifetime(adForwarder) {
            _ = waitForEvent(AdsEventTypes.AD_BREAK_END, on: adEvents, afterAdForwarding: true, after: {
                adEvents.dispatch(AdBreakEndEvent(date: Date(), ad: adBreak))
            })
        }
        XCTAssertEqual(analytics.video.adBreakEndedCount, 1)
        player.dispatch(DurationChangeEvent(duration: 90))
        assertNoDerivedContentMetadata()

        player.dispatch(TimeUpdateEvent(currentTime: 1, currentProgramDateTime: nil))
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).first as? NSNumber, 120)
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_IS_LIVE).first as? NSNumber, false)
    }

    func testForwarderArmsPendingOnAdTickWithoutDurationChange() {
        let player = TestPlayerEventSource()
        _ = PlayerEventForwarder.forwardEvents(from: player, to: handler)
        player.dispatch(PlayEvent(currentTime: 0))

        player.adActivity = (true, nil)
        player.dispatch(TimeUpdateEvent(currentTime: 1, currentProgramDateTime: nil))
        player.adActivity = (false, nil)
        player.dispatch(DurationChangeEvent(duration: 90))
        assertNoDerivedContentMetadata()

        player.duration = 120
        player.dispatch(TimeUpdateEvent(currentTime: 2, currentProgramDateTime: nil))
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).first as? NSNumber, 120)
    }

    func testRealPlayerDefersDurationThroughAdBreakEndUntilContentTick() throws {
        let configuration = THEOplayerConfigurationBuilder()
        configuration.autoIntegrations = false
        let harness = makeHarness(configuration: configuration.build())
        let player = harness.player
        var registeredController: ClientSideAdIntegrationController?
        player.ads.registerClientSideIntegration(integrationId: "conviva-preroll") {
            registeredController = $0
            return NoopClientSideAdHandler()
        }
        let controller = try XCTUnwrap(registeredController)
        let playback = ControlledLinearPlayback()
        try controller.startLinearAdBreak(options: .init(playback: playback))
        defer { controller.endLinearAdBreak() }

        let firstBreak = controller.createAdBreak(params: AdBreakInit(timeOffset: 0))
        let lastBreak = controller.createAdBreak(params: AdBreakInit(timeOffset: 0))
        let firstAd = controller.createAd(params: AdInit(type: "linear"), adBreak: firstBreak)
        let lastAd = controller.createAd(params: AdInit(type: "linear"), adBreak: lastBreak)
        controller.beginAd(ad: firstAd)

        // Between custom breaks the SDK has an active ad but no current break.
        let adDurationEvent = waitForEvent(PlayerEventTypes.DURATION_CHANGE, on: player, timeout: 2, after: {
            let transition = player.ads.addEventListener(type: AdsEventTypes.AD_BREAK_END) { _ in
                XCTAssertTrue(player.ads.playing)
                XCTAssertNil(player.ads.currentAdBreak)
                playback.duration = 10
                playback.paused = false
                controller.updateLinearAdBreak()
            }
            controller.beginAd(ad: lastAd)
            player.ads.removeEventListener(type: AdsEventTypes.AD_BREAK_END, listener: transition)
        })
        XCTAssertEqual(adDurationEvent?.duration, 10)
        XCTAssertEqual(harness.video.playbackRequested.count, 1)
        XCTAssertTrue(harness.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).isEmpty)
        XCTAssertTrue(harness.video.contentInfoValues(CIS_SSDK_METADATA_IS_LIVE).isEmpty)

        controller.endAd(ad: firstAd)
        let ended = waitForEvent(AdsEventTypes.AD_BREAK_END, on: player.ads, timeout: 2, afterAdForwarding: true, after: {
            controller.endAd(ad: lastAd)
        })
        XCTAssertNotNil(ended)
        XCTAssertFalse(player.ads.playing)
        XCTAssertNil(player.ads.currentAdBreak)
        XCTAssertEqual(harness.video.adBreakEndedCount, 2)

        // Keep driving the SDK timeline without media; from here the ad controller is inactive.
        let handoffDurationEvent = waitForEvent(PlayerEventTypes.DURATION_CHANGE, on: player, timeout: 2, after: {
            playback.duration = 90
            controller.updateLinearAdBreak()
        })
        XCTAssertEqual(handoffDurationEvent?.duration, 90)
        XCTAssertTrue(harness.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).isEmpty)
        XCTAssertTrue(harness.video.contentInfoValues(CIS_SSDK_METADATA_IS_LIVE).isEmpty)

        let tick = waitForEvent(PlayerEventTypes.TIME_UPDATE, on: player, timeout: 2, matching: { event in
            guard event.currentTime == 1 else { return false }
            XCTAssertEqual(player.duration, 120)
            XCTAssertEqual(harness.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).first as? NSNumber, 120)
            XCTAssertEqual(harness.video.contentInfoValues(CIS_SSDK_METADATA_IS_LIVE).first as? NSNumber, false)
            return true
        }, after: {
            playback.duration = 120
            playback.currentTime = 1
            controller.updateLinearAdBreak()
        })
        XCTAssertEqual(tick?.currentTime, 1)
    }

    func testPrerollStartupWithLoadedSourceDoesNotReportAdMetadata() {
        let player = TestPlayerEventSource()
        _ = PlayerEventForwarder.forwardEvents(from: player, to: handler)
        player.src = TestSources.bigBuckBunny
        player.dispatch(SourceChangeEvent(source: TestSources.hls()))
        player.adActivity = (true, .google_ima)
        player.duration = 10
        player.dispatch(DurationChangeEvent(duration: 10))
        player.dispatch(PlayEvent(currentTime: 0))

        XCTAssertEqual(analytics.video.playbackRequested.count, 1)
        XCTAssertNil(analytics.video.playbackRequested.first??[CIS_SSDK_METADATA_IS_LIVE])
        XCTAssertNil(analytics.video.playbackRequested.first??[CIS_SSDK_METADATA_DURATION])
        XCTAssertEqual(analytics.video.contentInfos.first?[CIS_SSDK_METADATA_STREAM_URL] as? String, TestSources.bigBuckBunny)
        assertNoDerivedContentMetadata()
    }

    func testKnownServerSideAdBreakDoesNotDeferContentMetadata() {
        for integration in [AdIntegrationKind.theoads, .google_dai, .custom] {
            XCTAssertFalse(PlayerEventForwarder.isClientSideAdPlaying(true, integration: integration))
        }
        handler.durationChange(
            event: DurationChangeEvent(duration: 120),
            isClientSideAdPlaying: PlayerEventForwarder.isClientSideAdPlaying(true, integration: .theoads)
        )
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).first as? NSNumber, 120)
    }

    func testConfiguredIsLiveIsPreservedAfterPreroll() {
        handler = PlayerHandler(endpoints: endpoints, storage: storage, convivaMetadata: [CIS_SSDK_METADATA_IS_LIVE: true])
        handler.play(event: PlayEvent(currentTime: 0))
        durationChange(10, adPlaying: true)
        tick(duration: 120)

        XCTAssertEqual(analytics.video.playbackRequested.first??[CIS_SSDK_METADATA_IS_LIVE] as? Bool, true)
        XCTAssertFalse(analytics.video.contentInfoValues(CIS_SSDK_METADATA_IS_LIVE).contains { $0 as? Bool == false })
        XCTAssertTrue(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).isEmpty)
    }

    func testConfiguredVodReportsContentLengthAfterPreroll() {
        handler = PlayerHandler(endpoints: endpoints, storage: storage, convivaMetadata: [CIS_SSDK_METADATA_IS_LIVE: false])
        handler.play(event: PlayEvent(currentTime: 0))
        durationChange(10, adPlaying: true)
        assertNoDerivedContentMetadata()
        tick(duration: 120)

        XCTAssertEqual(analytics.video.playbackRequested.first??[CIS_SSDK_METADATA_IS_LIVE] as? Bool, false)
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).first as? NSNumber, 120)
    }

    func testConfiguredLiveIsNotOverwrittenAfterInfiniteContentTick() {
        handler = PlayerHandler(endpoints: endpoints, storage: storage, convivaMetadata: [CIS_SSDK_METADATA_IS_LIVE: true])
        handler.play(event: PlayEvent(currentTime: 0))
        durationChange(10, adPlaying: true)
        tick(duration: .infinity)
        durationChange(120, adPlaying: false)

        XCTAssertEqual(analytics.video.playbackRequested.first??[CIS_SSDK_METADATA_IS_LIVE] as? Bool, true)
        XCTAssertFalse(analytics.video.contentInfoValues(CIS_SSDK_METADATA_IS_LIVE).contains { $0 as? Bool == false })
        XCTAssertTrue(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).isEmpty)
    }

    private func assertPrerollHandoff(duration: Double, isLive: Bool, integration: AdIntegrationKind?) {
        let clientSideAd = PlayerEventForwarder.isClientSideAdPlaying(true, integration: integration)
        durationChange(10, adPlaying: clientSideAd)
        tick(duration: duration)
        assertNoDerivedContentMetadata()

        handler.play(event: PlayEvent(currentTime: 0))
        handler.playing(event: PlayingEvent(currentTime: 0))
        tick(duration: 10, adPlaying: clientSideAd)
        durationChange(60, adPlaying: clientSideAd)
        durationChange(90, adPlaying: PlayerEventForwarder.isClientSideAdPlaying(false, integration: integration))
        handler.playing(event: PlayingEvent(currentTime: 0))
        XCTAssertEqual(analytics.video.playbackRequested.count, 1)
        XCTAssertNil(analytics.video.playbackRequested.first??[CIS_SSDK_METADATA_IS_LIVE])
        XCTAssertNil(analytics.video.playbackRequested.first??[CIS_SSDK_METADATA_DURATION])
        assertNoDerivedContentMetadata()

        tick(duration: duration)
        XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_IS_LIVE).first as? NSNumber, NSNumber(value: isLive))
        if isLive {
            XCTAssertTrue(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).isEmpty)
        } else {
            XCTAssertEqual(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).first as? NSNumber, NSNumber(value: duration))
        }
        let contentInfoCount = analytics.video.contentInfos.count
        tick(duration: duration)
        XCTAssertEqual(analytics.video.contentInfos.count, contentInfoCount)
    }

    private func assertNoDerivedContentMetadata(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(analytics.video.contentInfoValues(CIS_SSDK_METADATA_IS_LIVE).isEmpty, file: file, line: line)
        XCTAssertTrue(analytics.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).isEmpty, file: file, line: line)
    }

    private func durationChange(_ duration: Double, adPlaying: Bool) {
        handler.durationChange(event: DurationChangeEvent(duration: duration), isClientSideAdPlaying: adPlaying)
    }

    private func tick(duration: Double?, adPlaying: Bool = false) {
        handler.timeUpdate(
            currentTimeInMilliseconds: 0,
            renderedFramerate: 0,
            droppedFrames: 0,
            duration: duration,
            isClientSideAdPlaying: adPlaying
        )
    }

    // C5
    func testFiniteDurationReportsVodWithDuration() throws {
        let harness = makeHarness()

        let event = waitForEvent(PlayerEventTypes.DURATION_CHANGE, on: harness.player) {
            harness.player.source = TestSources.hls()
            harness.player.play()
        }

        let duration = try XCTUnwrap(event?.duration)
        XCTAssertTrue(duration.isFinite)
        XCTAssertEqual(harness.video.contentInfoValues(CIS_SSDK_METADATA_IS_LIVE).last as? NSNumber, false)
        XCTAssertEqual(harness.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).last as? NSNumber, NSNumber(value: duration))
    }

    // C5
    func testInfiniteDurationReportsLive() throws {
        let endpoint = try fetchTHEOliveDemoEndpoint()
        let harness = makeHarness()

        let event = waitForEvent(PlayerEventTypes.DURATION_CHANGE, on: harness.player) {
            harness.player.source = TestSources.hls(endpoint.hlsSrc)
            harness.player.play()
        }

        XCTAssertEqual(event?.duration, .infinity)
        XCTAssertEqual(harness.video.contentInfoValues(CIS_SSDK_METADATA_IS_LIVE).last as? NSNumber, true)
        XCTAssertTrue(harness.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).isEmpty)
        XCTAssertEqual(harness.video.contentInfoValues(ENCODING_TYPE).first as? String, "HLS")
    }

    // C5
    func testCustomerIsLiveIsNotOverwritten() {
        let harness = makeHarness()
        var contentInfoCountAtPlay = 0

        waitForEvent(PlayerEventTypes.DURATION_CHANGE, on: harness.player) {
            harness.player.source = TestSources.hls()
            harness.connector.setContentInfo([CIS_SSDK_METADATA_IS_LIVE: true])
            harness.player.play()
            contentInfoCountAtPlay = harness.video.contentInfos.count
        }

        let reportedIsLive = harness.video.contentInfoValues(CIS_SSDK_METADATA_IS_LIVE).map { $0 as? Bool }
        XCTAssertGreaterThan(harness.video.contentInfos.count, contentInfoCountAtPlay, "The duration change must have pushed content info")
        XCTAssertFalse(reportedIsLive.isEmpty)
        XCTAssertTrue(reportedIsLive.allSatisfy { $0 == true })
        XCTAssertTrue(harness.video.contentInfoValues(CIS_SSDK_METADATA_DURATION).isEmpty)
    }
}

private struct NoopClientSideAdHandler: ClientSideAdIntegrationHandler {
    func schedule(adDescription: CustomAdDescription) async throws {}
}

@MainActor
private final class ControlledLinearPlayback: LinearAdPlayback {
    var currentTime: Double = 0
    var duration: Double?
    var paused = true
    let ended = false
    let readyState: ReadyState = .HAVE_ENOUGH_DATA
    let error: Error? = nil
    let videoWidth = 0
    let videoHeight = 0
    var volume: Float = 1
    var muted = false

    func play() { paused = false }
    func pause() { paused = true }
}

private final class TestPlayerEventSource: PlayerEventSource {
    private final class Listener: NSObject, EventListener {
        let receive: (any EventProtocol) -> Void

        init<E: EventProtocol>(_ listener: @escaping (E) -> Void) {
            receive = { event in
                if let event = event as? E { listener(event) }
            }
        }
    }

    var src: String?
    var duration: Double?
    var adActivity: (playing: Bool, integration: AdIntegrationKind?) = (false, nil)
    let playbackMetrics: (renderedFramerate: Double, droppedFrames: Int) = (0, 0)
    private var listeners: [String: [Listener]] = [:]

    func addEventListener<E: EventProtocol>(type: EventType<E>, listener: @escaping (E) -> Void) -> any EventListener {
        let token = Listener(listener)
        listeners[type.name, default: []].append(token)
        return token
    }

    func removeEventListener<E: EventProtocol>(type: EventType<E>, listener: any EventListener) {
        listeners[type.name]?.removeAll { $0 === listener as AnyObject }
    }

    func dispatch(_ event: any EventProtocol) {
        listeners[event.type]?.forEach { $0.receive(event) }
    }
}
