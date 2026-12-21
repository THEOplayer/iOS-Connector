import Foundation
import Swifter
import XCTest
@testable import THEOplayerConnectorSideloadedSubtitle
import THEOplayerSDK

final class PlaylistParserTests: XCTestCase {
    private let manifestURL = URL(string: "https://cdn.example.com/vod/movie/index.m3u8?token=abc")!
    private let manifestURLWithoutQuery = URL(string: "https://cdn.example.com/vod/movie/index.m3u8")!
    private let variantURL = URL(string: "https://cdn.example.com/vod/movie/video.m3u8")!
    private let base = "https://cdn.example.com"

    // MARK: - Relative URIs with a query string (#132)

    func testRelativeURIKeepsQueryString() {
        let url = URLHandler.resolve("video=391132.m3u8?hdntl=st=1~exp=2~acl=/*~hmac=ff", relativeTo: manifestURL)

        XCTAssertEqual(url, "https://cdn.example.com/vod/movie/video=391132.m3u8?hdntl=st=1~exp=2~acl=/*~hmac=ff")
    }

    func testRelativeURIInSubdirectoryKeepsQueryString() {
        let url = URLHandler.resolve("keyframes/video.m3u8?accountId=1", relativeTo: manifestURL)

        XCTAssertEqual(url, "https://cdn.example.com/vod/movie/keyframes/video.m3u8?accountId=1")
    }

    func testRelativeURIInParentDirectoryKeepsQueryString() {
        let url = URLHandler.resolve("../other/video.m3u8?accountId=1", relativeTo: manifestURL)

        XCTAssertEqual(url, "https://cdn.example.com/vod/other/video.m3u8?accountId=1")
    }

    func testRelativeURIWithoutQueryIsResolvedAgainstManifestDirectory() {
        let url = URLHandler.resolve("video.m3u8", relativeTo: manifestURL)

        XCTAssertEqual(url, "https://cdn.example.com/vod/movie/video.m3u8")
    }

    func testAbsoluteURIIsNotChanged() {
        let url = URLHandler.resolve("https://other.example.com/video.m3u8?token=xyz", relativeTo: manifestURL)

        XCTAssertEqual(url, "https://other.example.com/video.m3u8?token=xyz")
    }

    // MARK: - Encoded filenames are not double-encoded (#37: %20 must not become %2520)

    func testRelativeURIWithEncodedSpacesIsNotDoubleEncoded() {
        let url = URLHandler.resolve("MK-CB-S01E05-es-419-227%20Soy%20una%20tazaUHD.m3u8", relativeTo: manifestURLWithoutQuery)

        XCTAssertEqual(url, "https://cdn.example.com/vod/movie/MK-CB-S01E05-es-419-227%20Soy%20una%20tazaUHD.m3u8")
    }

    func testRelativeURIKeepsEncodedLiteralPercent() {
        let url = URLHandler.resolve("100%25.m3u8", relativeTo: manifestURLWithoutQuery)

        XCTAssertEqual(url, "https://cdn.example.com/vod/movie/100%25.m3u8")
    }

    func testRelativeURIKeepsDoubleEncodedSpace() {
        let url = URLHandler.resolve("a%2520b.m3u8", relativeTo: manifestURLWithoutQuery)

        XCTAssertEqual(url, "https://cdn.example.com/vod/movie/a%2520b.m3u8")
    }

    // MARK: - Existing percent-escapes are kept as written (#134)

    func testRelativeURIKeepsEscapedQuestionMarkInFileName() {
        let url = URLHandler.resolve("video%3Falt.m3u8", relativeTo: manifestURLWithoutQuery)

        XCTAssertEqual(url, "https://cdn.example.com/vod/movie/video%3Falt.m3u8")
        XCTAssertNil(url.flatMap(URLComponents.init(string:))?.query)
    }

    func testRelativeURIKeepsEscapedQueryValueBytesAndOrder() {
        let url = URLHandler.resolve("video.m3u8?b=2&token=a%26b%2Bc%3Dd%25e&a=1", relativeTo: manifestURL)

        XCTAssertEqual(url, "https://cdn.example.com/vod/movie/video.m3u8?b=2&token=a%26b%2Bc%3Dd%25e&a=1")
    }

