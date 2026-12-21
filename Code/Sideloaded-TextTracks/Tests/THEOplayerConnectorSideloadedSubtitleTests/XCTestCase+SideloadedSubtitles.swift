import Foundation
import Swifter
import XCTest
@testable import THEOplayerConnectorSideloadedSubtitle
import THEOplayerSDK

@MainActor
extension XCTestCase {
    func startOrigin(
        _ origin: HttpServer,
        master: String = "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1000\nvideo.m3u8"
    ) throws -> URL {
        origin["/master.m3u8"] = { _ in .ok(.text(master)) }
        try origin.start(0, forceIPv4: true, priority: .userInitiated)
        return try XCTUnwrap(URL(string: "http://127.0.0.1:\(try origin.port())/master.m3u8"))
    }

    func subtitle(
        on master: URL, _ filename: String, language: String = "en", isDefault: Bool? = nil
    ) -> SSTextTrackDescription {
        let url = master.deletingLastPathComponent().appendingPathComponent(filename)
        return SSTextTrackDescription(
            src: url.absoluteString, srclang: language, isDefault: isDefault,
            kind: .subtitles, label: filename, format: .WebVTT
        )
    }

    func intercept(_ url: URL, type: HlsPlaylistType, with loader: AVSubtitlesLoader) async throws -> String {
        let (data, response) = try await URLSession.shared.data(from: url)
        let rewritten = try await loader.didInterceptPlaylistResponse(type: type, url: url, response: response, data: data)
        return String(decoding: rewritten, as: UTF8.self)
    }

    /// The URI of the rendition that a rewritten master playlist lists for a sideloaded track.
    func renditionURI(for track: TextTrackDescription, in master: String) -> String? {
        master.components(separatedBy: .newlines)
            .first { $0.hasPrefix("#EXT-X-MEDIA:") && $0.contains("NAME=\"\(track.label ?? "")\"") }?
            .components(separatedBy: "URI=\"").last?
            .components(separatedBy: "\"").first
    }

    /// Loads the subtitle playlist of a sideloaded track the way the player does:
    /// it requests the rendition URI of the rewritten master playlist through the interceptor.
    func subtitleLines(
        for track: TextTrackDescription, in master: String, with loader: AVSubtitlesLoader
    ) async throws -> [String] {
        let uri = try XCTUnwrap(renditionURI(for: track, in: master), "No rendition for \(track.src)")
        let request = try await loader.didInterceptPlaylistRequest(
            type: .subtitles, request: URLRequest(url: try XCTUnwrap(URL(string: uri)))
        )
        let url = try XCTUnwrap(request.url)
        let (data, response) = try await URLSession.shared.data(for: request)
        let playlist = try await loader.didInterceptPlaylistResponse(type: .subtitles, url: url, response: response, data: data)
        return String(decoding: playlist, as: UTF8.self).components(separatedBy: "\n")
    }

    func subtitleSegmentURL(
        for track: TextTrackDescription, in master: String, with loader: AVSubtitlesLoader
    ) async throws -> URL {
        let lines = try await subtitleLines(for: track, in: master, with: loader)
        let uri = try XCTUnwrap(lines.first { !$0.isEmpty && !$0.hasPrefix("#") })
        return try XCTUnwrap(URL(string: uri))
    }
}
