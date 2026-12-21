//
//  URLHandler.swift
//
//
//  Copyright © 2026 THEOplayer. All rights reserved.
//

import Foundation

/// The one place where this module validates, repairs and resolves URLs.
enum URLHandler {
    private static let pathAllowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~!$&'()*+,;=:@/%")
    private static let queryAllowed = pathAllowed.union(CharacterSet(charactersIn: "?"))
    private static let subtitlePlaylistHost = "sideloaded-subtitle.theoplayer.invalid"
    private static let trackFragment = "sideloaded-subtitle-"

    // MARK: - Sideloaded subtitle sources

    /// Whether a sideloaded subtitle can be requested from this URL.
    static func isValidSubtitleSource(_ url: URL) -> Bool {
        guard url.scheme != nil else {
            print("[AVSubtitlesLoader] URL scheme is invalid or missing.")
            return false
        }

        guard let host = url.host,
              !host.isEmpty else {
            print("[AVSubtitlesLoader] URL host is invalid or missing.")
            return false
        }

        return true
    }

    /// The address of the subtitle playlist of a sideloaded track, as written into the master playlist.
    /// Nothing is hosted there: the request for it is sent to `subtitleRequestURL(for:trackID:)` instead.
    static func subtitlePlaylistURI(forTrack id: Int) -> String {
        "https://\(subtitlePlaylistHost)/\(id).m3u8"
    }

    /// The ID of the sideloaded track whose subtitle playlist this URL addresses.
    static func trackID(fromSubtitlePlaylist url: URL) -> Int? {
        guard url.host == subtitlePlaylistHost else { return nil }
        return Int(url.deletingPathExtension().lastPathComponent)
    }

    /// The URL to request for a sideloaded track: its source, with the track ID as fragment.
    /// A fragment is not sent to the origin.
    static func subtitleRequestURL(for source: URL, trackID: Int) -> URL {
        var components = URLComponents(url: source, resolvingAgainstBaseURL: true)
        components?.fragment = trackFragment + String(trackID)
        return components?.url ?? source
    }

    /// The ID of the sideloaded track that a URL from `subtitleRequestURL(for:trackID:)` was made for.
    static func trackID(fromSubtitleRequest url: URL) -> Int? {
        guard let fragment = url.fragment, fragment.hasPrefix(trackFragment) else { return nil }
        return Int(fragment.dropFirst(trackFragment.count))
    }

    // MARK: - Playlist URIs

    /// Repairs a URI from a playlist and makes it absolute against the URL of that playlist (RFC 3986 section 5.2).
    /// Valid `%XX` escapes are kept as written and characters that a URI can't contain are escaped.
    /// The URI is handled as a string, because the URL parser of the OS changed in iOS 17.
    /// - Returns: nil for a blank URI.
    static func resolve(_ uri: String, relativeTo base: URL) -> String? {
        let uri = uri.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !uri.isEmpty else { return nil }

        var reference = Components(uri)
        reference.path = escape(reference.path, allowed: pathAllowed)
        reference.query = reference.query.map { escape($0, allowed: queryAllowed) }
        reference.fragment = reference.fragment.map { escape($0, allowed: queryAllowed) }
        guard reference.scheme == nil else { return reference.string }

        let base = Components(base.absoluteString)
        reference.scheme = base.scheme
        guard reference.authority == nil else {
            reference.path = removeDotSegments(reference.path)
            return reference.string
        }

        reference.authority = base.authority
        if reference.path.isEmpty {
            reference.path = base.path
            reference.query = reference.query ?? base.query
        } else if reference.path.hasPrefix("/") {
            reference.path = removeDotSegments(reference.path)
        } else {
            let directory = base.path.lastIndex(of: "/").map { base.path[...$0] } ?? "/"
            reference.path = removeDotSegments(directory + reference.path)
        }
        return reference.string
    }

    /// The percent-decoded value of a query parameter of a URL.
    static func queryValue(_ name: String, in url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: true)?.queryItems?.first { $0.name == name }?.value
    }

    /// A URI split into its components (RFC 3986 appendix B).
    private struct Components {
        var scheme: String?
        var authority: String?
        var path: String
        var query: String?
        var fragment: String?

        init(_ uri: String) {
            var rest = Substring(uri)
            if let hash = rest.firstIndex(of: "#") {
                fragment = String(rest[rest.index(after: hash)...])
                rest = rest[..<hash]
            }
            if let questionMark = rest.firstIndex(of: "?") {
                query = String(rest[rest.index(after: questionMark)...])
                rest = rest[..<questionMark]
            }
            if let colon = rest.firstIndex(of: ":"),
               rest[..<colon].range(of: "^[A-Za-z][A-Za-z0-9+.-]*$", options: .regularExpression) != nil {
                scheme = String(rest[..<colon])
                rest = rest[rest.index(after: colon)...]
            }
            if rest.hasPrefix("//") {
                let start = rest.index(rest.startIndex, offsetBy: 2)
                let end = rest[start...].firstIndex(of: "/") ?? rest.endIndex
                authority = String(rest[start..<end])
                rest = rest[end...]
            }
            path = String(rest)
        }

        var string: String {
            (scheme.map { $0 + ":" } ?? "") + (authority.map { "//" + $0 } ?? "") + path
                + (query.map { "?" + $0 } ?? "") + (fragment.map { "#" + $0 } ?? "")
        }
    }

    /// Escapes the characters that a URI component can't contain. A "%" that does not start an escape becomes "%25".
    private static func escape(_ component: String, allowed: CharacterSet) -> String {
        let escaped = component.addingPercentEncoding(withAllowedCharacters: allowed) ?? component
        return escaped.replacingOccurrences(of: "%(?![0-9A-Fa-f]{2})", with: "%25", options: .regularExpression)
    }

    /// RFC 3986 section 5.2.4.
    private static func removeDotSegments(_ path: String) -> String {
        let segments = path.split(separator: "/", omittingEmptySubsequences: false)
        var output: [Substring] = []
        for (index, segment) in segments.enumerated() {
            let isLast = index == segments.count - 1
            switch segment {
            case ".":
                if isLast { output.append("") }
            case "..":
                if output.count > 1 || output.first?.isEmpty == false { output.removeLast() }
                if isLast { output.append("") }
            default:
                output.append(segment)
            }
        }
        return output.joined(separator: "/")
    }
}
