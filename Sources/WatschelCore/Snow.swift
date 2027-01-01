#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

/// Snow that stays on top of windows, in columns. Ducks leave tracks, the mouse wipes it away or rolls it up, and it
/// slides off when the window moves.
public struct Snow: Sendable {
    /// Width of a column and height of a step, in points.
    public static let column: CGFloat = 3
    public static let step: CGFloat = 1.5

    private struct Cover {
        var frame: CGRect
        var heights: [CGFloat]
    }

    private var covers: [Int: Cover] = [:]
    private var pending: CGFloat = 0
    /// Counts up whenever any snow changes.
    public private(set) var version = 0

    public init() {}

    /// Lets it snow.
    /// - Parameters:
    ///   - grounds: everything snow can lie on, at the top edge of its frame.
    ///   - rate: 1 needs about three minutes until nothing more fits.
    /// - Returns: where snow slides off.
    public mutating func fall(_ elapsed: TimeInterval, on grounds: [WindowInfo], rate: CGFloat) -> [CGPoint] {
        var slides: [CGPoint] = []
        let isFirst = covers.isEmpty
        let known = Set(grounds.map(\.id))
        if covers.keys.contains(where: { !known.contains($0) }) {
            covers = covers.filter { known.contains($0.key) }
            version += 1
        }

        pending += CGFloat(min(max(elapsed, 0), 1))
        let growth = pending >= 1 ? pending * rate / 18 : 0
        if pending >= 1 { pending = 0 }

        for ground in grounds {
            let count = max(Int(ground.frame.width / Self.column), 1)
            guard var cover = covers[ground.id] else {
                // Some already lies there when the ducks arrive.
                let heights = (0..<count).map { isFirst ? Self.limit($0, of: count) / 2 : 0 }
                covers[ground.id] = Cover(frame: ground.frame, heights: heights)
                version += 1
                continue
            }
            if cover.frame.minX != ground.frame.minX || cover.frame.maxY != ground.frame.maxY {
                if let highest = cover.heights.indices.max(by: { cover.heights[$0] < cover.heights[$1] }),
                    cover.heights[highest] >= Self.step
                {
                    slides.append(
                        CGPoint(x: ground.frame.minX + CGFloat(highest) * Self.column, y: ground.frame.maxY))
                }
                if cover.heights.contains(where: { $0 > 0 }) {
                    cover.heights = cover.heights.map { $0 < Self.step ? 0 : $0 * 0.75 }
                    version += 1
                }
            }
            if cover.heights.count != count {
                cover.heights = (0..<count).map { $0 < cover.heights.count ? cover.heights[$0] : 0 }
                version += 1
            }
            cover.frame = ground.frame
            if growth > 0 {
                let heights = cover.heights.enumerated().map { i, height in
                    // Never lower than now, for example at a new end of a narrower window.
                    max(height, min(height + growth, Self.limit(i, of: count)))
                }
                if heights != cover.heights {
                    cover.heights = heights
                    version += 1
                }
            }
            covers[ground.id] = cover
        }
        return slides
    }

    /// Nothing higher than `height` is left around a place.
    /// - Returns: how much was there, in square points.
    @discardableResult
    mutating func press(_ id: Int, _ x: CGFloat, _ reach: CGFloat, to height: CGFloat) -> CGFloat {
        var sum: CGFloat = 0
        for i in columns(id, x, reach) {
            guard let now = covers[id]?.heights[i], now > height else { continue }
            sum += now - height
            covers[id]?.heights[i] = height
            version += 1
        }
        return sum * Self.column
    }

    mutating func take(_ id: Int, _ x: CGFloat, _ reach: CGFloat) -> CGFloat { press(id, x, reach, to: 0) }

    /// Comes back where snow can lie, in a small heap.
    /// - Parameter area: in square points.
    mutating func give(_ id: Int, _ x: CGFloat, _ area: CGFloat) {
        let range = columns(id, x, 5 * Self.column)
        guard let count = covers[id]?.heights.count else { return }
        for i in range {
            let limit = Self.limit(i, of: count)
            guard limit > 0, let now = covers[id]?.heights[i] else { continue }
            covers[id]?.heights[i] = max(now, min(now + area / Self.column / CGFloat(range.count), limit + Self.step))
            version += 1
        }
    }

    private func columns(_ id: Int, _ x: CGFloat, _ reach: CGFloat) -> Range<Int> {
        guard let cover = covers[id] else { return 0..<0 }
        let first = max(Int(((x - reach - cover.frame.minX) / Self.column).rounded()), 0)
        let last = min(Int(((x + reach - cover.frame.minX) / Self.column).rounded()), cover.heights.count)
        return first..<max(last, first)
    }

    /// The mouse wipes along a line. Only reaches what can be seen, so only the given platforms, which are `inset`
    /// shorter at both ends.
    /// - Returns: where snow flies up.
    public mutating func sweep(from start: CGPoint, to end: CGPoint, platforms: [Platform], inset: CGFloat = 0)
        -> [CGPoint]
    {
        guard !covers.isEmpty, start != end else { return [] }
        var puffs: [CGPoint] = []
        let steps = min(Int(hypot(end.x - start.x, end.y - start.y) / 6) + 1, 400)
        for step in 1...steps {
            let t = CGFloat(step) / CGFloat(steps)
            let point = CGPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t)
            for platform in platforms
            where platform.distance(to: point.x) <= inset && abs(point.y - platform.y - 4) < 8 {
                let height = height(platform.id, at: point.x)
                press(platform.id, point.x, 9, to: 0)
                if height >= 2 * Self.step { puffs.append(CGPoint(x: point.x, y: platform.y)) }
            }
        }
        return puffs
    }

    func height(_ id: Int, at x: CGFloat) -> CGFloat {
        guard let cover = covers[id] else { return 0 }
        let i = Int((x - cover.frame.minX) / Self.column)
        return cover.heights.indices.contains(i) ? cover.heights[i] : 0
    }

    /// Whole steps per column between two places.
    public func profile(_ id: Int, from minX: CGFloat, to maxX: CGFloat) -> (x: CGFloat, steps: [Int]) {
        guard let cover = covers[id] else { return (minX, []) }
        let first = max(Int(((minX - cover.frame.minX) / Self.column).rounded(.up)), 0)
        let last = min(Int((maxX - cover.frame.minX) / Self.column), cover.heights.count)
        guard first < last else { return (minX, []) }
        return (
            cover.frame.minX + CGFloat(first) * Self.column,
            cover.heights[first..<last].map { Int(($0 / Self.step).rounded()) }
        )
    }

    /// Gentle waves, flat towards both ends and nothing on the round corners of a window.
    private static func limit(_ i: Int, of count: Int) -> CGFloat {
        let waves = 9 + 2 * sin(Double(i) * 0.13) + 1.5 * sin(Double(i) * 0.31 + 1)
        return CGFloat(waves) * min(1, max(CGFloat(i - 3) / 5, 0), max(CGFloat(count - 4 - i) / 5, 0))
    }
}

extension World {
    mutating func snowFalls(_ elapsed: TimeInterval) {
        guard hasSnow else { return }
        let edges = wholeEdges
        // Snow that slides off behind another window is not seen.
        let slides = snow.fall(elapsed, on: grounds, rate: snowRate)
            .filter { place in edges.contains { $0.y == place.y && $0.contains(place.x) } }
        events += slides.map { .puff($0, amount: 5) }
        tread()
    }

    /// Ducks and balls press it down.
    private mutating func tread() {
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
