#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

/// Something that stands on a platform, rides along with its window and falls when it disappears.
public struct Body: Sendable {
    public internal(set) var x: CGFloat
    public internal(set) var y: CGFloat
    public var feet: CGPoint { CGPoint(x: x, y: y) }
    /// The platform below the feet, nil while in the air.
    public internal(set) var platformID: Int?
    private var offset: CGFloat = 0
    private(set) var fallSpeed: CGFloat = 0
    /// Where the mouse let go of it. Only that counts as a drop, not hopping or a window that disappears.
    var droppedFrom: CGFloat?

    init(x: CGFloat, y: CGFloat) {
        self.x = x
        self.y = y
    }

    mutating func land(on platform: Platform, x newX: CGFloat) {
        x = min(max(newX, platform.minX), platform.maxX)
        y = platform.y
        offset = x - platform.originX
        platformID = platform.id
        fallSpeed = 0
    }

    mutating func letGo() {
        platformID = nil
        fallSpeed = 0
    }

    /// Follows the platform. Returns nil if it is gone or covered at this spot.
    mutating func ride(_ platforms: [Platform]) -> Platform? {
        guard let id = platformID else { return nil }
        guard let platform = platforms.first(where: { $0.id == id && $0.contains($0.originX + offset) })
        else {
            letGo()
            return nil
        }
        land(on: platform, x: platform.originX + offset)
        return platform
    }

    /// How far a floor is to the side or above. Of equal ones the highest comes first.
    private func detour(to floor: Platform) -> (CGFloat, CGFloat) {
        (floor.distance(to: x) + max(floor.y - y, 0), -floor.y)
    }

    mutating func fall(_ dt: CGFloat, _ platforms: [Platform], maxSpeed: CGFloat, gravity: CGFloat = 900) {
        fallSpeed = min(fallSpeed + gravity * dt, maxSpeed)
        let nextY = y - fallSpeed * dt
        let below = platforms.filter { $0.contains(x) && $0.y <= y }
        if let target = below.max(by: { $0.y < $1.y }) {
            if target.y >= nextY { land(on: target, x: x) } else { y = nextY }
        } else if let floor = platforms.filter({ $0.id < 0 }).min(by: { detour(to: $0) < detour(to: $1) }) {
            if floor.y >= nextY || floor.distance(to: x) > 150 {
                // Below the floor, or off every screen, for example after a display was unplugged.
                land(on: floor, x: x)
            } else {
                // Right at the side of a screen or the Dock, where nothing can stand.
                // Not all at once.
                x += min(max(min(max(x, floor.minX), floor.maxX) - x, -500 * dt), 500 * dt)
                y = nextY
            }
        }
    }
}

extension Platform {
    func distance(to x: CGFloat) -> CGFloat { max(minX - x, x - maxX, 0) }
}
