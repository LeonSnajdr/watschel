#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

/// Snow that stays on top of windows, in columns. It builds up flake by flake and rides along when a window moves.
/// Ducks leave tracks, and the mouse makes balls out of it.
public struct Snow: Sendable {
    /// Width of a column and height of a step, in points.
    public static let column: CGFloat = 3
    public static let step: CGFloat = 1.5
    /// Seconds until nothing more fits.
    private static let duration: CGFloat = 15 * 60
    /// Height of the small heap below a flake, and how much snow that is.
    private static let heap: CGFloat = 2
    private static let heapArea: CGFloat = 10
    /// Snow of windows that are gone comes back with them, for example from another space.
    private static let memory: TimeInterval = 24 * 3600
    /// Seconds from when a flake can be seen until it lies there.
    public static let flight: TimeInterval = 1.6

    private struct Cover {
        var frame: CGRect
        var heights: [CGFloat]
        /// Flakes on their way down.
        var flakes: [(column: Int, size: CGFloat, wait: TimeInterval)] = []
        /// Share of the next flake.
        var pending: CGFloat = 0
        /// Seconds since the window was there, moved and lost snow.
        var gone: TimeInterval = 0
        var rested: TimeInterval = 0
        var calm: TimeInterval = 10
        var speed = CGPoint.zero
        /// Changed since it last settled.
        var isDirty = true
    }

    private var covers: [Int: Cover] = [:]
    /// Counts up whenever any snow changes.
    public private(set) var version = 0

    public init() {}

    /// Lets it snow.
    /// - Parameters:
    ///   - grounds: everything snow can lie on, at the top edge of its frame.
    ///   - rate: 1 needs about a quarter of an hour until nothing more fits.
    /// - Returns: where flakes will land, and where snow trickles down from a window that was jerked.
    mutating func fall(
        _ elapsed: TimeInterval, on grounds: [WindowInfo], rate: CGFloat, using random: inout SeededRandom
    ) -> (flakes: [CGPoint], slides: [CGPoint]) {
        var flakes: [CGPoint] = []
        var slides: [CGPoint] = []
        let elapsed = min(max(elapsed, 0), 1)
        let known = Set(grounds.map(\.id))
        for id in covers.keys where !known.contains(id) {
            covers[id]!.gone += elapsed
            // Snow on the floor is gone when the Dock appears there.
            guard id < 0 || covers[id]!.gone > Self.memory else { continue }
            covers[id] = nil
            version += 1
        }
        for ground in grounds {
            let count = max(Int(ground.frame.width / Self.column), 1)
            var cover = covers[ground.id] ?? Cover(frame: ground.frame, heights: Array(repeating: 0, count: count))
            // Whoever comes back somewhere else was not jerked.
            if cover.gone > 0 { cover.frame.origin = ground.frame.origin }
            cover.gone = 0
            slides += Self.move(&cover, to: ground.frame, elapsed, using: &random)
            Self.resize(&cover, to: ground.frame, count)

            cover.pending += elapsed * rate * CGFloat(count) * 15 * 1.25 / Self.heapArea / Self.duration
            for _ in 0..<min(Int(cover.pending), 12) {
                // Of two places it prefers the lower one, so nothing grows into a peak.
                let places = (0..<2).map { _ in Int.random(in: 0..<count, using: &random) }
                let column = cover.heights[places[0]] < cover.heights[places[1]] ? places[0] : places[1]
                guard cover.heights[column] < Self.limit(column, of: count) else { continue }
                cover.flakes.append((column, Self.heap, Self.flight))
                flakes.append(
                    CGPoint(
                        x: ground.frame.minX + (CGFloat(column) + 0.5) * Self.column,
                        y: ground.frame.maxY + cover.heights[column]))
            }
            cover.pending = cover.pending.truncatingRemainder(dividingBy: 1)

            for i in cover.flakes.indices {
                cover.flakes[i].wait -= elapsed
                guard cover.flakes[i].wait <= 0 else { continue }
                let (middle, size, _) = cover.flakes[i]
                for column in max(middle - 5, 0)..<max(min(middle + 6, count), 0) {
                    let distance = CGFloat(column - middle)
                    let height = cover.heights[column] + size * exp(-distance * distance / 8)
                    cover.heights[column] = max(cover.heights[column], min(height, Self.limit(column, of: count)))
                }
                cover.isDirty = true
            }
            cover.flakes.removeAll { $0.wait <= 0 }
            if cover.isDirty { version += 1 }
            covers[ground.id] = cover
        }
        return (flakes, slides)
    }

    /// After everybody left tracks.
    mutating func settle() {
        for id in covers.keys where covers[id]!.isDirty {
            Self.slump(&covers[id]!.heights)
            covers[id]!.isDirty = false
        }
    }

