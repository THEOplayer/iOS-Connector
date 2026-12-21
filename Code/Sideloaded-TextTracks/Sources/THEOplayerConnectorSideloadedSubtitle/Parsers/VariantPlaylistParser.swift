//
//  VariantPlaylistParser.swift
//  THEOplayer_SDK
//
//  Copyright © 2023 THEOplayer. All rights reserved.
//

import Foundation

class VariantPlaylistParser: PlaylistParser {
    /// The sum of the segment durations. The duration of a segment ends at the first comma; a title can follow it.
    var totalPlayListDuration: Double {
        self.lines
            .filter { $0.tag == ManifestTags.ExtInf.rawValue }
            .compactMap { Double($0.text.drop { $0 != ":" }.dropFirst().prefix { $0 != "," }.trimmingCharacters(in: .whitespaces)) }
            .reduce(0, +)
    }
}