    func testAbsoluteEncodedURIIsNotChanged() {
        let url = URLHandler.resolve("https://other.example.com/path%20x/video%3Falt.m3u8?token=a%26b", relativeTo: manifestURL)

        XCTAssertEqual(url, "https://other.example.com/path%20x/video%3Falt.m3u8?token=a%26b")
    }

    func testRelativeURIKeepsEncodedURLInPathSegment() {
        let url = URLHandler.resolve("proxy/https%3A%2F%2Forigin.com%2Fvideo.m3u8%3Ftoken%3Dabc", relativeTo: manifestURLWithoutQuery)

        XCTAssertEqual(url, "https://cdn.example.com/vod/movie/proxy/https%3A%2F%2Forigin.com%2Fvideo.m3u8%3Ftoken%3Dabc")
    }

    // MARK: - Invalid characters are escaped when the URI can't be parsed (#134: raw spaces before iOS 17)

    func testRelativeURIWithRawSpaceIsEscaped() {
        let url = URLHandler.resolve("seg one.ts", relativeTo: manifestURLWithoutQuery)

        XCTAssertEqual(url, "https://cdn.example.com/vod/movie/seg%20one.ts")
    }

    // MARK: - Relative references resolve to absolute URLs (#12, RFC 3986 §5.2)

    func testRootRelativeURIIsResolvedAgainstManifestHost() {
        let url = URLHandler.resolve("/root/video.m3u8", relativeTo: manifestURL)

        XCTAssertEqual(url, "https://cdn.example.com/root/video.m3u8")
    }

    func testRootRelativeURIKeepsQueryString() {
        let url = URLHandler.resolve("/root/video.m3u8?accountId=1", relativeTo: manifestURL)

        XCTAssertEqual(url, "https://cdn.example.com/root/video.m3u8?accountId=1")
    }

    func testSchemeRelativeURIUsesManifestScheme() {
        let url = URLHandler.resolve("//other.example.com/live/video.m3u8?token=xyz", relativeTo: manifestURL)

        XCTAssertEqual(url, "https://other.example.com/live/video.m3u8?token=xyz")
    }

    func testRelativeURIIsTrimmed() {
        let url = URLHandler.resolve(" \tvideo.m3u8?accountId=1 \r\n", relativeTo: manifestURL)

        XCTAssertEqual(url, "https://cdn.example.com/vod/movie/video.m3u8?accountId=1")
    }

    func testRelativeURIInParentDirectoryDoesNotInheritManifestQuery() {
        let url = URLHandler.resolve("../other/video.m3u8", relativeTo: manifestURL)

        XCTAssertEqual(url, "https://cdn.example.com/vod/other/video.m3u8")
    }

    // MARK: - Blank playlist lines are not rewritten (VariantPlaylistParser passes every non-# line, #37)

    func testEmptyURIReturnsNil() {
        XCTAssertNil(URLHandler.resolve("", relativeTo: manifestURL))
    }

    func testWhitespaceOnlyURIReturnsNil() {
        XCTAssertNil(URLHandler.resolve(" \t\r\n", relativeTo: manifestURL))
    }

    // MARK: - Playlist rewriting

    // #12: variant and media URIs are made absolute
    func testMasterPlaylistRewritesVariantAndMediaURIs() throws {
        let master = """
        #EXTM3U
        #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="English",URI="audio/en%20main.m3u8?token=a1"
        #EXT-X-STREAM-INF:BANDWIDTH=1000,AUDIO="aud"
        video=391132.m3u8?hdntl=st=1~exp=2~acl=/*~hmac=ff
        #EXT-X-STREAM-INF:BANDWIDTH=2000,AUDIO="aud"
        MK-CB-S01E05-es-419-227%20Soy%20una%20tazaUHD.m3u8
        #EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=500,URI="iframes/i.m3u8"

        """
        let parser = try XCTUnwrap(MasterPlaylistParser(data: Data(master.utf8), url: URL(string: "\(base)/vod/master.m3u8?token=parent")!))

        parser.sideLoadSubtitles(subtitles: [])

        let lines = String(decoding: parser.manifestData, as: UTF8.self).components(separatedBy: "\n")
        XCTAssertTrue(lines.contains("\(base)/vod/video=391132.m3u8?hdntl=st=1~exp=2~acl=/*~hmac=ff"), "\(lines)")
        XCTAssertTrue(lines.contains("\(base)/vod/MK-CB-S01E05-es-419-227%20Soy%20una%20tazaUHD.m3u8"), "\(lines)")
        XCTAssertTrue(lines.contains { $0.hasPrefix("#EXT-X-MEDIA:") && $0.contains("URI=\"\(base)/vod/audio/en%20main.m3u8?token=a1\"") }, "\(lines)")
        XCTAssertTrue(lines.contains { $0.hasPrefix("#EXT-X-I-FRAME-STREAM-INF:") && $0.contains("URI=\"\(base)/vod/iframes/i.m3u8\"") }, "\(lines)")
    }