    /// No walls and no needles beside tracks.
    private static func slump(_ heights: inout [CGFloat]) {
        for i in heights.indices.dropFirst() { heights[i] = min(heights[i], heights[i - 1] + 2 * step) }
        for i in heights.indices.dropLast().reversed() { heights[i] = min(heights[i], heights[i + 1] + 2 * step) }
    }

    /// Snow rides along. Only a jerk shakes off a bit, never more than a third and never the lowest layer.
    private static func move(
        _ cover: inout Cover, to frame: CGRect, _ elapsed: TimeInterval, using random: inout SeededRandom
    ) -> [CGPoint] {
        cover.rested += elapsed
        cover.calm += elapsed
        let way = CGPoint(x: frame.minX - cover.frame.minX, y: frame.maxY - cover.frame.maxY)
        // Resizing is not moving.
        guard way != .zero, frame.size == cover.frame.size else {
            if cover.rested > 0.15 { cover.speed = .zero }
            return []
        }
        let seconds = min(max(cover.rested, 1.0 / 120), 0.1)
        cover.rested = 0
        let speed = CGPoint(x: way.x / seconds, y: way.y / seconds)
        let jerk = hypot(speed.x - cover.speed.x, speed.y - cover.speed.y)
        let share = min(1, seconds * 9)
        cover.speed.x += (speed.x - cover.speed.x) * share
        cover.speed.y += (speed.y - cover.speed.y) * share
        guard jerk > 2400, cover.calm > 2.5 else { return [] }
        cover.calm = 0
        cover.isDirty = true
        var slides: [CGPoint] = []
        for i in cover.heights.indices {
            let height = cover.heights[i]
            let loss = min(height * .random(in: 0.12...0.32, using: &random), max(0, height - 2 * step))
            guard loss > 0 else { continue }
            cover.heights[i] -= loss
            if loss > step, slides.count < 4, .random(in: 0..<1, using: &random) < 0.05 {
                slides.append(CGPoint(x: frame.minX + CGFloat(i) * column, y: frame.maxY + height))
            }
        }
        return slides
    }

    private static func resize(_ cover: inout Cover, to frame: CGRect, _ count: Int) {
        defer { cover.frame = frame }
        guard count != cover.heights.count else { return }
        // Snow stays where it is on the screen, whichever side was pulled.
        let isLeft = frame.minX != cover.frame.minX && abs(frame.maxX - cover.frame.maxX) < 1
        let shift = isLeft ? count - cover.heights.count : 0
        cover.heights = (0..<count).map { i in
            // What lay in the middle can be at the corner now.
            cover.heights.indices.contains(i - shift) ? min(cover.heights[i - shift], 20 * room(i, of: count)) : 0
        }
        cover.flakes = []
        cover.isDirty = true
    }

    mutating func forget(_ id: Int) { covers[id] = nil }

    /// - Parameter share: 0 is nothing, 1 is as much as fits.
    mutating func fill(_ share: CGFloat, on grounds: [WindowInfo]) {
        for ground in grounds {
            let count = max(Int(ground.frame.width / Self.column), 1)
            covers[ground.id] = Cover(
                frame: ground.frame, heights: (0..<count).map { Self.limit($0, of: count) * share })
        }
        version += 1
    }

    /// Average height between two places.
    func depth(_ id: Int, from minX: CGFloat, to maxX: CGFloat) -> CGFloat {
        let range = columns(id, (minX + maxX) / 2, (maxX - minX) / 2)
        guard let cover = covers[id], !range.isEmpty else { return 0 }
        return cover.heights[range].reduce(0, +) / CGFloat(range.count)
    }

    /// Hardly more than `height` is left around a place, in small heaps, because a flat rest looks like a line.
    /// - Returns: how much was there, in square points.
    @discardableResult
    mutating func press(_ id: Int, _ x: CGFloat, _ reach: CGFloat, to height: CGFloat) -> CGFloat {
        var sum: CGFloat = 0
        for i in columns(id, x, reach) {
            let rest = height * Self.crumbs(i)
            guard let now = covers[id]?.heights[i], now > rest else { continue }
            sum += now - rest
            covers[id]?.heights[i] = rest
            covers[id]?.isDirty = true
            version += 1
        }
        return sum * Self.column
    }

    /// From 0 to 1.3 with gaps, always the same for a column.
    private static func crumbs(_ i: Int) -> CGFloat {
        CGFloat(max(0, 0.9 * sin(Double(i) * 0.23) + 0.9 * sin(Double(i) * 0.41 + 1) - 0.5))
    }

    /// Steps that hang over the edge, so that there is no straight line along it. None below thin snow.
    static func overhang(_ i: Int, below steps: Int) -> Int {
        let waves = 2 + 1.2 * sin(Double(i) * 0.37) + 0.9 * sin(Double(i) * 0.83 + 2)
        return min(Int(max(waves, 0).rounded()), steps / 2, SnowStrip.maxOverhang)
    }

