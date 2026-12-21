import Foundation
import XCTest
@testable import THEOplayerConnectorSideloadedSubtitle

final class URLHandlerTests: XCTestCase {
    private let manifestURL = URL(string: "https://cdn.example.com/vod/index.m3u8?token=abc")!

    // MARK: - Resolving

    // The reference resolution examples of RFC 3986 section 5.4, without the empty reference.
    func testResolvesTheExamplesOfRFC3986() {
        let base = URL(string: "http://a/b/c/d;p?q")!
        let examples = [
            ("g:h", "g:h"), ("g", "http://a/b/c/g"), ("./g", "http://a/b/c/g"), ("g/", "http://a/b/c/g/"),
            ("/g", "http://a/g"), ("//g", "http://g"), ("?y", "http://a/b/c/d;p?y"), ("g?y", "http://a/b/c/g?y"),
            ("#s", "http://a/b/c/d;p?q#s"), ("g#s", "http://a/b/c/g#s"), ("g?y#s", "http://a/b/c/g?y#s"),
            (";x", "http://a/b/c/;x"), ("g;x", "http://a/b/c/g;x"), ("g;x?y#s", "http://a/b/c/g;x?y#s"),
            (".", "http://a/b/c/"), ("./", "http://a/b/c/"), ("..", "http://a/b/"), ("../", "http://a/b/"),
            ("../g", "http://a/b/g"), ("../..", "http://a/"), ("../../", "http://a/"), ("../../g", "http://a/g"),
            ("../../../g", "http://a/g"), ("../../../../g", "http://a/g"), ("/./g", "http://a/g"), ("/../g", "http://a/g"),
            ("g.", "http://a/b/c/g."), (".g", "http://a/b/c/.g"), ("g..", "http://a/b/c/g.."), ("..g", "http://a/b/c/..g"),
            ("./../g", "http://a/b/g"), ("./g/.", "http://a/b/c/g/"), ("g/./h", "http://a/b/c/g/h"), ("g/../h", "http://a/b/c/h"),
            ("g;x=1/./y", "http://a/b/c/g;x=1/y"), ("g;x=1/../y", "http://a/b/c/y"),
            ("g?y/./x", "http://a/b/c/g?y/./x"), ("g?y/../x", "http://a/b/c/g?y/../x"),
            ("g#s/./x", "http://a/b/c/g#s/./x"), ("g#s/../x", "http://a/b/c/g#s/../x"), ("http:g", "http:g"),
        ]

        for (reference, expected) in examples {
            XCTAssertEqual(URLHandler.resolve(reference, relativeTo: base), expected, reference)
        }
    }

    func testResolvesAgainstABaseWithoutPath() {
        let base = URL(string: "https://cdn.example.com")!

        XCTAssertEqual(URLHandler.resolve("video.m3u8", relativeTo: base), "https://cdn.example.com/video.m3u8")
    }

    // MARK: - Repairing

    func testKeepsValidEscapesAndEscapesWhatAURICanNotContain() {
        let directory = "https://cdn.example.com/vod"
        let links = [
            ("a%20b c.ts", "\(directory)/a%20b%20c.ts"),
            ("seg%zz.ts", "\(directory)/seg%25zz.ts"),
            ("100%.ts", "\(directory)/100%25.ts"),
            ("seg%2", "\(directory)/seg%252"),
            ("a%2fb%2Fc.ts", "\(directory)/a%2fb%2Fc.ts"),
            ("a%2520b.ts", "\(directory)/a%2520b.ts"),
            ("caf\u{E9}.ts", "\(directory)/caf%C3%A9.ts"),
            ("q.ts?x=[1]&y={2}|3", "\(directory)/q.ts?x=%5B1%5D&y=%7B2%7D%7C3"),
            ("seg.ts?a=1#t=1#2", "\(directory)/seg.ts?a=1#t=1%232"),
            ("seg 1:2.ts", "\(directory)/seg%201:2.ts"),
            ("seg.ts?hdntl=exp=2~acl=/*~hmac=ff&x=a b", "\(directory)/seg.ts?hdntl=exp=2~acl=/*~hmac=ff&x=a%20b"),
            ("https://other.example.com/a b.ts?x=a b", "https://other.example.com/a%20b.ts?x=a%20b"),
            ("http://[::1]:8080/a b.ts", "http://[::1]:8080/a%20b.ts"),
        ]

        for (link, expected) in links {
            XCTAssertEqual(URLHandler.resolve(link, relativeTo: manifestURL), expected, link)
            // A repaired URI is valid, so that parsing it again does not escape it a second time.
            XCTAssertEqual(URLComponents(string: expected)?.string, expected, link)
        }
    }

    func testAbsoluteURIThatNeedsNoRepairIsNotChanged() {
        let links = [
            "https://other.example.com/a/../b/./video%3Falt.m3u8?token=a%26b#t=1",
            "skd://key-id?a=1",
            "data:text/plain;base64,AAAA+/8=",
            URLHandler.subtitlePlaylistURI(forTrack: 3),
        ]

        for link in links {
            XCTAssertEqual(URLHandler.resolve(link, relativeTo: manifestURL), link)
        }
    }

    // MARK: - Sideloaded subtitles

    func testSubtitleSourceNeedsASchemeAndAHost() throws {
        let valid = [
            "https://example.com/subs/en.vtt",
            "https://example.com/subs/a%20b.vtt?sig=a%2Bb%2Fc%3D",
            "https://example.com/subs/en.vtt#t=10",
            "http://[2001:db8::1]/subs/en.vtt",
        ]
        for source in valid {
            XCTAssertTrue(URLHandler.isValidSubtitleSource(try XCTUnwrap(URL(string: source))), source)
        }
        for source in ["relative.vtt", "file:///subtitle.vtt"] {
            XCTAssertFalse(URLHandler.isValidSubtitleSource(try XCTUnwrap(URL(string: source))), source)
        }
    }

    func testTrackIDTravelsInThePlaylistAddressAndInTheFragmentOfTheRequest() throws {
        let playlist = try XCTUnwrap(URL(string: URLHandler.subtitlePlaylistURI(forTrack: 12)))
        XCTAssertEqual(URLHandler.trackID(fromSubtitlePlaylist: playlist), 12)
        XCTAssertNil(URLHandler.trackID(fromSubtitlePlaylist: try XCTUnwrap(URL(string: "https://cdn.example.com/subs/12.m3u8"))))

        let source = try XCTUnwrap(URL(string: "https://example.com/subs/a%20b.vtt?sig=a%2Bb%2Fc%3D#t=10"))
        let request = URLHandler.subtitleRequestURL(for: source, trackID: 12)
        XCTAssertEqual(request.absoluteString, "https://example.com/subs/a%20b.vtt?sig=a%2Bb%2Fc%3D#sideloaded-subtitle-12")
        XCTAssertEqual(URLHandler.trackID(fromSubtitleRequest: request), 12)
        XCTAssertNil(URLHandler.trackID(fromSubtitleRequest: source))
    }

    func testQueryValueIsDecodedOnce() throws {
        let url = try XCTUnwrap(URL(string: "https://cdn.example.com/vod/index.m3u8?a=1&token=x%252By%20z"))

        XCTAssertEqual(URLHandler.queryValue("token", in: url), "x%2By z")
        XCTAssertNil(URLHandler.queryValue("missing", in: url))
    }
}
