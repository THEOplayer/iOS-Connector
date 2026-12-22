//
//  PlayerHandler.swift
//

import ConvivaSDK
import THEOplayerSDK

#if DEBUG
let DEBUG_LOGGING = true
#else
let DEBUG_LOGGING = false
#endif

let ENCODING_TYPE: String = "encoding_type"

protocol THEOConvivaSessionDelegate: AnyObject {
    func onSessionStarted()
    func onSessionEnded()
}

struct THEOConvivaSession {
    struct Source {
        let description: SourceDescription
        let url: String?
    }
    
    var started = false
    var source: Source?
}

class PlayerHandler {
    /// The endpoint to which all the events are sent
    private var currentConvivaSession = THEOConvivaSession()
    weak var sessionDelegate: THEOConvivaSessionDelegate?
    private weak var endpoints: ConvivaEndpoints?
    private weak var storage: ConvivaStorage?
    private var playerState: PlayerState = .CONVIVA_UNKNOWN
    
    private var unreportedEncodingType: String?
    private var encodingTypeIsPending = false
    private enum PendingContentDuration {
        case contentTick
        case validDuration
    }

    private var pendingContentDuration: PendingContentDuration?
        
    init(endpoints: ConvivaEndpoints, storage: ConvivaStorage, convivaMetadata: [String:Any]) {
        self.endpoints = endpoints
        self.storage = storage
    
        // store initial metadata as persistent metadata
        self.storage?.storePersistentMetadata(convivaMetadata)
    }
    
    func setContentInfo(_ contentInfo: [String: Any]) {
        if let storage = self.storage {
            storage.storeMetadata(contentInfo)
            log("videoAnalytics.setContentInfo: \(storage.metadata)")
            self.endpoints?.videoAnalytics.setContentInfo(storage.metadata)
        }
    }
    
    func reportPlaybackEvent(eventType: String, eventDetail: [String: Any]) {
        log("handling reportPlaybackEvent \(eventType)")
        self.endpoints?.videoAnalytics.reportPlaybackEvent(eventType, withAttributes: eventDetail)
    }
    
    func maybeReportPlaybackEnded() {
        log("handling maybeReportPlaybackEnded")
        self.pendingContentDuration = nil
        if self.currentConvivaSession.started {
            // end session on conviva
            self.endpoints?.videoAnalytics.reportPlaybackEnded()
            self.endpoints?.videoAnalytics.cleanup()
            self.sessionDelegate?.onSessionEnded()
            
            // reset the local convivaSession data
            self.currentConvivaSession = THEOConvivaSession()
        }
    }
    
    func maybeReportPlaybackRequested() {
        log("handling maybeReportPlaybackRequested")
        guard !self.currentConvivaSession.started else { return }
        
        // collect and send standard metadata like playerName, assetName, streamUrl, isLive, ...
        self.updateMetadata()
        
        // start session on conviva and send persistent metadata
        if let storage = self.storage {
            self.endpoints?.videoAnalytics.reportPlaybackRequested(storage.persistentMetadata)
        }
        
        // mark conviva session as started
        self.currentConvivaSession.started = true
        if let delegate = self.sessionDelegate {
            delegate.onSessionStarted()
        }
    }
    
    func reportPlaybackFailed(message: String) {
        log("handling reportPlaybackFailed")
        self.pendingContentDuration = nil
        self.endpoints?.videoAnalytics.reportPlaybackFailed(message, contentInfo: nil)
    }
    
    func stopAndStartNewSession(contentInfo: [String: Any]) {
        log("handling stopAndStartNewSession")
        // stop current conviva session
        self.maybeReportPlaybackEnded()
        
        // start new conviva session when not paused. When paused, the session will start once play-out resumes.
        if self.playerState != .CONVIVA_PAUSED {
            self.maybeReportPlaybackRequested()
        }
        
        // store and push the passed metadata
        self.setContentInfo(contentInfo)
        
        // push stored metric that remain valid across the sessions
        self.storage?.metrics.forEach { (key, value) in
            log("videoAnalytics.reportPlaybackMetric from storage [\(key) : \(value)]")
            self.endpoints?.videoAnalytics.reportPlaybackMetric(key, value: value)
        }
        
        // push current player state
        self.reportPlayerState()
    }
    
    private func reportPlayerState() {
        log("videoAnalytics.reportPlaybackMetric [CIS_SSDK_PLAYBACK_METRIC_PLAYER_STATE : \(self.playerState)]")
        self.endpoints?.videoAnalytics.reportPlaybackMetric(CIS_SSDK_PLAYBACK_METRIC_PLAYER_STATE, value: self.playerState.rawValue)
    }

    func play(event: PlayEvent) {
        log("handling play")
        self.maybeReportPlaybackRequested()
    }
    