    @discardableResult
    mutating func take(_ id: Int, _ x: CGFloat, _ reach: CGFloat) -> CGFloat { press(id, x, reach, to: 0) }

    /// Comes back where snow can lie, in a small heap.
    /// - Parameters:
    ///   - area: in square points.
    ///   - reach: half the width of the heap.
    mutating func give(_ id: Int, _ x: CGFloat, _ area: CGFloat, reach: CGFloat = 5 * Self.column) {
        let range = columns(id, x, reach)
        guard let count = covers[id]?.heights.count else { return }
        for i in range {
            let limit = Self.limit(i, of: count)
            guard limit > 0, let now = covers[id]?.heights[i] else { continue }
            covers[id]?.heights[i] = max(now, min(now + area / Self.column / CGFloat(range.count), limit + Self.step))
            covers[id]?.isDirty = true
            version += 1
        }
    }

    private func columns(_ id: Int, _ x: CGFloat, _ reach: CGFloat) -> Range<Int> {
        guard let cover = covers[id] else { return 0..<0 }
        let first = max(Int(((x - reach - cover.frame.minX) / Self.column).rounded()), 0)
        let last = min(Int(((x + reach - cover.frame.minX) / Self.column).rounded()), cover.heights.count)
        return first..<max(last, first)
    }

    func height(_ id: Int, at x: CGFloat) -> CGFloat {
        guard let cover = covers[id] else { return 0 }
        let i = Int((x - cover.frame.minX) / Self.column)
        return cover.heights.indices.contains(i) ? cover.heights[i] : 0
    }

    /// Whole steps per column between two places.
    func profile(_ id: Int, from minX: CGFloat, to maxX: CGFloat) -> (x: CGFloat, first: Int, steps: [Int]) {
        guard let cover = covers[id] else { return (minX, 0, []) }
        let first = max(Int(((minX - cover.frame.minX) / Self.column).rounded(.up)), 0)
        let last = min(Int((maxX - cover.frame.minX) / Self.column), cover.heights.count)
        guard first < last else { return (minX, 0, []) }
        return (
            cover.frame.minX + CGFloat(first) * Self.column, first,
            cover.heights[first..<last].map { Int(($0 / Self.step).rounded()) }
        )
    }

    /// From 0 to 1, flat towards both ends and nothing on the round corners of a window, which are up to 26 points wide.
    private static func room(_ i: Int, of count: Int) -> CGFloat {
        min(1, max(CGFloat(min(i, count - 1 - i) - 7) / 8, 0))
    }

    /// Gentle waves.
    private static func limit(_ i: Int, of count: Int) -> CGFloat {
        let waves = 15 + 2.7 * sin(Double(i) * 0.13) + 1.8 * sin(Double(i) * 0.31 + 1)
        return CGFloat(waves) * room(i, of: count)
    }
}

extension World {
    /// It fell down together with its window.
    public mutating func forgetSnow(_ id: Int) { snow.forget(id) }

    mutating func snowFalls(_ elapsed: TimeInterval) {
        guard hasSnow else { return }
        let edges = wholeEdges
        let (flakes, slides) = snow.fall(elapsed, on: grounds, rate: snowRate, using: &random)
        // What happens behind another window is not seen.
        func isVisible(_ place: CGPoint) -> Bool {
            edges.contains { $0.contains(place.x) && (0...20).contains(place.y - $0.y) }
        }
        events += flakes.filter(isVisible).map { .flake($0) }
        events += slides.filter(isVisible).map { .puff($0, amount: 6) }
    }

    /// Ducks and balls press it down, once all of them followed their window.
    mutating func tread() {
        guard hasSnow else { return }
        for duck in ducks where !duck.onBack && duck.feel.lift == 0 {
            guard let id = duck.body.platformID else { continue }
            switch duck.state {
            case .walk, .push:
                let foot: CGFloat = Int(duck.steps / 0.2) % 2 == 0 ? 6 : -6
                snow.press(id, duck.body.x + foot * scale, 4 * scale, to: 3)
            default:
                snow.press(id, duck.body.x, (duck.kind == .mama ? 18 : 12) * scale, to: 3)
            }
        }
        if let snowman, let id = snowman.body.platformID {
            for ball in snowman.balls where ball.lift == 0 {
                snow.press(id, snowman.body.x + ball.offset, CGFloat(ball.radius) * pixel, to: 3)
            }
        }
        for ball in balls where ball.below == nil && ball.isSettled {
            if let id = ball.body.platformID { snow.press(id, ball.body.x, ball.radius * 0.7 * pixel, to: 3) }
        }
    }
}
