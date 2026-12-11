//
//  LiveMetrics.swift
//

import Foundation
import THEOplayerSDK

enum LiveMetrics {
    static let liveEdgeThreshold: Double = 10

    static func liveLatency(duration: Double?, programDateTime: Date?, currentLatency: TimeInterval?, now: Date = Date()) -> NSNumber? {
        guard duration == .infinity, let programDateTime else { return nil }
        let latency = (currentLatency ?? now.timeIntervalSince(programDateTime)) * 1000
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