    func playing(event: PlayingEvent) {
        log("handling playing")
        self.playerState = .CONVIVA_PLAYING
        self.reportPlayerState()
    }
    
    func timeUpdate(currentTimeInMilliseconds: NSNumber, renderedFramerate: NSNumber, droppedFrames: NSNumber, duration: Double?, isClientSideAdPlaying: Bool) {
        if isClientSideAdPlaying {
            self.pendingContentDuration = .contentTick
        } else if self.pendingContentDuration != nil && self.currentConvivaSession.started {
            self.pendingContentDuration = .validDuration
            self.maybeReportPendingContentDuration(duration)
        }

        //log("handling timeUpdate")
        //log("videoAnalytics.reportPlaybackMetric [CIS_SSDK_PLAYBACK_METRIC_PLAY_HEAD_TIME : \(currentTimeInMilliseconds)]")
        //log("videoAnalytics.reportPlaybackMetric [CIS_SSDK_PLAYBACK_METRIC_RENDERED_FRAMERATE : \(renderedFramerate)]")
        //log("videoAnalytics.reportPlaybackMetric [CIS_SSDK_PLAYBACK_METRIC_DROPPED_FRAMES_TOTAL : \(droppedFrames)]")
        self.endpoints?.videoAnalytics.reportPlaybackMetric(CIS_SSDK_PLAYBACK_METRIC_PLAY_HEAD_TIME, value: currentTimeInMilliseconds)
        self.endpoints?.videoAnalytics.reportPlaybackMetric(CIS_SSDK_PLAYBACK_METRIC_RENDERED_FRAMERATE, value: renderedFramerate)
        self.endpoints?.videoAnalytics.reportPlaybackMetric(CIS_SSDK_PLAYBACK_METRIC_DROPPED_FRAMES_TOTAL, value: droppedFrames)
    }
    
    func pause(event: PauseEvent) {
        log("handling pause")
        self.playerState = .CONVIVA_PAUSED
        // On iOS, PAUSE is dispatched right after ENDED, when the Conviva session has already been ended.
        guard self.currentConvivaSession.started else { return }
        self.reportPlayerState()
    }
    
    func waiting(event: WaitingEvent) {
        log("handling waiting")
        self.playerState = .CONVIVA_BUFFERING
        self.reportPlayerState()
    }
    
    func seeking(event: SeekingEvent) {
        log("handling seeking")
        log("videoAnalytics.reportPlaybackMetric [CIS_SSDK_PLAYBACK_METRIC_SEEK_STARTED : \(event.currentTimeInMilliseconds)]")
        self.endpoints?.videoAnalytics.reportPlaybackMetric(CIS_SSDK_PLAYBACK_METRIC_SEEK_STARTED, value: event.currentTimeInMilliseconds)
    }
    
    func seeked(event: SeekedEvent) {
        log("handling seeked")
        log("videoAnalytics.reportPlaybackMetric [CIS_SSDK_PLAYBACK_METRIC_SEEK_ENDED : \(event.currentTimeInMilliseconds)]")
        self.endpoints?.videoAnalytics.reportPlaybackMetric(CIS_SSDK_PLAYBACK_METRIC_SEEK_ENDED, value: event.currentTimeInMilliseconds)
    }
    
    func error(event: ErrorEvent) {
        log("handling error")
        if self.currentConvivaSession.started {
            // end session on conviva with failure
            self.reportPlaybackFailed(message: event.error)
            self.sessionDelegate?.onSessionEnded()
            
            // reset the local convivaSession data
            self.currentConvivaSession = THEOConvivaSession()
        } else {
            self.pendingContentDuration = nil
        }
    }
    
    func networkError(event: NetworkErrorEvent) {
        log("handling networkError")
        let message = event.error?.message ?? Utilities.defaultStringValue
        log("videoAnalytics.reportPlaybackError: \(message) as WARNING")
        self.endpoints?.videoAnalytics.reportPlaybackError(message, errorSeverity: .ERROR_WARNING)
    }
    
