#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

/// Whether a duck wants to sleep. Carrying, hopping and landing do not change it.
struct Bed: Sendable {
    /// At night it sleeps, unless it was woken less than two minutes ago.
    var awakeUntil = -TimeInterval.infinity
    /// By day it only sleeps when told to.
    var sleepsUntil = -TimeInterval.infinity
    /// Half awake for a moment.
    var drowsyUntil = -TimeInterval.infinity
    /// What it does about it, which begins at `turnsAt`.
    var isIn = false
    var turnsAt = -TimeInterval.infinity
    /// How long mama is gone.
    var alone: TimeInterval = 0
    var snore: TimeInterval = 0
    var wearsNightcap = false
}

extension Duck {
    /// Also keeps the nightcap on while it is half awake.
    public var wearsNightcap: Bool { bed.wearsNightcap }
}

extension World {
    static let napLength: TimeInterval = 120

    /// Whether the whole family is asleep, or just about to be.
    public var sleeping: Bool { !ducks.isEmpty && ducks.indices.allSatisfy(wantsSleep) }

    func wantsSleep(_ i: Int) -> Bool {
        let duck = ducks[i]
        return isNight ? duck.time >= duck.bed.awakeUntil : duck.time < duck.bed.sleepsUntil
    }

    // MARK: Actions

    /// Everybody sleeps until woken, or until the morning.
    public mutating func sleep() {
        for i in ducks.indices { layDown(i, for: .infinity, after: i == 0 ? 1.6 : 0.5 + 0.7 * Double(i - 1)) }
    }

    /// Everybody is awake, at night for two minutes.
    public mutating func wake() {
        for i in ducks.indices { getUp(i, after: i == 0 ? 0 : 0.3 * Double(i)) }
    }

    /// One duck sleeps for two minutes, at night until the morning.
    public mutating func nap(_ id: Int) {
        guard let i = index(id) else { return }
        layDown(i, for: Self.napLength, after: 0)
    }

    private mutating func layDown(_ i: Int, for seconds: TimeInterval, after delay: TimeInterval) {
        ducks[i].bed.awakeUntil = -.infinity
        ducks[i].bed.sleepsUntil = ducks[i].time + seconds
        ducks[i].bed.drowsyUntil = -.infinity
        ducks[i].bed.turnsAt = ducks[i].time + delay
    }

    mutating func getUp(_ i: Int, after delay: TimeInterval) {
        ducks[i].bed.awakeUntil = ducks[i].time + Self.napLength
        ducks[i].bed.sleepsUntil = -.infinity
        ducks[i].bed.turnsAt = ducks[i].time + delay
    }

    /// Who is played with does not get tired yet.
    mutating func stayUp(_ i: Int) {
        ducks[i].bed.awakeUntil = max(ducks[i].bed.awakeUntil, ducks[i].time + Self.napLength)
    }

    /// Mama is the last one to sleep and the first one to rise.
    mutating func nightChanged() {
        for i in ducks.indices {
            let nr = Double(i - 1)
            let delay = isNight ? (i == 0 ? 1.6 : 0.5 + 0.7 * nr) : (i == 0 ? 0.4 : 1.5 + 0.7 * nr)
            ducks[i].bed.awakeUntil = -.infinity
            ducks[i].bed.sleepsUntil = -.infinity
            ducks[i].bed.turnsAt = ducks[i].time + delay
        }
    }

    // MARK: Time

    mutating func getSleepy(_ i: Int, _ elapsed: TimeInterval) {
        if ducks[i].time >= ducks[i].bed.turnsAt { ducks[i].bed.isIn = wantsSleep(i) }
        let isIn = ducks[i].bed.isIn
        let before = ducks[i].feel.sleepiness
        var goal: CGFloat = isIn ? 1 : 0
        if isIn {
            // Waddles tiredly to its place.
            if case .walk = ducks[i].state { goal = 0.35 }
            if ducks[i].time < ducks[i].bed.drowsyUntil { goal = 0.35 }
        }
        switch ducks[i].state {
        // Nobody falls asleep in the air.
        case .held, .fall, .hop, .cheer, .push, .dizzy: goal = min(goal, before)
        case .rest, .walk, .tipped: break
        }
        let after = before + min(max(goal - before, -1.1 * elapsed), 0.3 * elapsed)
        ducks[i].feel.sleepiness = after

        if isIn, goal == 1, before < 0.2, after >= 0.2 { ducks[i].yawnBegan = ducks[i].time }
        if !isIn, before > 0.75, after <= 0.75 { ducks[i].yawnBegan = ducks[i].time + 0.15 }
        if !isIn, before > 0.05, after <= 0.05 {
            ducks[i].feel.squashSpeed += 3
            events.append(.chatter(ducks[i].kind))
        }
        if (before - 0.5) * (after - 0.5) < 0 { ducks[i].feel.squashSpeed -= 2.2 }
        if after >= 0.9 { ducks[i].bed.wearsNightcap = true }
        if after < 0.2 { ducks[i].bed.wearsNightcap = false }
        snore(i, elapsed)
    }

    private mutating func snore(_ i: Int, _ elapsed: TimeInterval) {
        guard ducks[i].isAsleep, ducks[i].body.platformID != nil else { return ducks[i].bed.snore = 0 }
        ducks[i].bed.snore -= elapsed
        guard ducks[i].bed.snore <= 0 else { return }
        // Soon after falling asleep more often than in the middle of the night.
        ducks[i].bed.snore = ducks[i].feel.sleepiness < 1 ? 1.5 : .random(in: 5...9, using: &random)
        let side: CGFloat = ducks[i].facesLeft ? -1 : 1
        let head = head(i)
        let pixel = ducks[i].pixel * scale
        events.append(.snore(CGPoint(x: head.x + side * 3 * pixel, y: head.y + pixel)))
    }

    /// Woken by the cold: mama was carried away.
    mutating func missMama(_ i: Int, _ platform: Platform, _ elapsed: TimeInterval) {
        guard i > 0, ducks[i].bed.isIn, isAway(i, platform) else { return ducks[i].bed.alone = 0 }
        ducks[i].bed.alone += elapsed
        if ducks[i].bed.alone > 1.4 + 0.5 * Double(i - 1) { ducks[i].bed.drowsyUntil = ducks[i].time + 1 }
    }
}
