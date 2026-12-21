//
//  MasterPlaylistParser.swift
//  THEOplayer_SDK
//
//  Copyright © 2023 THEOplayer. All rights reserved.
//

import Foundation
import THEOplayerSDK

class MasterPlaylistParser: PlaylistParser {
    fileprivate let subtitlesGroupId = "THEOsubs"

    /// Puts every subtitle rendition in one group, adds the sideloaded tracks to it and makes every variant use it.
    /// - Parameter subtitles: The sideloaded tracks, each with the ID that addresses its subtitle playlist.
    func sideLoadSubtitles(subtitles: [(id: Int, track: TextTrackDescription)]) {
        var lastMediaLine: Int?
        for index in self.lines.indices {
            switch self.lines[index].tag {
            case ManifestTags.ExtXMedia.rawValue where self.lines[index].attribute(.type) == HLSKeywords.subtitles.rawValue:
                self.lines[index].setAttribute(.groupId, to: self.subtitlesGroupId)
                lastMediaLine = index

            case ManifestTags.ExtXStreamInf.rawValue:
                self.lines[index].setAttribute(.subtitles, to: self.subtitlesGroupId)

            default:
                break
            }
        }

        let subtitleLines: [String] = subtitles.compactMap { id, subtitle in
            guard let label = subtitle.label else { return nil }
            let defaultValue = subtitle.isDefault == true ? "YES" : "NO"
            return "#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID=\"\(self.subtitlesGroupId)\",NAME=\"\(label)\",DEFAULT=\(defaultValue),URI=\"\(URLHandler.subtitlePlaylistURI(forTrack: id))\",LANGUAGE=\"\(subtitle.srclang)\""
        }
        self.insert(subtitleLines, before: lastMediaLine)
    }
}