    func currentSourceChange(event: CurrentSourceChangeEvent) {
        log("handling currentSourceChange")
        guard let sourceType = event.currentSource?.type else {
            log("not processing currentSourceChange")
            return
        }
        
        /*  EncodingType reporting: The currentSourceChange event is used to extract the encoding type of the internally selected source. For HLS, this event is dispatched right before the sourceChange event. For HESP sources, it is dispatched after the play event, when a valid endpoint has been selected.*/
        
        var calculatedEncodingType: String? = nil
        switch sourceType.lowercased() {
        case "application/vnd.theo.hesp+json":
            calculatedEncodingType = "HESP"
        case "application/x-mpegurl",
            "application/vnd.apple.mpegurl",
            "video/mp2t":
            calculatedEncodingType = "HLS"
        default:
            calculatedEncodingType = nil
        }
        
        if let encodingType = self.storage?.metadataEntryForKey(ENCODING_TYPE) as? String ?? calculatedEncodingType {
            /*  For HESP sources the encodingType is not available at session startup (play event) and encodingType will have been marked as pending. Once the currentSourceChange event is dispatched, this mark indicates the calculated encodingType can be pushed immediately to conviva and the mark can be reset. */
            if self.encodingTypeIsPending {
                self.setContentInfo([ENCODING_TYPE:encodingType])
                self.unreportedEncodingType = nil
                self.encodingTypeIsPending = false
            }
            /*  For HLS sources we cache the encoding type till the play event (Conviva session creation), at which the cached value will be pushed to conviva and the caching is reset to prevent further reporting. */
            else {
                self.unreportedEncodingType = encodingType
            }
        }
    }
    
    func sourceChange(event: SourceChangeEvent, selectedSource: String?) {
        log("handling sourceChange")
        self.pendingContentDuration = nil
        // end the session for the previous source
        if self.currentConvivaSession.source != nil,
           self.currentConvivaSession.source?.description != event.source {
            self.maybeReportPlaybackEnded()
        }
        
        // cleanup storage
        self.storage?.clearAllMetadata()
        self.storage?.clearAllMetrics()
        
        // store source for next session (to be started on PLAY event)
        var newSource: THEOConvivaSession.Source? = nil
        if let source = event.source {
            newSource = .init(description: source, url: selectedSource ?? source.sources.first?.src ?? "unknown")
        }
        self.currentConvivaSession.source = newSource
    }
    
    func ended(event: EndedEvent) {
        log("handling ended")
        self.playerState = .CONVIVA_STOPPED
        self.reportPlayerState()
        self.maybeReportPlaybackEnded()
    }
    
    func updateMetadata() {
        log("handling updateMetadata")
        guard let convivaSessionSource = self.currentConvivaSession.source,
              let url = convivaSessionSource.url else {
            return
        }
        
        var metadata: [String: Any] = [
            CIS_SSDK_METADATA_PLAYER_NAME: self.storage?.metadataEntryForKey(CIS_SSDK_METADATA_PLAYER_NAME) ?? Utilities.playerName,
            CIS_SSDK_METADATA_STREAM_URL: url,
            CIS_SSDK_METADATA_ASSET_NAME: self.storage?.metadataEntryForKey(CIS_SSDK_METADATA_ASSET_NAME) ?? convivaSessionSource.description.metadata?.title ?? Utilities.defaultStringValue,
        ]
        
        let adDescriptionMetadata: [String: Any] = collectAdDescriptionMetadata(from: convivaSessionSource.description)
        metadata.merge(adDescriptionMetadata) { (_, new) in new }
        
        /* EncodingType reporting:
            1. A customer set encodingType always has precedence over the calculated encodingtype
            2. For HLS sources (unreportedEncodingType is set on earlier currentSourceChange event) we can now report the encodingType.
            3. For HESP sources (unreportedEncodingType is still nil) we mark the encodingType as pending, because the currentSourceChange event will be dispatched after the play event).
         */
        if let encodingType = self.storage?.metadataEntryForKey(ENCODING_TYPE) as? String ?? self.unreportedEncodingType {
            log("reporting encodingType \(self.unreportedEncodingType ?? "nil")")
            metadata[ENCODING_TYPE] = encodingType
            self.unreportedEncodingType = nil
        } else {
            self.encodingTypeIsPending = true
            log("marked encodingType as pending")
        }
   
        self.setContentInfo(metadata)
    }
    
    private func collectAdDescriptionMetadata(from sourceDescription: SourceDescription) -> [String: Any] {
        var metadata: [String: Any] = [:]
        if let theoAdDescription = sourceDescription.ads?.first(where: { $0 is THEOAdDescription }) as? THEOAdDescription,
           let streamActivityMonitorId = theoAdDescription.streamActivityMonitorId {
            metadata["streamActivityMonitorId"] = streamActivityMonitorId
        } else if let daiConfiguration = sourceDescription.sources.first?.ssai as? GoogleDAIConfiguration,
                  let streamActivityMonitorId = daiConfiguration.streamActivityMonitorID {
            metadata["streamActivityMonitorId"] = streamActivityMonitorId
            return metadata
        }
        return metadata
    }
    
    func durationChange(event: DurationChangeEvent, isClientSideAdPlaying: Bool) {
        log("handling durationChange")
        if isClientSideAdPlaying {
            self.pendingContentDuration = .contentTick
            return
        }
        switch self.pendingContentDuration {
        case .contentTick:
            break
        case .validDuration:
            self.maybeReportPendingContentDuration(event.duration)
        case nil:
            self.reportContentDuration(event.duration)
        }
    }

