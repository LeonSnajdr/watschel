#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

/// Snow rises to meet a slow mouse, because the real one is hard to hit: macOS needs the lowest points of it for moving
/// and resizing the window.
struct SnowHeap: Sendable {
    /// In points.
    static let height: CGFloat = 18
    static let reach: CGFloat = 19.5

    var edge = 0
    var x: CGFloat = 0
    /// From 0 to 1.
    var rise: CGFloat = 0

    // The mouse
    var place: CGPoint?
    var speed: CGFloat = 0
    /// Seconds since it became slow.
    var calm: TimeInterval = 0

    var isMoving: Bool { rise != 0 && rise != 1 }

    func height(_ id: Int, at x: CGFloat) -> CGFloat {
        guard id == edge, rise > 0 else { return 0 }
        let distance = (x - self.x) / Self.reach
        return abs(distance) < 1 ? rise * Self.height * (cos(distance * .pi) + 1) / 2 : 0
    }
}

/// Snow on an edge, as steps per column.
public struct SnowStrip: Equatable, Sendable {
    /// The left end.
    public let x: CGFloat
    public let steps: [Int]
    /// Steps below the edge.
    public let overhang: [Int]
    /// What can be picked up, a bit more than what can be seen.
    public let grip: [Int]

    public static let maxOverhang = 4
    public static let none = SnowStrip(x: 0, steps: [0], overhang: [0], grip: [0])

    public func looksLike(_ other: SnowStrip) -> Bool { steps == other.steps && overhang == other.overhang }
}

extension World {
    /// What of the snow can be seen on an edge. The edge is `inset` shorter at both ends.
    /// - Parameter slack: stays that far away from the ends.
    public func snowStrip(_ edge: Platform, slack: CGFloat = 0) -> SnowStrip {
        let inset = Self.inset(scale) - slack
        let (x, first, whole) = snow.profile(edge.id, from: edge.minX - inset, to: edge.maxX + inset)
        // Round where another window cuts it off.
        let steps = whole.indices.map { i in
            min(whole[i], Int(3 * CGFloat(min(i, whole.count - 1 - i) + 1).squareRoot()))
        }
        let heap = steps.indices.map { i in
            steps[i] > 0 ? self.heap.height(edge.id, at: x + (CGFloat(i) + 0.5) * Snow.column) : 0
        }
        let risen = zip(steps, heap).map { $0 + Int(($1 / Snow.step).rounded()) }
        return SnowStrip(
            x: x, steps: risen, overhang: steps.indices.map { Snow.overhang(first + $0, below: steps[$0]) },
            grip: zip(risen, heap).map { $0 + ($1 > 6 ? 5 : 0) })
    }

    /// Changes whenever the heap looks different.
    public var heapLook: [Int] { heap.rise == 0 ? [] : [heap.edge, Int(heap.x * 2), Int(heap.rise * 24)] }

    /// The mouse is somewhere without a pressed button, or nil if it has nothing to do with snow.
    public mutating func hover(_ place: CGPoint?, _ elapsed: TimeInterval) {
        let dt = CGFloat(min(max(elapsed, 0.001), 0.1))
        let last = heap.place
        heap.place = place
        hoveredBall = nil
        var edge: Platform?
        if let place, hasSnow, heldBall == nil {
            let speed = last.map { hypot(place.x - $0.x, place.y - $0.y) / dt } ?? 600
            heap.speed = last == nil ? speed : heap.speed + (speed - heap.speed) * min(1, dt * 9)
            hoveredBall = ball(at: place)
            if hoveredBall == nil { edge = snowyEdge(near: place) }
        }
        heap.calm = edge != nil && heap.speed < 240 ? heap.calm + elapsed : 0
        let rises = edge != nil && (heap.calm > 0.06 || heap.rise > 0.3 && heap.speed < 420 && heap.edge == edge?.id)
        if rises, let place, let edge {
            if heap.rise < 0.05 || heap.edge != edge.id {
                heap.rise = 0
                heap.edge = edge.id
                heap.x = place.x
            } else if abs(place.x - heap.x) > 7.5 {
                heap.x += (place.x - heap.x) * min(1, dt * 9)
            }
        }
        let goal: CGFloat = rises ? 1 : 0
        heap.rise += (goal - heap.rise) * (reducesMotion ? 1 : min(1, dt * (rises ? 14 : 9)))
        if abs(goal - heap.rise) < 0.02 { heap.rise = goal }
    }

    /// So that somebody looks more often.
    public func isNearSnow(_ place: CGPoint) -> Bool { ball(at: place) != nil || snowyEdge(near: place) != nil }

    private func snowyEdge(near place: CGPoint) -> Platform? {
        guard hasSnow else { return nil }
        return wholeEdges.first { edge in
            let height = snow.height(edge.id, at: place.x)
            return height >= Snow.step / 2 && place.x > edge.minX + 15 && place.x < edge.maxX - 15
                && place.y > edge.y + 1 && place.y < edge.y + height + 15 + heap.height(edge.id, at: place.x)
        }
    }

    /// Snow that can be picked up there.
    func edgeWithSnow(at place: CGPoint) -> Platform? {
        guard hasSnow else { return nil }
        return wholeEdges.first { edge in
            let height = snow.height(edge.id, at: place.x)
            let risen = heap.height(edge.id, at: place.x)
            return edge.contains(place.x) && height >= Snow.step / 2 && place.y > edge.y + 1
                && place.y < edge.y + height + risen + (risen > 6 ? 5 * Snow.step : 0) + Snow.step
        }
    }

    /// The closest ball, with a bit of room around it.
    public func ball(at place: CGPoint) -> Int? {
        let room = max(RolledBall.room * pixel, 8)
        func distance(_ ball: RolledBall) -> CGFloat {
            let feet = feet(ball)
            return hypot(place.x - feet.x, place.y - feet.y - (ball.radius + 0.5) * pixel) - ball.radius * pixel
        }
        return balls.map { ($0.id, distance($0)) }.filter { $0.1 < room }.min { $0.1 < $1.1 }?.0
    }
}
