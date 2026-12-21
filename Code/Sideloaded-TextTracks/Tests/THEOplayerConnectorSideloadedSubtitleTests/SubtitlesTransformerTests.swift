import Foundation
import Swifter
import UIKit
import XCTest
@testable import THEOplayerConnectorSideloadedSubtitle
import THEOplayerSDK

@MainActor
final class SubtitlesTransformerTests: XCTestCase {
    func testSRTRouteConvertsCueTimingsAndText() async throws {
        let origin = HttpServer()
        origin["/subtitle.srt"] = { _ in
            .ok(.text("1\r\n00:00:01,234 --> 00:00:03,456\r\nHello from SRT\r\n\r\n"))
        }
        try origin.start(0, forceIPv4: true, priority: .userInitiated)
        defer { origin.stop() }
        let source = "http://127.0.0.1:\(try origin.port())/subtitle.srt"
        let transformer = SubtitlesTransformer()
        let url = try XCTUnwrap(URL(string: transformer.composeTranformationUrl(
            forTrack: 0, contentUrl: try XCTUnwrap(URL(string: source)), format: .SRT, timestamp: nil
        )))

        let (data, response) = try await URLSession.shared.data(from: url)
        let vtt = String(decoding: data, as: UTF8.self)

        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertTrue(vtt.hasPrefix("WEBVTT\n\n"))
        XCTAssertTrue(vtt.contains("\n00:00:01.234 --> 00:00:03.456\nHello from SRT\n"))
    }

    func testRouteKeepsPercentSequencesInCueText() async throws {
        let escapes = "100%25 sure, %20 and %2F stay"
        let lonePercent = "100% sure"
        let origin = HttpServer()
        origin["/escapes.srt"] = { _ in .ok(.text("1\n00:00:01,000 --> 00:00:02,000\n\(escapes)\n")) }
        origin["/escapes.vtt"] = { _ in .ok(.text("WEBVTT\n\n00:00:01.000 --> 00:00:02.000\n\(escapes)\n")) }
        origin["/lone.vtt"] = { _ in .ok(.text("WEBVTT\n\n00:00:01.000 --> 00:00:02.000\n\(lonePercent)\n")) }
        try origin.start(0, forceIPv4: true, priority: .userInitiated)
        defer { origin.stop() }
        let base = "http://127.0.0.1:\(try origin.port())"
        let transformer = SubtitlesTransformer()
        let timestamp = SSTextTrackDescription.WebVttTimestamp(pts: "90000", localTime: "00:00:00.000")
        let subtitles: [(file: String, format: TextTrackFormat, timestamp: SSTextTrackDescription.WebVttTimestamp?, text: String)] = [
            ("escapes.srt", .SRT, nil, escapes),
            ("escapes.vtt", .WebVTT, timestamp, escapes),
            ("lone.vtt", .WebVTT, timestamp, lonePercent),
        ]

        for (id, subtitle) in subtitles.enumerated() {
            let route = transformer.composeTranformationUrl(
                forTrack: id, contentUrl: try XCTUnwrap(URL(string: "\(base)/\(subtitle.file)")), format: subtitle.format, timestamp: subtitle.timestamp
            )
            let (data, _) = try await URLSession.shared.data(from: try XCTUnwrap(URL(string: route)))

            XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("\n\(subtitle.text)\n"), subtitle.file)
        }
    }

    func testRecomposedTransformationURLKeepsTrackIDAndRefreshesCacheBuster() throws {
        let transformer = SubtitlesTransformer()
        let source = try XCTUnwrap(URL(string: "https://example.com/subtitle.srt?token=abc"))
        func queryItems(_ url: String) throws -> [String: String] {
            let items = try XCTUnwrap(URLComponents(string: url)?.queryItems)
            return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        }

        let first = try queryItems(transformer.composeTranformationUrl(forTrack: 7, contentUrl: source, format: .SRT, timestamp: nil))
        let composedAt = Int(Date().timeIntervalSince1970 * 1000)
        while Int(Date().timeIntervalSince1970 * 1000) == composedAt {}
        let second = try queryItems(transformer.composeTranformationUrl(forTrack: 7, contentUrl: source, format: .SRT, timestamp: nil))

        XCTAssertEqual(first["id"], "7")
        XCTAssertEqual(second["id"], "7")
        XCTAssertNotNil(first["t"])
        XCTAssertNotEqual(first["t"], second["t"])
    }

    func testForegroundRestartsStoppedServerOnSamePort() async throws {
        let origin = HttpServer()
        origin["/subtitle.srt"] = { _ in .ok(.text("1\n00:00:00,000 --> 00:00:01,000\nHello\n")) }
        try origin.start(0, forceIPv4: true, priority: .userInitiated)
        defer { origin.stop() }
        let originURL = "http://127.0.0.1:\(try origin.port())/subtitle.srt"

        let transformer = SubtitlesTransformer()
        let url = URL(string: transformer.composeTranformationUrl(forTrack: 0, contentUrl: URL(string: originURL)!, format: .SRT, timestamp: nil))!

        let (data, response) = try await URLSession.shared.data(from: url)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertTrue(String(decoding: data, as: UTF8.self).hasPrefix("WEBVTT"))

        let oldServer = transformer.server
        let oldPort = try oldServer.port()
        transformer.server.stop()

        do {
            _ = try await URLSession.shared.data(from: url)
            XCTFail("Expected the transformation URL to fail while the server is stopped")
        } catch {
        }

        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        let restarted = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in transformer.server !== oldServer }, object: nil)
        await fulfillment(of: [restarted], timeout: 5)

        XCTAssertTrue(transformer.server !== oldServer)
        XCTAssertEqual(try transformer.server.port(), oldPort)

        let (restartedData, restartedResponse) = try await URLSession.shared.data(from: url)
        XCTAssertEqual((restartedResponse as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertTrue(String(decoding: restartedData, as: UTF8.self).hasPrefix("WEBVTT"))
    }

    func testForegroundKeepsReachableServer() async throws {
        let origin = HttpServer()
        origin["/subtitle.srt"] = { _ in .ok(.text("1\n00:00:00,000 --> 00:00:01,000\nHello\n")) }
        try origin.start(0, forceIPv4: true, priority: .userInitiated)
        defer { origin.stop() }
        let originURL = "http://127.0.0.1:\(try origin.port())/subtitle.srt"

        let transformer = SubtitlesTransformer()
        let server = transformer.server
        let url = URL(string: transformer.composeTranformationUrl(forTrack: 0, contentUrl: URL(string: originURL)!, format: .SRT, timestamp: nil))!
        _ = try await URLSession.shared.data(from: url)

        await withCheckedContinuation { continuation in
            transformer.restartServerIfUnreachable { continuation.resume() }
        }

        XCTAssertTrue(transformer.server === server)
        XCTAssertTrue(server.operating)
    }

    func testReleasedTransformerStopsServer() {
        weak var weakTransformer: SubtitlesTransformer?
        let server: HttpServer
        do {
            let transformer = SubtitlesTransformer()
            weakTransformer = transformer
            server = transformer.server
        }

        XCTAssertNil(weakTransformer)
        XCTAssertFalse(server.operating)

        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
    }
}
