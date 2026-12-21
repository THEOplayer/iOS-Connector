//
//  HLSLine.swift
//  THEOplayer_SDK
//
//  Copyright © 2023 THEOplayer. All rights reserved.
//

import Foundation

enum ManifestTags: String, CaseIterable {
    case ExtM3U = "#EXTM3U"
    case ExtXStreamInf = "#EXT-X-STREAM-INF"
    case ExtInf = "#EXTINF"
    case ExtXMedia = "#EXT-X-MEDIA"
    case ExtXDefine = "#EXT-X-DEFINE"
}

/// One line of a playlist. It keeps its text and its line ending as they were read,
/// so a line that is not changed is written back byte for byte.
struct HLSLine {
    var text: String
    var ending: String

    /// Splits a playlist into lines. Joining the text and the ending of every line gives the playlist back.
    static func lines(of playlist: String) -> [HLSLine] {
        var lines: [HLSLine] = []
        var start = playlist.startIndex
        for index in playlist.indices where playlist[index] == "\n" || playlist[index] == "\r\n" {
            lines.append(HLSLine(text: String(playlist[start..<index]), ending: String(playlist[index])))
            start = playlist.index(after: index)
        }
        lines.append(HLSLine(text: String(playlist[start...]), ending: ""))
        return lines
    }

    /// The tag of the line, for example `#EXT-X-MEDIA`. Nil for a URI, a comment or a blank line.
    var tag: String? {
        let line = text.trimmingCharacters(in: .whitespaces)
        return line.hasPrefix("#EXT") ? String(line.prefix { $0 != ":" }) : nil
    }

    /// Whether the line is a URI: it is not blank, and not a tag or a comment.
    var isURI: Bool {
        let line = text.trimmingCharacters(in: .whitespaces)
        return !line.isEmpty && !line.hasPrefix("#")
    }

    /// The value of an attribute of the tag, without its quotes.
    func attribute(_ name: PlaylistParser.HLSKeywords) -> String? {
        rangeOfAttribute(name).map { String(text[$0]) }
    }

    /// Sets the value of an attribute. Only that value changes; an attribute that the tag does not have is added at the end.
    mutating func setAttribute(_ name: PlaylistParser.HLSKeywords, to value: String) {
        if let range = rangeOfAttribute(name) {
            text.replaceSubrange(range, with: value)
        } else {
            text = text.trimmingCharacters(in: .whitespaces) + ",\(name.rawValue)=\"\(value)\""
        }
    }

    /// The range of the value of an attribute, inside its quotes.
    /// A quoted value is skipped as a whole, so a "," or "NAME=" inside it is not read as another attribute.
    private func rangeOfAttribute(_ name: PlaylistParser.HLSKeywords) -> Range<String.Index>? {
        guard let colon = text.firstIndex(of: ":") else { return nil }
        var index = text.index(after: colon)
        while index < text.endIndex {
            guard let separator = text[index...].firstIndex(where: { $0 == "=" || $0 == "," }) else { return nil }
            let key = text[index..<separator].trimmingCharacters(in: .whitespaces)
            index = text.index(after: separator)
            guard text[separator] == "=" else { continue }

            let value: Range<String.Index>
            if index < text.endIndex, text[index] == "\"" {
                let start = text.index(after: index)
                value = start..<(text[start...].firstIndex(of: "\"") ?? text.endIndex)
            } else {
                value = index..<(text[index...].firstIndex(of: ",") ?? text.endIndex)
            }
            if key == name.rawValue { return value }
            index = text[value.upperBound...].firstIndex(of: ",").map { text.index(after: $0) } ?? text.endIndex
        }
        return nil
    }
}
