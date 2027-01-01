#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

/// What ducks do when told to, for trying things out.
public enum Act: CaseIterable, Sendable { case pet, cheer, tip, dizzy, yawn, sleep, wake, startle }

extension World {
    /// - Parameter chicks: nil for everybody.
    public mutating func perform(_ act: Act, chicks: Bool? = nil) {
        for i in ducks.indices where chicks == nil || chicks == (ducks[i].kind == .chick) {
            if case .held = ducks[i].state { continue }
            switch act {
            case .pet: pet(ducks[i].id)
            case .cheer: cheer(i, 2.4)
            case .tip where ducks[i].body.platformID != nil && !ducks[i].onBack: set(i, .tipped(since: 0), 0)
            case .dizzy where ducks[i].body.platformID != nil && !ducks[i].onBack: set(i, .dizzy, 2.8)
            case .tip, .dizzy: break
            case .yawn: ducks[i].yawnBegan = ducks[i].time
            case .sleep: nap(ducks[i].id)
            case .wake: getUp(i, after: 0)
            case .startle: startle(i)
            }
        }
    }

    /// - Parameter share: 0 is nothing, 1 is as much as fits.
    public mutating func fillSnow(_ share: CGFloat) {
        guard hasSnow else { return }
        snow.fill(share, on: grounds)
    }

    /// Drops a ball next to mama.
    public mutating func addBall() {
        guard hasSnow, let edge = edgeOfMama else { return }
        let x = ducks[0].body.x + .random(in: 40...160, using: &random) * (Bool.random(using: &random) ? scale : -scale)
        let body = Body(x: min(max(x, edge.minX), edge.maxX), y: edge.y + 25 * pixel)
        balls.append(RolledBall(id: newID(), body: body, area: .pi * 16))
        makeRoom()
    }

    /// Puts a finished snowman next to mama.
    public mutating func addSnowman() {
        guard hasSnow, let edge = edgeOfMama else { return }
        let places = stride(from: edge.minX, through: edge.maxX, by: 10 * scale).filter { x in
            abs(x - ducks[0].body.x) > 50 * scale
                && !balls.contains { $0.body.platformID == edge.id && abs($0.body.x - x) < 50 * scale }
        }
        let x = places.min { abs($0 - ducks[0].body.x) < abs($1 - ducks[0].body.x) } ?? ducks[0].body.x
        var body = Body(x: x, y: edge.y)
        body.land(on: edge, x: x)
        handOver(Snowman(id: newID(), body: body))
    }

    private var edgeOfMama: Platform? {
        guard let mama = ducks.first else { return nil }
        return platforms.first { $0.id == mama.body.platformID && $0.contains(mama.body.x) } ?? platforms.first
    }
}
