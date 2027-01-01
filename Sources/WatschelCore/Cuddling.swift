#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

/// In the evening chicks sit close to mama, the last one on her back.
extension World {
    /// Where a chick sits on mama, seen from her feet.
    static let back = CGSize(width: 17, height: 20)

    /// Like `followMama`: false once the chick is in its place.
    mutating func cuddle(_ i: Int, _ platform: Platform, at place: CGFloat, on target: Platform) -> Bool {
        let mama = ducks[0]
        let x = ducks[i].body.x
        if target == platform, climbs(i), canClimb, abs(x - mama.body.x) < 110 * scale {
            hop(i, to: target, x: backX)
            ducks[i].onBack = true
            return true
        }
        if target != platform {
            run(i, from: platform, to: target, x: place)
            return true
        }
        let distance = abs(place - x)
        if distance <= 4 * scale {
            ducks[i].facesLeft = mama.body.x < x
            if case .walk = ducks[i].state { set(i, .rest, .random(in: 2...5, using: &random)) }
            return false
        }
        ducks[i].state = .walk(to: place, hurry: distance > 150 * scale)
        return true
    }

    /// There is only room for the last one.
    func climbs(_ i: Int) -> Bool { i >= 2 && i == ducks.count - 1 }

    /// Left and right of mama in turns, all on one side if there is no room on the other.
    func cuddlePlace(_ i: Int, on platform: Platform) -> CGFloat {
        if climbs(i) { return min(max(backX, platform.minX), platform.maxX) }
        let mama = ducks[0].body.x
        var taken: [CGFloat: CGFloat] = [-1: 0, 1: 0]
        var place = mama
        for chick in 1...i {
            let preferred: CGFloat = (chick % 2 == 1) == ducks[0].facesLeft ? 1 : -1
            func spot(_ side: CGFloat) -> CGFloat { mama + side * (43 + 28 * taken[side]!) * scale }
            let fits = [preferred, -preferred].first { platform.contains(spot($0)) }
            let side = fits ?? preferred
            place = min(max(spot(side), platform.minX), platform.maxX)
            taken[side]! += 1
        }
        return place
    }

    private var backX: CGFloat { ducks[0].body.x + (ducks[0].facesLeft ? 1 : -1) * Self.back.width * scale }

    /// Mama sits still and nobody is hungry.
    var isCarrying: Bool {
        guard mood == .cuddly, bread.isEmpty, ducks[0].body.platformID != nil, ducks[0].feel.lift == 0,
            ducks[0].feel.joy <= 0.7, ducks[0].feel.tilt == 0, case .rest = ducks[0].state
        else { return false }
        return true
    }

    /// Nobody climbs on somebody who still wobbles.
    var canClimb: Bool { isCarrying && ducks[0].feel.isSettled && !ducks[0].isTouched }

    /// The only way down from mama's back, also while still hopping there.
    mutating func getOff(_ i: Int) {
        ducks[i].onBack = false
        ducks[i].body.letGo()
        ducks[i].state = .fall
    }

    /// Keeps a chick on mama's back. Returns false when it has to get off.
    mutating func sitOnMama(_ i: Int, _ platform: Platform) -> Bool {
        let stays = climbs(i) && isCarrying && ducks[0].body.platformID == platform.id
        if stays {
            ducks[i].body.land(on: platform, x: backX)
            ducks[i].facesLeft = ducks[0].facesLeft
        }
        ducks[i].body.y = platform.y + Self.back.height * scale
        if !stays { getOff(i) }
        return stays
    }
}