    private func maybeReportPendingContentDuration(_ duration: Double?) {
        guard let duration, !duration.isNaN else { return }
        self.pendingContentDuration = nil
        self.reportContentDuration(duration, preserveConfiguredStreamType: true)
    }

    private func reportContentDuration(_ duration: Double?, preserveConfiguredStreamType: Bool = false) {
        var metadata: [String: Any] = [:]
        if let storage = self.storage,
           !storage.hasMetadataEntryForKey(CIS_SSDK_METADATA_IS_LIVE),
           let duration, !duration.isNaN {
            if preserveConfiguredStreamType, let streamType = storage.persistentMetadata[CIS_SSDK_METADATA_IS_LIVE] {
                metadata[CIS_SSDK_METADATA_IS_LIVE] = streamType
                if (streamType as? NSNumber)?.boolValue == false, duration.isFinite {
                    metadata[CIS_SSDK_METADATA_DURATION] = NSNumber(value: duration)
                }
            } else {
                metadata[CIS_SSDK_METADATA_IS_LIVE] = NSNumber(value: duration.isInfinite)
                if duration.isFinite {
                    metadata[CIS_SSDK_METADATA_DURATION] = NSNumber(value: duration)
                }
            }
        }
        self.setContentInfo(metadata)
    }
    
    func onDestroy(event: DestroyEvent) {
        self.destroy()
    }
    
    func destroy() {
        log("destroy")
        self.maybeReportPlaybackEnded()
    }
    
    func encrypted(event: EncryptedEvent) {
        log("encrypted")
        log("videoAnalytics.reportPlaybackEvent \(event.type)")
        self.endpoints?.videoAnalytics.reportPlaybackEvent(event.type, withAttributes: nil)
    }

    func contentProtectionSuccess(event: ContentProtectionSuccessEvent) {
        log("contentProtectionSuccess")
        log("videoAnalytics.reportPlaybackEvent \(event.type)")
        self.endpoints?.videoAnalytics.reportPlaybackEvent(event.type, withAttributes: nil)
    }

    func videoTrackAdded(event: AddTrackEvent, player: THEOplayer) {
        log("videoTrackAdded")
        // With the current player SDK we should only have a single videoTrack with multiple qualities.
        // If more than one videoTrack is supported by the player SDK we should adjust the code.
        guard let videoTrack = event.track as? VideoTrack else { return }
        _ = videoTrack.addRemovableEventListener(
            type: MediaTrackEventTypes.ACTIVE_QUALITY_CHANGED
        ) { [weak self, weak player] activeQualityChangedEvent in
            guard let self, let player else { return }
            self.activeQualityChangedEvent(event: activeQualityChangedEvent, isPlayingAd: player.ads.playing)
        }
    }

    private func activeQualityChangedEvent(event: ActiveQualityChangedEvent, isPlayingAd: Bool) {
        log("activeQualityChangedEvent")
        if let endpoint: CISStreamAnalyticsProtocol = isPlayingAd ? self.endpoints?.adAnalytics : self.endpoints?.videoAnalytics {
            // report bitrate in kbps
            let bitrateValue = NSNumber(value: event.quality.bandwidth / 1000)
            log("endpoint.reportPlaybackMetric [CIS_SSDK_PLAYBACK_METRIC_BITRATE : \(bitrateValue)]")
            endpoint.reportPlaybackMetric(CIS_SSDK_PLAYBACK_METRIC_BITRATE, value: bitrateValue)
            self.storage?.storeMetric(key: CIS_SSDK_PLAYBACK_METRIC_BITRATE, value: bitrateValue)
            
            // report optional average bitrate in kbps
            if let averageBandwidth = event.quality.averageBandwidth {
                let avgBitrateValue = NSNumber(value: averageBandwidth / 1000)
                log("endpoint.reportPlaybackMetric [CIS_SSDK_PLAYBACK_METRIC_AVERAGE_BITRATE : \(avgBitrateValue)]")
                endpoint.reportPlaybackMetric(CIS_SSDK_PLAYBACK_METRIC_AVERAGE_BITRATE, value: avgBitrateValue)
                self.storage?.storeMetric(key: CIS_SSDK_PLAYBACK_METRIC_AVERAGE_BITRATE, value: avgBitrateValue)
            }
        }
    }

    deinit {
        log("deinit")
        self.maybeReportPlaybackEnded()
    }
    
    private func log(_ message: String) {
        if DEBUG_LOGGING {
            print("[THEOplayerConnector-Conviva] PlayerHandler: \(message)")
        }
    }
}
