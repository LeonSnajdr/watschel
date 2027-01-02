#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

/// Knows where a moving window will be in the next picture. Otherwise everything that rides on it lags behind.
public struct Foresight: Sendable {
    /// Seconds to look back. Longer is smoother, shorter notices sooner that it turns.
    private static let memory: TimeInterval = 0.035

    /// A window that appeared that recently and still grows comes out of the Dock.
    private static let arrival: TimeInterval = 0.5
    /// This many changes of the width in a row, without the mouse, are an animation.
    private static let changes = 3

    /// Windows that are sucked into the Dock or come out of it. Nobody can stand on them until they have been still.
    public private(set) var warped: [Int: TimeInterval] = [:]
    /// How far beside a moving window everything may be, in points. A quick mouse turns too often to be foreseen.
    public private(set) var slack: [Int: CGSize] = [:]
    private var expected: [Int: CGPoint] = [:]
    private var lastLook: TimeInterval = 0
    private var hasLooked = false
    private var sizes: [Int: CGFloat] = [:]
    private var arrivals: [Int: TimeInterval] = [:]
    private var resized: [Int: (times: Int, last: TimeInterval, top: CGFloat)] = [:]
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
        let ids = Set(windows.map(\.id))
        resized = isPulled ? [:] : resized.filter { ids.contains($0.key) && time - $0.value.last < 0.15 }
        arrivals = arrivals.filter { ids.contains($0.key) && time - $0.value < Self.arrival }
        for window in windows { notice(window, time, isPulled) }
        warped = warped.filter { ids.contains($0.key) && time - $0.value < 0.15 }
        doubt(windows, time)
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
        expected = Dictionary(result.map { ($0.id, $0.frame.origin) }) { first, _ in first }
        lastLook = time
        hasLooked = true
        tracks = known
        sizes = Dictionary(windows.map { ($0.id, $0.frame.width) }) { first, _ in first }
        return result
    }

    /// Grows at once and shrinks slowly.
    private mutating func doubt(_ windows: [WindowInfo], _ time: TimeInterval) {
        let rest = CGFloat(exp(-(time - lastLook) / 0.12))
        var now: [Int: CGSize] = [:]
        for window in windows {
            let origin = window.frame.origin
            let last = slack[window.id] ?? .zero
            var miss = CGSize.zero
            if let place = expected[window.id], let track = tracks[window.id]?.last?.frame, track.size == window.frame.size,
                // Everything else is a jump.
                hypot(origin.x - track.minX, origin.y - track.minY) < 120
            {
                miss.width = abs(origin.x - place.x) + abs(origin.x - track.minX) / 2
                miss.height = abs(origin.y - place.y) + abs(origin.y - track.minY) / 2
            }
            let slack = CGSize(
                width: min(max(miss.width, last.width * rest), 60), height: min(max(miss.height, last.height * rest), 60))
            if max(slack.width, slack.height) > 2 { now[window.id] = slack }
        }
        slack = now
    }

    private mutating func notice(_ window: WindowInfo, _ time: TimeInterval, _ isPulled: Bool) {
        guard let width = sizes[window.id] else {
            if hasLooked { arrivals[window.id] = time }
            return
        }
        guard !isPulled, width != window.frame.width else { return }
        let last = resized[window.id] ?? (0, time, window.frame.maxY)
        resized[window.id] = (last.times + 1, time, last.top)
        // One that only gets another width, like with a side bar, stays where it is.
        let sinks = last.times + 1 >= Self.changes && window.frame.maxY < last.top - 2
        if sinks || arrivals[window.id] != nil || warped[window.id] != nil { warped[window.id] = time }
    }
}
