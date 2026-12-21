//
//  AVSubtitlesLoader.swift
//  THEOplayer_SDK
//
//  Copyright © 2023 THEOplayer. All rights reserved.
//

import Foundation
import AVFoundation
import THEOplayerSDK

class AVSubtitlesLoader: NSObject {
    private(set) static var instances: [AVSubtitlesLoader] = []
    static func addInstance(_ loader: AVSubtitlesLoader) { Self.instances.append(loader) }
    static func removeInstance(by id: String) {
        Self.instances.removeAll { $0._id == id }
    }

    /// The sideloaded tracks. The index of a track is its ID.
    private let tracks: [TextTrackDescription]
    /// The IDs of the tracks whose source could be loaded when the master manifest was last intercepted.
    private var availableTrackIDs: [Int] = []
    private let transformer = SubtitlesTransformer()
    private let synchronizer: SubtitlesSynchronizer?
    private let _id: String
    private var variantTotalDuration: Double = 0
    private var masterVariables: [String: String] = [:]

    init(subtitles: [TextTrackDescription], id: String, player: THEOplayer? = nil) {
        self.tracks = subtitles
        self._id = id
        self.synchronizer = SubtitlesSynchronizer(player: player, tracks: subtitles)
        self.synchronizer?.delegate = self.transformer

        super.init()

        _ = player?.addEventListener(type: PlayerEventTypes.DESTROY, listener: { [weak self] destroyEvent in self?.handleDestroyEvent() })
    }

    #if os(iOS)
    convenience init(subtitles: [TextTrackDescription], id: String, cachingTask: CachingTask? = nil) {
        self.init(subtitles: subtitles, id: id, player: nil)

        _ = cachingTask?.addEventListener(type: CachingTaskEventTypes.STATE_CHANGE, listener: { [weak self] cachingTaskStateChangeEvent in self?.handleCachingTaskStateChangeEvent(task: cachingTask) })
    }
    #endif

    func handleMasterManifest(_ data: Data, url: URL) -> Data? {
        guard let parser = MasterPlaylistParser(data: data, url: url) else {
            print("[AVSubtitlesLoader] ERROR: Couldn't find manifest data")
            return nil
        }

        self.masterVariables = parser.variables
        parser.sideLoadSubtitles(subtitles: self.availableTrackIDs.map { (id: $0, track: self.tracks[$0]) })
        let manifest = parser.manifestData
        self.log(manifest, as: "MASTER")
        return manifest
    }

    func handleVariantManifest(_ data: Data, url: URL) -> Data? {
        guard let parser = VariantPlaylistParser(data: data, url: url, imports: self.masterVariables) else {
            print("[AVSubtitlesLoader] ERROR: Couldn't find variant data")
            return nil
        }

        self.variantTotalDuration = parser.totalPlayListDuration
        let manifest = parser.manifestData
        self.log(manifest, as: "VARIANT")
        return manifest
    }

    func handleSubtitles(_ url: URL) -> Data? {
        guard let id = URLHandler.trackID(fromSubtitleRequest: url),
              self.availableTrackIDs.contains(id) else {
            return nil
        }

        let subtitlem3u8 = self.getSubtitleManifest(forTrack: id)
        self.log(subtitlem3u8, as: "SUBTITLE")
        return subtitlem3u8
    }

    fileprivate func getSubtitleManifest(forTrack id: Int) -> Data {
        let trackDescription: THEOplayerSDK.TextTrackDescription = self.tracks[id]
        let format: THEOplayerSDK.TextTrackFormat = trackDescription.format ?? .WebVTT
        let timestamp: SSTextTrackDescription.WebVttTimestamp? = (trackDescription as? SSTextTrackDescription)?.vttTimestamp
        let autosync: Bool? = (trackDescription as? SSTextTrackDescription)?.automaticTimestampSyncEnabled
        let subtitlesMediaURL: String
        if (timestamp?.localTime == nil && timestamp?.pts == nil && format == .WebVTT && autosync != true) {
            subtitlesMediaURL = trackDescription.src.absoluteString
        } else {
            subtitlesMediaURL = self.transformer.composeTranformationUrl(forTrack: id, contentUrl: trackDescription.src, format: format, timestamp: timestamp)
        }

        // if the variantTotalDuration is equal to zero then we can use a higher number as AVPlayer is not expecting the EXACT duration but the MAXIMUM duration that the stream can reach
        let DEFAULT_DURATION = 604800 // Corresponds to a week in seconds, as AVPplayer didn't handle Int.max as a default value well.
        let subtitleSegmentDuration = self.variantTotalDuration == 0 ? DEFAULT_DURATION : Int(self.variantTotalDuration)

        return PlaylistParser.subtitlePlaylist(segmentURI: subtitlesMediaURL, duration: subtitleSegmentDuration)
    }

