#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

/// Knows where a moving window will be in the next picture. Otherwise everything that rides on it lags behind.
public struct Foresight: Sendable {
    /// Seconds to look back. Longer is smoother, shorter notices sooner that it turns.
    private static let memory: TimeInterval = 0.045

    /// This many changes of the width in a row, without the mouse, are an animation.
    private static let changes = 3

    /// Windows that are sucked into the Dock or come out of it. Nobody can stand on them until they have been still.
    public private(set) var warped: [Int: TimeInterval] = [:]
    private var sizes: [Int: CGFloat] = [:]
    private var resized: [Int: (times: Int, last: TimeInterval)] = [:]
    private var tracks: [Int: [(time: TimeInterval, frame: CGRect)]] = [:]

    public init() {}

    /// - Parameters:
    ///   - windows: where they are right now.
    ///   - isPulled: somebody may resize them with the mouse.
    ///   - ahead: seconds until the picture can be seen, 0 if nobody looks often enough to know.
    /// - Returns: where they will be, without the warped ones.
    public mutating func look(
        _ windows: [WindowInfo], at time: TimeInterval, isPulled: Bool = false, ahead: TimeInterval
    ) -> [WindowInfo] {
        for window in windows { notice(window, time, isPulled) }
        let ids = Set(windows.map(\.id))
        resized = resized.filter { ids.contains($0.key) && time - $0.value.last < 0.15 }
        warped = warped.filter { ids.contains($0.key) && time - $0.value < 0.15 }
        var known: [Int: [(time: TimeInterval, frame: CGRect)]] = [:]
        let result = windows.filter { warped[$0.id] == nil }.map { window in
            var track = tracks[window.id] ?? []
            // Resizing is not moving.
            if track.last?.frame.size != window.frame.size { track = [] }
            track = track.filter { time - $0.time <= Self.memory } + [(time, window.frame)]
            known[window.id] = track
            guard ahead > 0, let first = track.first, time - first.time > 0.01 else { return window }
            let share = ahead / (time - first.time)
            let way = CGPoint(
                x: (window.frame.minX - first.frame.minX) * share, y: (window.frame.minY - first.frame.minY) * share)
            // Faster is a jump, for example to a half of the screen.
            guard way != .zero, hypot(way.x, way.y) < 120 else { return window }
            return WindowInfo(id: window.id, frame: window.frame.offsetBy(dx: way.x.rounded(), dy: way.y.rounded()))
        }
        tracks = known
        sizes = Dictionary(windows.map { ($0.id, $0.frame.width) }) { first, _ in first }
        return result
    }

    private mutating func notice(_ window: WindowInfo, _ time: TimeInterval, _ isPulled: Bool) {
        guard !isPulled, let width = sizes[window.id], width != window.frame.width else { return }
        let times = (resized[window.id]?.times ?? 0) + 1
        resized[window.id] = (times, time)
        if times >= Self.changes { warped[window.id] = time }
    }
}
