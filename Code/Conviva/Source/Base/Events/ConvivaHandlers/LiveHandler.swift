//
//  LiveHandler.swift
//

import ConvivaSDK
import THEOplayerSDK
import THEOplayerConnectorUtilities

class LiveHandler: THEOConvivaSessionDelegate {
    // Conviva recommends reporting LIVE_LATENCY every 5 seconds.
    static let liveLatencyInterval: TimeInterval = 5

    private weak var player: THEOplayer?
    private weak var endpoints: ConvivaEndpoints?
    private var isAtLiveEdge: Bool?
    private var playerObserver: DispatchObserver?
    private var liveLatencyTimer: DispatchSourceTimer?

    init(player: THEOplayer, endpoints: ConvivaEndpoints) {
        self.player = player
        self.endpoints = endpoints
    }

    func onSessionStarted() {
        guard let player else { return }
        self.playerObserver = .init(
            dispatcher: player,
            eventListeners: [
                player.addRemovableEventListener(type: PlayerEventTypes.PAUSE) { [weak self] _ in self?.updateLiveEdge() },
                player.addRemovableEventListener(type: PlayerEventTypes.PLAYING) { [weak self] _ in
                    guard let self, self.isAtLiveEdge != true else { return }
                    self.updateLiveEdge()
                },
                player.addRemovableEventListener(type: PlayerEventTypes.SEEKED) { [weak self, weak player] _ in
                    guard let self, let player, !player.paused else { return }
                    self.updateLiveEdge()
                },
            ]
        )
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + Self.liveLatencyInterval, repeating: Self.liveLatencyInterval)
        timer.setEventHandler { [weak self] in
            self?.reportLiveLatency()
        }
        timer.resume()
        self.liveLatencyTimer = timer
        if !player.paused && player.readyState.rawValue >= ReadyState.HAVE_FUTURE_DATA.rawValue {
            self.updateLiveEdge()
        }
    }

    func onSessionEnded() {
        self.stopReporting()
    }

    private func stopReporting() {
        self.playerObserver = nil
        self.liveLatencyTimer?.cancel()
        self.liveLatencyTimer = nil
        self.isAtLiveEdge = nil
    }

    private var isInClientSideAdBreak: Bool {
        self.player?.ads.currentAdBreak?.integration == .google_ima
    }

    private func reportLiveLatency() {
        guard let player, !self.isInClientSideAdBreak,
              let latency = LiveMetrics.liveLatency(
                duration: player.duration,
                programDateTime: player.currentProgramDateTime,
                currentLatency: player.latency.currentLatency
              ) else { return }
        self.endpoints?.videoAnalytics.reportPlaybackMetric(CIS_SSDK_PLAYBACK_METRIC_LIVE_LATENCY, value: latency)
    }

    private func updateLiveEdge() {
        guard let player,
              let isAtLiveEdge = LiveMetrics.isAtLiveEdge(
                duration: player.duration,
                seekable: player.seekable,
                currentTime: player.currentTime,
                paused: player.paused
              ),
              isAtLiveEdge != self.isAtLiveEdge,
              !self.isInClientSideAdBreak else { return }
        self.isAtLiveEdge = isAtLiveEdge
        self.endpoints?.videoAnalytics.reportPlaybackMetric(CIS_SSDK_PLAYBACK_METRIC_IS_AT_LIVE_EDGE, value: NSNumber(value: isAtLiveEdge))
    }

    deinit {
        self.stopReporting()
    }
}
