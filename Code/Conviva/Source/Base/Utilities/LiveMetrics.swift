//
//  LiveMetrics.swift
//

import Foundation
import THEOplayerSDK

enum LiveMetrics {
    static let liveEdgeThreshold: Double = 10

    // Conviva defines the latency as wall clock minus the program date time of the frame on screen. The player's
    // currentLatency is not used: it is not always available (for example while paused), which would switch methods and make the value jump.
    static func liveLatency(duration: Double?, programDateTime: Date?, now: Date = Date()) -> NSNumber? {
        guard duration == .infinity, let programDateTime else { return nil }
        let latency = now.timeIntervalSince(programDateTime) * 1000
        guard let milliseconds = Int64(exactly: latency.rounded()) else { return nil }
        return NSNumber(value: milliseconds)
    }

    static func isAtLiveEdge(duration: Double?, seekable: [TimeRange], currentTime: Double, paused: Bool) -> Bool? {
        guard duration == .infinity, let livePoint = seekable.last?.end else { return nil }
        let distanceFromLiveEdge = livePoint - currentTime
        guard distanceFromLiveEdge.isFinite else { return nil }
        return !paused && distanceFromLiveEdge <= liveEdgeThreshold
    }
}
