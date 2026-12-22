//
//  BasicEventForwarder.swift
//  

import THEOplayerSDK
import THEOplayerConnectorUtilities
import AVFoundation

protocol PlayerEventSource: AnyObject, EventDispatcherProtocol {
    var src: String? { get }
    var duration: Double? { get }
    var adActivity: (playing: Bool, integration: AdIntegrationKind?) { get }
    var playbackMetrics: (renderedFramerate: Double, droppedFrames: Int) { get }
}

extension THEOplayer: PlayerEventSource {
    var adActivity: (playing: Bool, integration: AdIntegrationKind?) {
        (self.ads.playing, self.ads.currentAdBreak?.integration)
    }

    var playbackMetrics: (renderedFramerate: Double, droppedFrames: Int) {
        (self.metrics.renderedFramerate, self.metrics.droppedVideoFrames)
    }
}

/// A handle that registers basic playback listeners on a theoplayer and removes them on deinit
class PlayerEventForwarder {
    private let playerObserver: DispatchObserver
    private let networkObserver: DispatchObserver
    private let videoTrackObserver: DispatchObserver
    
    init(player: THEOplayer, handler: PlayerHandler) {
        self.playerObserver = .init(
            dispatcher: player,
            eventListeners: Self.forwardEvents(from: player, to: handler)
        )
        self.networkObserver = .init(
            dispatcher: player.network,
            eventListeners: [
                player.network.addRemovableEventListener(
                    type: NetworkEventTypes.ERROR,
                    listener: handler.networkError
                )
            ]
        )
        self.videoTrackObserver = .init(
            dispatcher: player.videoTracks,
            eventListeners: [
                player.videoTracks.addRemovableEventListener(type: VideoTrackListEventTypes.ADD_TRACK) { [weak player] event in
                    guard let player else { return }
                    handler.videoTrackAdded(event: event, player: player)
                }
            ]
        )
    }
    
    static func forwardEvents(from player: PlayerEventSource, to handler: PlayerHandler) -> [RemovableEventListenerProtocol] {
        [
            player.addRemovableEventListener(type: PlayerEventTypes.PAUSE, listener: handler.pause),
            player.addRemovableEventListener(type: PlayerEventTypes.PLAY, listener: handler.play),
            player.addRemovableEventListener(type: PlayerEventTypes.SEEKING, listener: handler.seeking),
            player.addRemovableEventListener(type: PlayerEventTypes.SEEKED, listener: handler.seeked),
            player.addRemovableEventListener(type: PlayerEventTypes.DURATION_CHANGE) { [weak player] event in
                guard let player else { return }
                let ads = player.adActivity
                handler.durationChange(
                    event: event,
                    isClientSideAdPlaying: Self.isClientSideAdPlaying(ads.playing, integration: ads.integration)
                )
            },
            player.addRemovableEventListener(type: PlayerEventTypes.WAITING, listener: handler.waiting),
            player.addRemovableEventListener(type: PlayerEventTypes.PLAYING, listener: handler.playing),
            player.addRemovableEventListener(type: PlayerEventTypes.ENDED, listener: handler.ended),
            player.addRemovableEventListener(type: PlayerEventTypes.DESTROY, listener: handler.onDestroy),
            player.addRemovableEventListener(type: PlayerEventTypes.CURRENT_SOURCE_CHANGE, listener: handler.currentSourceChange),
            player.addRemovableEventListener(type: PlayerEventTypes.ENCRYPTED, listener: handler.encrypted),
            player.addRemovableEventListener(type: PlayerEventTypes.CONTENT_PROTECTION_SUCCESS, listener: handler.contentProtectionSuccess),

            player.addRemovableEventListener(type: PlayerEventTypes.TIME_UPDATE) { [weak player] event in
                guard let player else { return }
                let metrics = player.playbackMetrics
                let ads = player.adActivity
                handler.timeUpdate(
                    currentTimeInMilliseconds: event.currentTimeInMilliseconds,
                    renderedFramerate: NSNumber(value: Int(metrics.renderedFramerate.rounded())),
                    droppedFrames: NSNumber(value: metrics.droppedFrames),
                    duration: player.duration,
                    isClientSideAdPlaying: Self.isClientSideAdPlaying(ads.playing, integration: ads.integration)
                )
            },
            player.addRemovableEventListener(type: PlayerEventTypes.SOURCE_CHANGE) { [weak player] event in
                handler.sourceChange(event: event, selectedSource: player?.src)
            },
            player.addRemovableEventListener(type: PlayerEventTypes.ERROR) { errorEvent in
                handler.error(event: errorEvent)
            }
        ]
    }

    static func isClientSideAdPlaying(_ playing: Bool, integration: AdIntegrationKind?) -> Bool {
        playing && (integration == nil || integration == .google_ima)
    }
}