    // #17: the final URL after a redirect is the base
    @MainActor
    func testMasterPlaylistResolvesAgainstRedirectedURL() async throws {
        let master = "#EXTM3U\n#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID=\"aud\",NAME=\"English\",URI=\"audio.m3u8\"\n#EXT-X-STREAM-INF:BANDWIDTH=1000,AUDIO=\"aud\"\nvideo.m3u8?sig=1\n"
        let (server, base) = try startServer(["/final/dir/master.m3u8": master, "/subtitle.vtt": "WEBVTT\n\n"])
        defer { server.stop() }
        server["/start/master.m3u8"] = { _ in .movedTemporarily("/final/dir/master.m3u8") }
        let subtitle = SSTextTrackDescription(src: "\(base)/subtitle.vtt", srclang: "en", kind: .subtitles, label: "English")
        let loader = AVSubtitlesLoader(subtitles: [subtitle], id: #function, player: nil)
        let start = URL(string: "\(base)/start/master.m3u8")!
        let (data, response) = try await URLSession.shared.data(from: start)

        let rewritten = try await loader.didInterceptPlaylistResponse(type: .master, url: start, response: response, data: data)

        XCTAssertEqual(response.url?.absoluteString, "\(base)/final/dir/master.m3u8")
        let lines = String(decoding: rewritten, as: UTF8.self).components(separatedBy: "\n")
        XCTAssertTrue(lines.contains("\(base)/final/dir/video.m3u8?sig=1"), "\(lines)")
        XCTAssertTrue(lines.contains { $0.contains("URI=\"\(base)/final/dir/audio.m3u8\"") }, "\(lines)")
    }

    // #20: EXT-X-KEY/EXT-X-MAP URI attributes; #37: EXT-X-BYTERANGE between EXTINF and the segment
    func testVariantPlaylistRewritesSegmentKeyAndMapURIs() throws {
        let variant = """
        #EXTM3U
        #EXT-X-VERSION:7
        #EXT-X-TARGETDURATION:6
        #EXT-X-MAP:URI="init%20file.mp4?sig=a1"
        #EXT-X-KEY:METHOD=AES-128,URI="keys/key.bin?token=k1&exp=2"
        #EXTINF:6.000,
        #EXT-X-BYTERANGE:1000@0
        seg%20one.ts?hdntl=exp=2~acl=/*~hmac=ff
        #EXTINF:4.500,
        #EXT-X-PROGRAM-DATE-TIME:2024-01-01T00:00:06.000Z
        ../shared/seg2.ts
        #EXT-X-ENDLIST

        """
        let parser = try XCTUnwrap(VariantPlaylistParser(data: Data(variant.utf8), url: URL(string: "\(base)/vod/movie/video.m3u8?token=parent")!))

        XCTAssertEqual(parser.totalPlayListDuration, 10.5, accuracy: 0.0001)
        let lines = String(decoding: parser.manifestData, as: UTF8.self).components(separatedBy: "\n")
        XCTAssertEqual(lines, [
            "#EXTM3U",
            "#EXT-X-VERSION:7",
            "#EXT-X-TARGETDURATION:6",
            "#EXT-X-MAP:URI=\"\(base)/vod/movie/init%20file.mp4?sig=a1\"",
            "#EXT-X-KEY:METHOD=AES-128,URI=\"\(base)/vod/movie/keys/key.bin?token=k1&exp=2\"",
            "#EXTINF:6.000,",
            "#EXT-X-BYTERANGE:1000@0",
            "\(base)/vod/movie/seg%20one.ts?hdntl=exp=2~acl=/*~hmac=ff",
            "#EXTINF:4.500,",
            "#EXT-X-PROGRAM-DATE-TIME:2024-01-01T00:00:06.000Z",
            "\(base)/vod/shared/seg2.ts",
            "#EXT-X-ENDLIST",
            "",
        ])
    }

    // #134
    func testVariantPlaylistKeepsEscapedSignatureBytes() throws {
        let variant = """
        #EXTM3U
        #EXT-X-TARGETDURATION:6
        #EXT-X-KEY:METHOD=AES-128,URI="key.bin?sig=k%2F1%2B%3D"
        #EXTINF:6.000,
        seg1.ts?exp=2&sig=ab%2Fcd%2B%3D%3D
        #EXT-X-ENDLIST

        """
        let parser = try XCTUnwrap(VariantPlaylistParser(data: Data(variant.utf8), url: variantURL))

        let lines = String(decoding: parser.manifestData, as: UTF8.self).components(separatedBy: "\n")
        XCTAssertTrue(lines.contains("\(base)/vod/movie/seg1.ts?exp=2&sig=ab%2Fcd%2B%3D%3D"), "\(lines)")
        let keyLine = try XCTUnwrap(lines.first { $0.hasPrefix("#EXT-X-KEY:") })
        XCTAssertTrue(keyLine.contains("URI=\"\(base)/vod/movie/key.bin?sig=k%2F1%2B%3D\""), keyLine)
    }

    // #134: raw-space segment is kept before iOS 17
    func testVariantPlaylistKeepsSegmentWithRawSpace() throws {
        let variant = """
        #EXTM3U
        #EXT-X-TARGETDURATION:6
        #EXTINF:6.000,
        seg one.ts
        #EXT-X-ENDLIST

        """
        let parser = try XCTUnwrap(VariantPlaylistParser(data: Data(variant.utf8), url: variantURL))

        let lines = String(decoding: parser.manifestData, as: UTF8.self).components(separatedBy: "\n")
        XCTAssertTrue(lines.contains("\(base)/vod/movie/seg%20one.ts"), "\(lines)")
    }

    // MARK: - Lines that need no change are written back byte for byte (OPTI-5220)

    func testPlaylistWithoutRelativeURIsIsWrittenBackByteForByte() throws {
        let variant = [
            "#EXTM3U",
            "#EXT-X-VERSION:7",
            "# a comment with URI=\"comment.ts\"",
            "",
            "#EXT-X-UNKNOWN-TAG:FOO=1,BAR=\"a,b\"",
            "#EXT-X-KEY:METHOD=AES-128,IV=0x1,URI=\"https://keys.example.com/k?redirectURI=abc&sig=123\"",
            "#EXTINF:6.25,Part=2.5",
            "  \(base)/vod/seg%20one.ts?sig=ab%2Fcd  ",
            "#EXTINF:6,Episode 12",
            "skd://key-id",
            "#EXT-X-ENDLIST",
        ]
        let master = [
            "#EXTM3U",
            "#EXT-X-MEDIA:URI=\"\(base)/vod/audio.m3u8\",TYPE=AUDIO,NAME=\"English, stereo\",GROUP-ID=\"aud\"",
            "#EXT-X-STREAM-INF:CODECS=\"avc1.64001f,mp4a.40.2\",AUDIO=\"aud\",BANDWIDTH=1000",
            "\(base)/vod/video.m3u8?sig=ab%2Fcd",
        ]
        for ending in ["\n", "\r\n"] {
            for playlist in [variant.joined(separator: ending), variant.joined(separator: ending) + ending] {
                let parser = try XCTUnwrap(VariantPlaylistParser(data: Data(playlist.utf8), url: variantURL))
                XCTAssertEqual(parser.manifestData, Data(playlist.utf8), playlist.debugDescription)
            }
            for playlist in [master.joined(separator: ending), master.joined(separator: ending) + ending] {
                let parser = try XCTUnwrap(MasterPlaylistParser(data: Data(playlist.utf8), url: URL(string: "\(base)/vod/master.m3u8")!))
                XCTAssertEqual(parser.manifestData, Data(playlist.utf8), playlist.debugDescription)
            }
        }
    }

    func testOnlyTheURIOfALineChanges() throws {
        let variant = "#EXTM3U\r\n#EXT-X-KEY:METHOD=AES-128,X-SIGNED=\"a,URI=b\",URI=\"key.bin?redirectURI=abc&sig=123\",IV=0x1\r\n#EXTINF:6.25,Part=2.5\r\nseg one.ts\r\n\r\n#EXT-X-ENDLIST"
        let parser = try XCTUnwrap(VariantPlaylistParser(data: Data(variant.utf8), url: variantURL))

        XCTAssertEqual(
            String(decoding: parser.manifestData, as: UTF8.self),
            "#EXTM3U\r\n#EXT-X-KEY:METHOD=AES-128,X-SIGNED=\"a,URI=b\",URI=\"\(base)/vod/movie/key.bin?redirectURI=abc&sig=123\",IV=0x1\r\n#EXTINF:6.25,Part=2.5\r\n\(base)/vod/movie/seg%20one.ts\r\n\r\n#EXT-X-ENDLIST"
        )
    }

    func testVariantDurationEndsAtTheSegmentTitle() throws {
        let variant = "#EXTM3U\n#EXTINF:6.25,Part=2.5\na.ts\n#EXTINF:6,Episode 12\nb.ts\n#EXTINF:unknown,\nc.ts\n#EXTINF:1.5\nd.ts\n#EXT-X-ENDLIST\n"
        let parser = try XCTUnwrap(VariantPlaylistParser(data: Data(variant.utf8), url: variantURL))

        XCTAssertEqual(parser.totalPlayListDuration, 13.75, accuracy: 0.0001)
        XCTAssertEqual(String(decoding: parser.manifestData, as: UTF8.self).components(separatedBy: "\n"), [
            "#EXTM3U",
            "#EXTINF:6.25,Part=2.5",
            "\(base)/vod/movie/a.ts",
            "#EXTINF:6,Episode 12",
            "\(base)/vod/movie/b.ts",
            "#EXTINF:unknown,",
            "\(base)/vod/movie/c.ts",
            "#EXTINF:1.5",
            "\(base)/vod/movie/d.ts",
            "#EXT-X-ENDLIST",
            "",
        ])
    }

    func testSideloadedRenditionsUseTheLineEndingOfThePlaylist() throws {
        let english = TextTrackDescription(src: "https://subs.example.com/en.vtt", srclang: "en", isDefault: false, kind: .subtitles, label: "English")
        let rendition = "#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID=\"THEOsubs\",NAME=\"English\",DEFAULT=NO,URI=\"\(URLHandler.subtitlePlaylistURI(forTrack: 4))\",LANGUAGE=\"en\""
        let playlists = [
            (
                "#EXTM3U\r\n#EXT-X-STREAM-INF:BANDWIDTH=1,CODECS=\"a,b\"\r\n\(base)/v.m3u8",
                "#EXTM3U\r\n#EXT-X-STREAM-INF:BANDWIDTH=1,CODECS=\"a,b\",SUBTITLES=\"THEOsubs\"\r\n\(base)/v.m3u8\r\n\(rendition)\r\n"
            ),
            (
                "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\n\(base)/v.m3u8\n",
                "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1,SUBTITLES=\"THEOsubs\"\n\(base)/v.m3u8\n\(rendition)\n"
            ),
        ]
        for (master, expected) in playlists {
            let parser = try XCTUnwrap(MasterPlaylistParser(data: Data(master.utf8), url: URL(string: "\(base)/vod/master.m3u8")!))

            parser.sideLoadSubtitles(subtitles: [(id: 4, track: english)])

            XCTAssertEqual(String(decoding: parser.manifestData, as: UTF8.self), expected)
        }
    }

    func testDataThatIsNotAPlaylistIsRejected() {
        XCTAssertNil(PlaylistParser(data: Data("#E".utf8), url: variantURL))
        XCTAssertNil(PlaylistParser(data: Data([0xFF, 0xFE]), url: variantURL))
    }

    // MARK: - Every attribute that holds a URI is made absolute (OPTI-5220)

    func testServerURIAndAssetURIsAreMadeAbsolute() throws {
        let master = "#EXTM3U\n#EXT-X-CONTENT-STEERING:SERVER-URI=\"steering.json?a=1\",PATHWAY-ID=\"CDN-A\"\n#EXT-X-STREAM-INF:BANDWIDTH=1\nvideo.m3u8\n"
        let masterParser = try XCTUnwrap(MasterPlaylistParser(data: Data(master.utf8), url: URL(string: "\(base)/vod/master.m3u8")!))
        XCTAssertEqual(
            String(decoding: masterParser.manifestData, as: UTF8.self),
            "#EXTM3U\n#EXT-X-CONTENT-STEERING:SERVER-URI=\"\(base)/vod/steering.json?a=1\",PATHWAY-ID=\"CDN-A\"\n#EXT-X-STREAM-INF:BANDWIDTH=1\n\(base)/vod/video.m3u8\n"
        )

        let variant = "#EXTM3U\n#EXT-X-DATERANGE:ID=\"ad1\",CLASS=\"com.apple.hls.interstitial\",X-ASSET-URI=\"ads/ad 1.m3u8\"\n#EXT-X-DATERANGE:ID=\"ad2\",X-ASSET-LIST=\"/ads/list.json\",CLASS=\"com.apple.hls.interstitial\"\n#EXTINF:6,\nseg.ts\n"
        let variantParser = try XCTUnwrap(VariantPlaylistParser(data: Data(variant.utf8), url: variantURL))
        XCTAssertEqual(
            String(decoding: variantParser.manifestData, as: UTF8.self),
            "#EXTM3U\n#EXT-X-DATERANGE:ID=\"ad1\",CLASS=\"com.apple.hls.interstitial\",X-ASSET-URI=\"\(base)/vod/movie/ads/ad%201.m3u8\"\n#EXT-X-DATERANGE:ID=\"ad2\",X-ASSET-LIST=\"\(base)/ads/list.json\",CLASS=\"com.apple.hls.interstitial\"\n#EXTINF:6,\n\(base)/vod/movie/seg.ts\n"
        )
    }

    // MARK: - HLS variables (OPTI-5220)

    func testVariablesAreExpandedBeforeTheURIIsResolved() throws {
        let master = "#EXTM3U\n#EXT-X-DEFINE:NAME=\"cdn\",VALUE=\"https://media.example.com/a b\"\n#EXT-X-DEFINE:QUERYPARAM=\"token\"\n#EXT-X-CONTENT-STEERING:SERVER-URI=\"{$cdn}/steering.json\"\n#EXT-X-STREAM-INF:BANDWIDTH=1\n{$cdn}/video.m3u8?t={$token}\n"
        let masterParser = try XCTUnwrap(MasterPlaylistParser(data: Data(master.utf8), url: URL(string: "\(base)/vod/master.m3u8?token=x%252By")!))

        // The value of a query parameter is decoded once: %252B becomes %2B, not "+".
        XCTAssertEqual(masterParser.variables, ["cdn": "https://media.example.com/a b", "token": "x%2By"])
        XCTAssertEqual(
            String(decoding: masterParser.manifestData, as: UTF8.self),
            "#EXTM3U\n#EXT-X-DEFINE:NAME=\"cdn\",VALUE=\"https://media.example.com/a b\"\n#EXT-X-DEFINE:QUERYPARAM=\"token\"\n#EXT-X-CONTENT-STEERING:SERVER-URI=\"https://media.example.com/a%20b/steering.json\"\n#EXT-X-STREAM-INF:BANDWIDTH=1\nhttps://media.example.com/a%20b/video.m3u8?t=x%2By\n"
        )

        let variant = "#EXTM3U\n#EXT-X-DEFINE:IMPORT=\"cdn\"\n#EXT-X-MAP:URI=\"{$cdn}/init.mp4\"\n#EXTINF:6,\n{$cdn}/seg1.ts\n"
        let variantParser = try XCTUnwrap(VariantPlaylistParser(data: Data(variant.utf8), url: variantURL, imports: masterParser.variables))
        XCTAssertEqual(
            String(decoding: variantParser.manifestData, as: UTF8.self),
            "#EXTM3U\n#EXT-X-DEFINE:IMPORT=\"cdn\"\n#EXT-X-MAP:URI=\"https://media.example.com/a%20b/init.mp4\"\n#EXTINF:6,\nhttps://media.example.com/a%20b/seg1.ts\n"
        )
    }

    func testURIWithAnUndefinedVariableIsLeftAsWritten() throws {
        let master = "#EXTM3U\n#EXT-X-DEFINE:QUERYPARAM=\"token\"\n#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID=\"aud\",NAME=\"English\",URI=\"{$missing}/audio.m3u8\"\n#EXT-X-STREAM-INF:BANDWIDTH=1,AUDIO=\"aud\"\n{$token}/video.m3u8\n#EXT-X-STREAM-INF:BANDWIDTH=2,AUDIO=\"aud\"\nvideo2.m3u8\n"
        let masterParser = try XCTUnwrap(MasterPlaylistParser(data: Data(master.utf8), url: URL(string: "\(base)/vod/master.m3u8")!))
        XCTAssertEqual(
            String(decoding: masterParser.manifestData, as: UTF8.self),
            master.replacingOccurrences(of: "\nvideo2.m3u8\n", with: "\n\(base)/vod/video2.m3u8\n")
        )

        let variant = "#EXTM3U\n#EXT-X-DEFINE:IMPORT=\"cdn\"\n#EXT-X-KEY:METHOD=AES-128,URI=\"{$cdn}/key.bin\"\n#EXTINF:6,\n{$cdn}/seg1.ts\n#EXTINF:6,\nseg2.ts\n"
        let variantParser = try XCTUnwrap(VariantPlaylistParser(data: Data(variant.utf8), url: variantURL))
        XCTAssertEqual(
            String(decoding: variantParser.manifestData, as: UTF8.self),
            variant.replacingOccurrences(of: "\nseg2.ts\n", with: "\n\(base)/vod/movie/seg2.ts\n")
        )
    }

    // MARK: - Master and variant playlists handle a link the same way (OPTI-5220)

    func testMasterAndVariantRepairTheSameLinkTheSameWay() throws {
        let links = [
            ("a%20b c.ts", "\(base)/vod/a%20b%20c.ts"),
            ("seg%zz.ts", "\(base)/vod/seg%25zz.ts"),
            ("seg.ts?sig=ab%2fcd%2B%3D%3D&x=a b", "\(base)/vod/seg.ts?sig=ab%2fcd%2B%3D%3D&x=a%20b"),
            ("a%2520b.ts", "\(base)/vod/a%2520b.ts"),
            ("{$missing}/seg.ts", "{$missing}/seg.ts"),
        ]
        for (link, expected) in links {
            let master = try XCTUnwrap(MasterPlaylistParser(data: Data("#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\n\(link)\n".utf8), url: URL(string: "\(base)/vod/master.m3u8")!))
            let variant = try XCTUnwrap(VariantPlaylistParser(data: Data("#EXTM3U\n#EXTINF:6,\n\(link)\n".utf8), url: URL(string: "\(base)/vod/video.m3u8")!))

            XCTAssertEqual(master.lines.map(\.text), ["#EXTM3U", "#EXT-X-STREAM-INF:BANDWIDTH=1", expected, ""], link)
            XCTAssertEqual(variant.lines.map(\.text), ["#EXTM3U", "#EXTINF:6,", expected, ""], link)
        }
    }

    private func startServer(_ files: [String: String]) throws -> (HttpServer, String) {
        let server = HttpServer()
        for (path, file) in files {
            server[path] = { _ in .ok(.data(Data(file.utf8), contentType: "application/vnd.apple.mpegurl")) }
        }
        try server.start(0, forceIPv4: true, priority: .userInitiated)
        return (server, "http://127.0.0.1:\(try server.port())")
    }
}