    private func log(_ manifest: Data, as name: String) {
        if THEOplayerConnectorSideloadedSubtitle.SHOW_DEBUG_LOGS {
            print("[AVSubtitlesLoader] \(name): +++++++")
            print(String(decoding: manifest, as: UTF8.self))
            print("[AVSubtitlesLoader] \(name): ------")
        }
    }

    private func handleDestroyEvent() {
        Self.removeInstance(by: _id)
    }

    private func validateSubtitles() async -> [Int] {
        var validTrackIDs: [Int] = []
        for (id, subtitle) in tracks.enumerated() {
            if let (_, response) = try? await URLSession.shared.data(from: subtitle.src),
               let httpResponse = response as? HTTPURLResponse,
               200..<300 ~= httpResponse.statusCode {
                validTrackIDs.append(id)
            }
        }
        return validTrackIDs
    }

    #if os(iOS)
    private func handleCachingTaskStateChangeEvent(task: CachingTask?) {
        guard let task,
              task.status == .evicted else { return }
        Self.removeInstance(by: task.id)
    }
    #endif
}

extension AVSubtitlesLoader: MediaPlaylistInterceptor {
    func shouldInterceptPlaylistRequest(type: HlsPlaylistType) -> Bool { true }
    func didInterceptPlaylistRequest(type: HlsPlaylistType, request: URLRequest) async throws -> URLRequest {
        var request = request
        request.setValue(nil, forHTTPHeaderField: "Range")
        request.setValue(nil, forHTTPHeaderField: "If-Range")
        // The subtitle playlist of a sideloaded track has no address of its own: request the subtitle itself.
        if let id = request.url.flatMap(URLHandler.trackID(fromSubtitlePlaylist:)),
           availableTrackIDs.contains(id) {
            request.url = URLHandler.subtitleRequestURL(for: tracks[id].src, trackID: id)
        }
        return request
    }

    func failedToPerformURLRequest(request: URLRequest, response: URLResponse) {
        if THEOplayerConnectorSideloadedSubtitle.SHOW_DEBUG_LOGS {
            print("[AVSubtitlesLoader] failedToPerformURLRequest", request.url?.absoluteString ?? "")
        }
    }

    func shouldInterceptPlaylistResponse(type: HlsPlaylistType) -> Bool { true }
    func didInterceptPlaylistResponse(type: HlsPlaylistType, url: URL, response: URLResponse, data: Data) async throws -> Data {
        if THEOplayerConnectorSideloadedSubtitle.SHOW_DEBUG_LOGS {
            print("[AVSubtitlesLoader] intercept url", url.absoluteString, self)
        }
        let intercepted = await interceptResponse(type: type, url: url, response: response, data: data)
        if intercepted == data {
            print("[AVSubtitlesLoader] keeping original response for url", url.absoluteString, self)
        }
        return intercepted
    }

    private func interceptResponse(type: HlsPlaylistType, url: URL, response: URLResponse, data: Data) async -> Data {
        // After a redirect, the manifest comes from another URL than the requested one.
        let manifestURL = response.url ?? url
        switch type {
        case .master :
            // intercept the master manifest to append the subtitles
            availableTrackIDs = await validateSubtitles()
            if availableTrackIDs.isEmpty { return data }
            return self.handleMasterManifest(data, url: manifestURL) ?? data
        case .video:
            // intercept the variant manifest to get the duration
            if availableTrackIDs.isEmpty { return data }
            return self.handleVariantManifest(data, url: manifestURL) ?? data
        case .subtitles:
            // intercept the subtitle request to respond with the HLS subtitle
            return self.handleSubtitles(url) ?? data
        default:
            break
        }
        return data
    }
}

