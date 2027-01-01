#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

/// Snow that stays on top of windows, in columns. Ducks leave tracks, the mouse wipes it away, and it slides off when
/// the window moves.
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
    ///   - rate: 1 needs about ten minutes until nothing more fits.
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
        let growth = pending >= 1 ? pending * rate / 60 : 0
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

    /// Ducks and rolling balls press it down.
    public mutating func tread(_ world: World) {
        for duck in world.ducks where !duck.onBack {
            guard let id = duck.body.platformID else { continue }
            switch duck.state {
            case .walk, .push:
                let foot: CGFloat = Int(duck.steps / 0.2) % 2 == 0 ? 6 : -6
                press(id, duck.body.x + foot * world.scale, 4 * world.scale, to: Self.step)
            default:
                press(id, duck.body.x, (duck.kind == .mama ? 18 : 12) * world.scale, to: 3)
            }
        }
        if let snowman = world.snowman, let id = snowman.body.platformID {
            for ball in snowman.balls where ball.lift == 0 {
                press(id, snowman.body.x + ball.offset, CGFloat(ball.radius) * 3 * world.scale, to: 3)
            }
        }
    }

    private mutating func press(_ id: Int, _ x: CGFloat, _ reach: CGFloat, to height: CGFloat) {
        guard let cover = covers[id] else { return }
        let first = Int(((x - reach - cover.frame.minX) / Self.column).rounded())
        let last = Int(((x + reach - cover.frame.minX) / Self.column).rounded())
        for i in max(first, 0)..<max(min(last, cover.heights.count), max(first, 0)) where cover.heights[i] > height {
            covers[id]?.heights[i] = height
            version += 1
        }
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
