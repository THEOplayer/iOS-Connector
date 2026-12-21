//
//  PlaylistParser.swift
//  THEOplayer_SDK
//
//  Copyright © 2023 THEOplayer. All rights reserved.
//

import Foundation

/// Reads an HLS playlist, makes its URIs absolute and writes it back.
/// A line that needs no change is written back as it was read.
class PlaylistParser {
    /// The URL that the playlist was loaded from. Its URIs are resolved against this URL.
    let manifestURL: URL
    var lines: [HLSLine]
    /// The variables that the playlist defines with `EXT-X-DEFINE`.
    private(set) var variables: [String: String] = [:]

    /// - Parameter imports: The variables of the master playlist, for `EXT-X-DEFINE:IMPORT`.
    /// - Returns: nil if the data is not a playlist.
    init?(data: Data, url: URL, imports: [String: String] = [:]) {
        guard let manifest = String(data: data, encoding: .utf8) else { return nil }
        self.lines = HLSLine.lines(of: manifest)
        guard self.lines[0].text.contains(ManifestTags.ExtM3U.rawValue) else { return nil }
        self.manifestURL = url
        self.defineVariables(imports: imports)
        self.resolveURIs()
    }

    var manifestData: Data {
        Data(self.lines.map { $0.text + $0.ending }.joined().utf8)
    }

    /// A playlist with one segment that lasts the whole duration, for a sideloaded subtitle.
    static func subtitlePlaylist(segmentURI: String, duration: Int) -> Data {
        Data("""
        #EXTM3U
        #EXT-X-VERSION:3
        #EXT-X-MEDIA-SEQUENCE:0
        #EXT-X-PLAYLIST-TYPE:VOD
        #EXT-X-TARGETDURATION:\(duration)
        #EXTINF:\(String(format: "%.3f", Double(duration)))
        \(segmentURI)
        #EXT-X-ENDLIST
        """.utf8)
    }

    /// Inserts lines before the line at an index, or at the end of the playlist.
    func insert(_ texts: [String], before index: Int?) {
        guard !texts.isEmpty else { return }
        let ending = self.lines.first { !$0.ending.isEmpty }?.ending ?? "\n"
        var index = index ?? self.lines.count
        if index == self.lines.count {
            // A playlist that ends with a line ending has an empty last line: the new lines go before it.
            if self.lines[index - 1].text.isEmpty {
                index -= 1
            } else {
                self.lines[index - 1].ending = ending
            }
        }
        self.lines.insert(contentsOf: texts.map { HLSLine(text: $0, ending: ending) }, at: index)
    }

    private func defineVariables(imports: [String: String]) {
        for line in self.lines where line.tag == ManifestTags.ExtXDefine.rawValue {
            if let name = line.attribute(.name) {
                self.variables[name] = line.attribute(.value)
            } else if let name = line.attribute(.import) {
                self.variables[name] = imports[name]
            } else if let name = line.attribute(.queryParam) {
                self.variables[name] = URLHandler.queryValue(name, in: self.manifestURL)
            }
        }
    }

    private func resolveURIs() {
        // we need this to force-use the absoluteURL in any URI parameter in a line
        // the reason for this behaviour is that AVPlayer will use the custom Scheme if relativeURL is provided
        for index in self.lines.indices {
            let line = self.lines[index]
            if line.isURI {
                let uri = line.text.trimmingCharacters(in: .whitespaces)
                if let resolved = self.resolve(uri), resolved != uri {
                    self.lines[index].text = resolved
                }
            } else if let tag = line.tag, tag != ManifestTags.ExtInf.rawValue {
                for name in [HLSKeywords.uri, .serverUri, .assetUri, .assetList] {
                    if let uri = line.attribute(name), let resolved = self.resolve(uri), resolved != uri {
                        self.lines[index].setAttribute(name, to: resolved)
                    }
                }
            }
        }
    }

    /// The absolute form of a URI of this playlist. Nil if it is blank or uses a variable that is not defined.
    private func resolve(_ uri: String) -> String? {
        var expanded = ""
        var rest = Substring(uri)
        while let reference = rest.range(of: "{$") {
            guard let end = rest[reference.upperBound...].firstIndex(of: "}"),
                  let value = self.variables[String(rest[reference.upperBound..<end])] else { return nil }
            expanded += rest[..<reference.lowerBound] + value
            rest = rest[rest.index(after: end)...]
        }
        return URLHandler.resolve(expanded + rest, relativeTo: self.manifestURL)
    }

    enum HLSKeywords: String {
        case uri = "URI"
        case serverUri = "SERVER-URI"
        case assetUri = "X-ASSET-URI"
        case assetList = "X-ASSET-LIST"
        case type = "TYPE"
        case subtitles = "SUBTITLES"
        case groupId = "GROUP-ID"
        case name = "NAME"
        case value = "VALUE"
        case `import` = "IMPORT"
        case queryParam = "QUERYPARAM"
    }
}