extension THEOplayer {
    /**
    Sets a source on THEOplayer and activates the side-loaded subtitle helper logic
     
     - Remark:
        - Once used this method, always use it to set a source (even if there are no sideloaded subtitles in it), otherwise the subtitle helper logic can break the playback behavior
     */
    public func setSourceWithSubtitles(source: SourceDescription?) {
        AVSubtitlesLoader.removeInstance(by: String(self.uid))
        if let source = source,
           let sideLoadedTextTracks = SourceValidator.getValidTextTracks(source) {
                let loader = AVSubtitlesLoader(
                    subtitles: sideLoadedTextTracks,
                    id: String(self.uid),
                    player: self
                )
                AVSubtitlesLoader.addInstance(loader)
                self.network.addMediaPlaylistInterceptor(loader)
        }
        
        self.source = source
    }
}

#if os(iOS)
extension Cache {
    /**
    Creates a CachingTask and activates the side-loaded subtitle helper logic

     - Remark:
        - Once used this method, always use it to cache a source (even if there are no sideloaded subtitles in it), otherwise the subtitle helper logic can break the caching behavior
     */
    public func createTaskWithSubtitles(source: SourceDescription, parameters: CachingParameters?) -> CachingTask? {
        guard let cachingTask = createTask(source: source, parameters: parameters) else { return nil }
        if let sideLoadedTextTracks = SourceValidator.getValidTextTracks(source) {
            let loader = AVSubtitlesLoader(
                subtitles: sideLoadedTextTracks,
                id: cachingTask.id,
                cachingTask: cachingTask
            )
            AVSubtitlesLoader.addInstance(loader)
            cachingTask.network.addMediaPlaylistInterceptor(loader)
        }

        return cachingTask
    }
}
#endif

/// A subclass of `TextTrackDescription` which extends and adds additional functionality.
public class SSTextTrackDescription: TextTrackDescription {
    /// A structure that represents the X-TIMESTAMP-MAP tag for WebVTT subtitles in the HLS spec.
    public struct WebVttTimestamp {
        /// The timestamp that represents the MPEGTS property of the X-TIMESTAMP-MAP tag.
        public var pts: String?
        /// The local time that represents the LOCAL property of the X-TIMESTAMP-MAP tag.
        public var localTime: String?

        /// :nodoc:
        public init(pts: String? = nil, localTime: String? = nil) {
            self.pts = pts
            self.localTime = localTime
        }
    }

    /**
     Property that stores the value of the X-TIMESTAMP-MAP tag.

     - Remark:
        - Setting this property will add/replace the X-TIMESTAMP-MAP specified in the WebVTT source. Both `pts` and `localTime` properties should be different than nil.
        - If the source already contains a X-TIMESTAMP-MAP tag, the values will not be automatically set. To get the values, use the `extractSourceTimestamp` method.
     */
    public var vttTimestamp: WebVttTimestamp = .init()

    /**
     When enabled, the player will attempt to synchronize the text track cues with the current playback time by overwriting the presentation timestamp mapping. Defaults to `false`.

     - Remark:
        - Enabling this might cause a brief flash to the first displayed cue. This can occur when a cue is present while the syncing takes effect.
     */
    public var automaticTimestampSyncEnabled: Bool = false

    /**
     Method that returns a closure that provides the values of the X-TIMESTAMP-MAP tag specified in the WebVTT source, represented using the `WebVttTimestamp` structure.

     - Remark:
        - Always returns a timestamp, but if the source does not specify the X-TIMESTAMP-MAP tag then the properties of the timestamp will be nil.
     */
    public func extractSourceTimestamp(completion: @escaping (_ timestamp: WebVttTimestamp, _ error: Error?) -> Void) {
        let task = URLSession.shared.dataTask(with: URLRequest(url: self.src)) { data, res, err in
            if let _data: Data = data,
               let contentString = String(data: _data, encoding: .utf8),
               err == nil {
                if let values: (String, String) = TimestampStringUtils.getTimestampValues(from: contentString) {
                    completion(.init(pts: values.0, localTime: values.1), nil)
                } else {
                    enum _Error: Error, CustomStringConvertible {
                        case timestampNotFound
                        public var description: String {
                            return "Could not find a timestamp in the WebVTT file."
                        }
                    }
                    completion(.init(), _Error.timestampNotFound)
                }
            } else {
                completion(.init(), err)
            }
        }
        task.resume()
    }
}
