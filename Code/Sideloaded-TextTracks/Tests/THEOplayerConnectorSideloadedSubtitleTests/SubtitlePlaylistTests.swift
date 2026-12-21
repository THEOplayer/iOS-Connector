import Foundation
import Swifter
import XCTest
@testable import THEOplayerConnectorSideloadedSubtitle
import THEOplayerSDK

@MainActor
final class SubtitlePlaylistTests: XCTestCase {
    private let cue = "\n00:00:01.000 --> 00:00:02.000\nHello\n"

    func testTimestampOverrideReplacesOrInsertsMapThroughRoute() async throws {
        let origin = HttpServer()
        let cue = self.cue
        origin["/mapped.vtt"] = { _ in
            .ok(.text("WEBVTT\nX-TIMESTAMP-MAP=MPEGTS:90000,LOCAL:00:00:00.000\n" + cue))
        }
        origin["/unmapped.vtt"] = { _ in .ok(.text("WEBVTT\n" + cue)) }
        let master = try startOrigin(origin)
        defer { origin.stop() }
        let tracks = ["mapped.vtt", "unmapped.vtt"].map { filename in
            let track = subtitle(on: master, filename)
            track.vttTimestamp = .init(pts: "180000", localTime: "00:00:01.000")
            return track
        }
        let loader = AVSubtitlesLoader(subtitles: tracks, id: #function, player: nil)
        let rewritten = try await intercept(master, type: .master, with: loader)

        for track in tracks {
            let transformedURL = try await subtitleSegmentURL(for: track, in: rewritten, with: loader)
            XCTAssertNotEqual(transformedURL, track.src)
            let (data, response) = try await URLSession.shared.data(from: transformedURL)

            XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
            XCTAssertEqual(
                String(decoding: data, as: UTF8.self),
                "WEBVTT\nX-TIMESTAMP-MAP=MPEGTS:180000,LOCAL:00:00:01.000\n" + cue,
                track.src.lastPathComponent
            )
        }
    }

    func testSubtitlePlaylistUsesOriginOnlyForUnmodifiedWebVTT() async throws {
        let origin = HttpServer()
        origin["/plain.vtt"] = { _ in .ok(.text("WEBVTT\n\n")) }
        origin["/timestamp.vtt"] = { _ in .ok(.text("WEBVTT\n\n")) }
        origin["/autosync.vtt"] = { _ in .ok(.text("WEBVTT\n\n")) }
        origin["/subtitle.srt"] = { _ in .ok(.text("1\n00:00:01,000 --> 00:00:02,000\nHello\n")) }
        let master = try startOrigin(origin)
        defer { origin.stop() }

        let plain = subtitle(on: master, "plain.vtt")
        let timestamped = subtitle(on: master, "timestamp.vtt")
        timestamped.vttTimestamp = .init(pts: "90000", localTime: "00:00:00.000")
        let autosync = subtitle(on: master, "autosync.vtt")
        autosync.automaticTimestampSyncEnabled = true
        let srt = subtitle(on: master, "subtitle.srt")
        srt.format = .SRT
        let tracks = [plain, timestamped, autosync, srt]
        let loader = AVSubtitlesLoader(subtitles: tracks, id: #function, player: nil)
        let rewritten = try await intercept(master, type: .master, with: loader)

        let plainURL = try await subtitleSegmentURL(for: plain, in: rewritten, with: loader)
        XCTAssertEqual(plainURL, plain.src)
        for (id, track) in tracks.enumerated().dropFirst() {
            let url = try await subtitleSegmentURL(for: track, in: rewritten, with: loader)
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            XCTAssertEqual(url.host, "localhost")
            XCTAssertEqual(url.path, "/transformSubtitle")
            XCTAssertEqual(items?.first { $0.name == "id" }?.value, String(id))
            XCTAssertNotNil(items?.first { $0.name == "t" }?.value)
        }
    }

    func testSourceValidatorFiltersNonSubtitlesAndIncompleteURLs() {
        let master = URL(string: "https://example.com/master.m3u8")!
        let valid = subtitle(on: master, "valid.vtt")
        let captions = subtitle(on: master, "captions.vtt")
        captions.kind = .captions
        let relative = SSTextTrackDescription(src: "relative.vtt", srclang: "en", kind: .subtitles)
        let hostless = SSTextTrackDescription(src: "file:///subtitle.vtt", srclang: "en", kind: .subtitles)
        let video = TypedSource(src: master.absoluteString, type: "application/x-mpegurl")

        let mixed = SourceDescription(source: video, textTracks: [captions, relative, valid, hostless])
        XCTAssertEqual(SourceValidator.getValidTextTracks(mixed)?.map(\.src), [valid.src])

        let invalid = SourceDescription(source: video, textTracks: [captions, relative, hostless])
        XCTAssertNil(SourceValidator.getValidTextTracks(invalid))
    }

    func testMasterDropsSubtitleWithNonSuccessStatus() async throws {
        let origin = HttpServer()
        let vtt = "WEBVTT\n" + cue
        origin["/valid.vtt"] = { _ in .ok(.text(vtt)) }
        origin["/missing.vtt"] = { _ in
            .raw(404, "Not Found", ["Content-Type": "text/vtt"], { try $0.write([UInt8](vtt.utf8)) })
        }
        let master = try startOrigin(origin)
        defer { origin.stop() }
        let valid = subtitle(on: master, "valid.vtt")
        let missing = subtitle(on: master, "missing.vtt")
        let loader = AVSubtitlesLoader(subtitles: [valid, missing], id: #function, player: nil)

        let rewritten = try await intercept(master, type: .master, with: loader)

        let validURL = try await subtitleSegmentURL(for: valid, in: rewritten, with: loader)
        XCTAssertEqual(validURL, valid.src)
        XCTAssertNil(renditionURI(for: missing, in: rewritten))
        XCTAssertNil(loader.handleSubtitles(URLHandler.subtitleRequestURL(for: missing.src, trackID: 1)))
    }

    func testMasterRewritesExistingSubtitleGroupAndAddsRenditions() throws {
        let master = URL(string: "https://example.com/vod/master.m3u8")!
        let playlist = """
            #EXTM3U
            #EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="original",NAME="In-band",URI="subs/original%20track.m3u8",LANGUAGE="es",DEFAULT=NO,AUTOSELECT=YES
            #EXT-X-STREAM-INF:BANDWIDTH=1000,SUBTITLES="original"
            video.m3u8
            """
        let english = subtitle(on: master, "english.vtt", language: "en", isDefault: true)
        let french = subtitle(on: master, "french track.vtt", language: "fr", isDefault: false)
        let parser = try XCTUnwrap(MasterPlaylistParser(data: Data(playlist.utf8), url: master))
        parser.sideLoadSubtitles(subtitles: [(id: 0, track: english), (id: 1, track: french)])
        let lines = String(decoding: parser.manifestData, as: UTF8.self).components(separatedBy: "\n")
        let renditions = lines.filter { $0.hasPrefix("#EXT-X-MEDIA:") }

        XCTAssertEqual(renditions.count, 3)
        for rendition in renditions {
            XCTAssertTrue(rendition.contains("TYPE=SUBTITLES"))
            XCTAssertTrue(rendition.contains("GROUP-ID=\"THEOsubs\""))
        }
        XCTAssertEqual(renditions.filter { $0.contains("DEFAULT=YES") }.count, 1)

        XCTAssertTrue(renditions.contains { $0.contains("NAME=\"In-band\"") })
        let en = try XCTUnwrap(renditions.first { $0.contains("LANGUAGE=\"en\"") })
        XCTAssertTrue(en.contains("DEFAULT=YES"))
        XCTAssertTrue(en.contains("URI=\"\(URLHandler.subtitlePlaylistURI(forTrack: 0))\""))
        let fr = try XCTUnwrap(renditions.first { $0.contains("LANGUAGE=\"fr\"") })
        XCTAssertTrue(fr.contains("DEFAULT=NO"))
        XCTAssertTrue(fr.contains("URI=\"\(URLHandler.subtitlePlaylistURI(forTrack: 1))\""))
        XCTAssertEqual(renditions.map { $0.components(separatedBy: "LANGUAGE=\"")[1].prefix(2) }, ["en", "fr", "es"])
        let variant = try XCTUnwrap(lines.first { $0.hasPrefix("#EXT-X-STREAM-INF:") })
        XCTAssertTrue(variant.contains("SUBTITLES=\"THEOsubs\""))
    }

    func testSubtitleTargetDurationUsesFallbackThenSumOfVariantSegments() async throws {
        let origin = HttpServer()
        origin["/subtitle.vtt"] = { _ in .ok(.text("WEBVTT\n\n")) }
        origin["/video.m3u8"] = { _ in .ok(.text("""
            #EXTM3U
            #EXT-X-TARGETDURATION:6
            #EXT-X-PLAYLIST-TYPE:VOD
            #EXTINF:3.250,
            first.ts
            #EXTINF:5.750,
            second.ts
            #EXT-X-ENDLIST
            """)) }
        let master = try startOrigin(origin)
        defer { origin.stop() }
        let track = subtitle(on: master, "subtitle.vtt")
        let loader = AVSubtitlesLoader(subtitles: [track], id: #function, player: nil)
        let rewritten = try await intercept(master, type: .master, with: loader)

        let fallbackLines = try await subtitleLines(for: track, in: rewritten, with: loader)
        XCTAssertTrue(fallbackLines.contains("#EXT-X-TARGETDURATION:604800"))

        let variant = master.deletingLastPathComponent().appendingPathComponent("video.m3u8")
        _ = try await intercept(variant, type: .video, with: loader)

        let lines = try await subtitleLines(for: track, in: rewritten, with: loader)
        XCTAssertTrue(lines.contains("#EXT-X-TARGETDURATION:9"))
    }

    func testSourceValidatorAcceptsFragmentAndIPv6Host() {
        let fragment = SSTextTrackDescription(src: "https://example.com/subs/en.vtt#t=10", srclang: "en", kind: .subtitles)
        let ipv6 = SSTextTrackDescription(src: "http://[2001:db8::1]/subs/en.vtt", srclang: "en", kind: .subtitles)
        let video = TypedSource(src: "https://example.com/master.m3u8", type: "application/x-mpegurl")

        let source = SourceDescription(source: video, textTracks: [fragment, ipv6])
        XCTAssertEqual(SourceValidator.getValidTextTracks(source)?.map(\.src), [fragment.src, ipv6.src])
    }

    func testSubtitleWithAFragmentInItsURLIsLoaded() async throws {
        let origin = HttpServer()
        origin["/chapter.vtt"] = { _ in .ok(.text("WEBVTT\n\n")) }
        let master = try startOrigin(origin)
        defer { origin.stop() }
        let track = SSTextTrackDescription(
            src: master.deletingLastPathComponent().absoluteString + "chapter.vtt#t=10", srclang: "en", kind: .subtitles, label: "Chapter"
        )
        let video = TypedSource(src: master.absoluteString, type: "application/x-mpegurl")
        let valid = try XCTUnwrap(SourceValidator.getValidTextTracks(SourceDescription(source: video, textTracks: [track])))
        let loader = AVSubtitlesLoader(subtitles: valid, id: #function, player: nil)

        let rewritten = try await intercept(master, type: .master, with: loader)
        let segmentURL = try await subtitleSegmentURL(for: track, in: rewritten, with: loader)

        XCTAssertEqual(segmentURL, track.src)
        let (_, response) = try await URLSession.shared.data(from: segmentURL)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
    }

    func testPlaylistsAreNotRequestedASecondTime() async throws {
        let origin = HttpServer()
        let lock = NSLock()
        var requests: [String: Int] = [:]
        // A URL that can be used only once: a second request is refused.
        func once(_ playlist: String) -> ((HttpRequest) -> HttpResponse) {
            { request in
                let count = lock.withLock { () -> Int in
                    requests[request.path, default: 0] += 1
                    return requests[request.path, default: 0]
                }
                return count == 1 ? .ok(.text(playlist)) : .forbidden
            }
        }
        origin["/video.m3u8"] = once("#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXTINF:6.000,\nfirst.ts\n#EXT-X-ENDLIST\n")
        origin["/subtitle.vtt"] = { _ in .ok(.text("WEBVTT\n\n")) }
        let master = try startOrigin(origin)
        defer { origin.stop() }
        origin["/master.m3u8"] = once("#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1000\nvideo.m3u8\n")
        let directory = master.deletingLastPathComponent().absoluteString
        let track = subtitle(on: master, "subtitle.vtt")
        let loader = AVSubtitlesLoader(subtitles: [track], id: #function, player: nil)

        let rewrittenMaster = try await intercept(master, type: .master, with: loader)
        let rewrittenVariant = try await intercept(try XCTUnwrap(URL(string: directory + "video.m3u8")), type: .video, with: loader)

        XCTAssertNotNil(renditionURI(for: track, in: rewrittenMaster))
        XCTAssertTrue(rewrittenMaster.contains("\n\(directory)video.m3u8\n"), rewrittenMaster)
        XCTAssertTrue(rewrittenVariant.contains("\n\(directory)first.ts\n"), rewrittenVariant)
        XCTAssertEqual(lock.withLock { requests }, ["/master.m3u8": 1, "/video.m3u8": 1])
    }

    func testEveryPlaylistResponseIsRewrittenFromItsOwnData() async throws {
        let origin = HttpServer()
        origin["/subtitle.vtt"] = { _ in .ok(.text("WEBVTT\n\n")) }
        let master = try startOrigin(origin)
        defer { origin.stop() }
        let directory = master.deletingLastPathComponent().absoluteString
        let track = subtitle(on: master, "subtitle.vtt")
        let loader = AVSubtitlesLoader(subtitles: [track], id: #function, player: nil)
        let rewrittenMaster = try await intercept(master, type: .master, with: loader)
        // The origin does not serve this live playlist: only the data of each response can be used.
        let live = try XCTUnwrap(URL(string: directory + "live.m3u8"))
        let response = try XCTUnwrap(HTTPURLResponse(url: live, statusCode: 200, httpVersion: nil, headerFields: nil))
        func rewrite(_ playlist: String) async throws -> String {
            let data = try await loader.didInterceptPlaylistResponse(type: .video, url: live, response: response, data: Data(playlist.utf8))
            return String(decoding: data, as: UTF8.self)
        }

        let first = try await rewrite("#EXTM3U\n#EXTINF:4.000,\nseg1.ts\n")
        let firstLines = try await subtitleLines(for: track, in: rewrittenMaster, with: loader)
        let second = try await rewrite("#EXTM3U\n#EXTINF:4.000,\nseg2.ts\n#EXTINF:4.000,\nseg3.ts\n")
        let secondLines = try await subtitleLines(for: track, in: rewrittenMaster, with: loader)

        XCTAssertEqual(first, "#EXTM3U\n#EXTINF:4.000,\n\(directory)seg1.ts\n")
        XCTAssertTrue(firstLines.contains("#EXT-X-TARGETDURATION:4"))
        XCTAssertEqual(second, "#EXTM3U\n#EXTINF:4.000,\n\(directory)seg2.ts\n#EXTINF:4.000,\n\(directory)seg3.ts\n")
        XCTAssertTrue(secondLines.contains("#EXT-X-TARGETDURATION:8"))
    }

    func testSubtitlePlaylistRequestGoesToTheSourceOfItsTrack() async throws {
        let origin = HttpServer()
        origin["/signed.vtt"] = { _ in .ok(.text("WEBVTT\n\n")) }
        let master = try startOrigin(origin)
        defer { origin.stop() }
        let track = SSTextTrackDescription(
            src: master.deletingLastPathComponent().absoluteString + "signed.vtt?sig=ab%2Bcd%2Fef%3D",
            srclang: "en", kind: .subtitles, label: "Signed"
        )
        let loader = AVSubtitlesLoader(subtitles: [track], id: #function, player: nil)
        let rewritten = try await intercept(master, type: .master, with: loader)
        let uri = try XCTUnwrap(renditionURI(for: track, in: rewritten))
        XCTAssertEqual(uri, URLHandler.subtitlePlaylistURI(forTrack: 0))

        var request = URLRequest(url: try XCTUnwrap(URL(string: uri)))
        request.setValue("Bearer token", forHTTPHeaderField: "Authorization")
        request.setValue("bytes=0-1", forHTTPHeaderField: "Range")
        let sideloaded = try await loader.didInterceptPlaylistRequest(type: .subtitles, request: request)

        XCTAssertEqual(sideloaded.url?.absoluteString, track.src.absoluteString + "#sideloaded-subtitle-0")
        XCTAssertEqual(sideloaded.value(forHTTPHeaderField: "Authorization"), "Bearer token")
        XCTAssertNil(sideloaded.value(forHTTPHeaderField: "Range"))

        // A subtitle playlist of the stream itself is requested and answered as it is.
        let inBand = try XCTUnwrap(URL(string: "https://cdn.example.com/subs/0.m3u8"))
        let inBandRequest = try await loader.didInterceptPlaylistRequest(type: .subtitles, request: URLRequest(url: inBand))
        XCTAssertEqual(inBandRequest.url, inBand)
        let playlist = Data("#EXTM3U\n#EXTINF:6,\nhttps://cdn.example.com/subs/0.vtt\n".utf8)
        let response = try XCTUnwrap(HTTPURLResponse(url: inBand, statusCode: 200, httpVersion: nil, headerFields: nil))
        let answered = try await loader.didInterceptPlaylistResponse(type: .subtitles, url: inBand, response: response, data: playlist)
        XCTAssertEqual(answered, playlist)
    }

    func testTracksWithTheSameSourceKeepTheirOwnTimestamp() async throws {
        let origin = HttpServer()
        let cue = self.cue
        origin["/shared.vtt"] = { _ in .ok(.text("WEBVTT\n" + cue)) }
        let master = try startOrigin(origin)
        defer { origin.stop() }
        let tracks = [("Early", "90000"), ("Late", "180000")].map { label, pts in
            let track = subtitle(on: master, "shared.vtt")
            track.label = label
            track.vttTimestamp = .init(pts: pts, localTime: "00:00:00.000")
            return track
        }
        let loader = AVSubtitlesLoader(subtitles: tracks, id: #function, player: nil)
        let rewritten = try await intercept(master, type: .master, with: loader)

        // The player loads both subtitle playlists before it requests a subtitle.
        let earlyURL = try await subtitleSegmentURL(for: tracks[0], in: rewritten, with: loader)
        let lateURL = try await subtitleSegmentURL(for: tracks[1], in: rewritten, with: loader)

        for (url, pts) in [(earlyURL, "90000"), (lateURL, "180000")] {
            let (data, _) = try await URLSession.shared.data(from: url)
            XCTAssertEqual(String(decoding: data, as: UTF8.self), "WEBVTT\nX-TIMESTAMP-MAP=MPEGTS:\(pts),LOCAL:00:00:00.000\n" + cue)
        }
    }

    func testVariantImportsTheVariablesOfTheLastMasterOfItsOwnSource() async throws {
        let origin = HttpServer()
        origin["/subtitle.vtt"] = { _ in .ok(.text("WEBVTT\n\n")) }
        let master = try startOrigin(origin)
        defer { origin.stop() }
        let variant = try XCTUnwrap(URL(string: master.deletingLastPathComponent().absoluteString + "video.m3u8"))
        let track = subtitle(on: master, "subtitle.vtt")
        func rewrite(_ playlist: String, of url: URL, type: HlsPlaylistType, with loader: AVSubtitlesLoader) async throws -> [String] {
            let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            let data = try await loader.didInterceptPlaylistResponse(type: type, url: url, response: response, data: Data(playlist.utf8))
            return String(decoding: data, as: UTF8.self).components(separatedBy: "\n")
        }
        func masterPlaylist(cdn: String) -> String {
            "#EXTM3U\n#EXT-X-DEFINE:NAME=\"cdn\",VALUE=\"\(cdn)\"\n#EXT-X-STREAM-INF:BANDWIDTH=1000\nvideo.m3u8\n"
        }
        let variantPlaylist = "#EXTM3U\n#EXT-X-DEFINE:IMPORT=\"cdn\"\n#EXTINF:6,\n{$cdn}/seg.ts\n"
        let loader = AVSubtitlesLoader(subtitles: [track], id: #function, player: nil)
        let otherLoader = AVSubtitlesLoader(subtitles: [track], id: #function + "other", player: nil)

        _ = try await rewrite(masterPlaylist(cdn: "https://a.example.com"), of: master, type: .master, with: loader)
        _ = try await rewrite("#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1000\nvideo.m3u8\n", of: master, type: .master, with: otherLoader)
        let first = try await rewrite(variantPlaylist, of: variant, type: .video, with: loader)
        let other = try await rewrite(variantPlaylist, of: variant, type: .video, with: otherLoader)
        _ = try await rewrite(masterPlaylist(cdn: "https://b.example.com"), of: master, type: .master, with: loader)
        let refreshed = try await rewrite(variantPlaylist, of: variant, type: .video, with: loader)

        XCTAssertEqual(first[3], "https://a.example.com/seg.ts")
        XCTAssertEqual(other[3], "{$cdn}/seg.ts")
        XCTAssertEqual(refreshed[3], "https://b.example.com/seg.ts")
    }

    #if os(iOS)
    func testCachingTasksKeepDifferentSourcesAndSubtitleLoaders() async throws {
        let origin = HttpServer()
        origin["/second.m3u8"] = { _ in .ok(.text("#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1000\nvideo.m3u8")) }
        origin["/first.vtt"] = { _ in .ok(.text("WEBVTT\n\n")) }
        origin["/second.vtt"] = { _ in .ok(.text("WEBVTT\n\n")) }
        let firstMaster = try startOrigin(origin)
        defer { origin.stop() }
        let secondMaster = firstMaster.deletingLastPathComponent().appendingPathComponent("second.m3u8")
        let firstTrack = subtitle(on: firstMaster, "first.vtt")
        let secondTrack = subtitle(on: secondMaster, "second.vtt")
        let countBefore = AVSubtitlesLoader.instances.count

        func createTask(for master: URL, track: SSTextTrackDescription) throws -> CachingTask {
            let video = TypedSource(src: master.absoluteString, type: "application/x-mpegurl")
            let source = SourceDescription(source: video, textTracks: [track])
            return try XCTUnwrap(THEOplayer.cache.createTaskWithSubtitles(source: source, parameters: nil))
        }

        let first = try createTask(for: firstMaster, track: firstTrack)
        defer {
            first.remove()
            AVSubtitlesLoader.removeInstance(by: first.id)
        }
        let firstLoader = try XCTUnwrap(AVSubtitlesLoader.instances.last)
        let second = try createTask(for: secondMaster, track: secondTrack)
        defer {
            second.remove()
            AVSubtitlesLoader.removeInstance(by: second.id)
        }
        let secondLoader = try XCTUnwrap(AVSubtitlesLoader.instances.last)
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertFalse(firstLoader === secondLoader)
        XCTAssertEqual(AVSubtitlesLoader.instances.count, countBefore + 2)

        let firstPlaylist = try await intercept(firstMaster, type: .master, with: firstLoader)
        let secondPlaylist = try await intercept(secondMaster, type: .master, with: secondLoader)
        let firstURL = try await subtitleSegmentURL(for: firstTrack, in: firstPlaylist, with: firstLoader)
        XCTAssertEqual(firstURL, firstTrack.src)
        XCTAssertNil(renditionURI(for: secondTrack, in: firstPlaylist))
        let secondURL = try await subtitleSegmentURL(for: secondTrack, in: secondPlaylist, with: secondLoader)
        XCTAssertEqual(secondURL, secondTrack.src)
        XCTAssertNil(renditionURI(for: firstTrack, in: secondPlaylist))
    }
    #endif
}
