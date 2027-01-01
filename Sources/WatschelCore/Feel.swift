#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

/// How a duck looks while it does something. Goes on in every state, so nothing ever jumps.
/// Lengths are in sprite pixels, directions are those of the screen.
public struct Feel: Sendable {
    /// Height, 1 is normal.
    public internal(set) var squash: CGFloat = 1
    /// How far the head is beside the feet.
    public internal(set) var lean: CGFloat = 0
    /// How far the feet are beside the head.
    public internal(set) var swing: CGFloat = 0
    /// Height above the ground while hopping on the spot.
    public internal(set) var lift: CGFloat = 0
    /// How long it was stroked, 0 to 1.
    public internal(set) var joy: CGFloat = 0
    /// 0 is awake, 1 is fast asleep.
    public internal(set) var sleepiness: CGFloat = 0
    /// 0 stands, 1 sits on its feet.
    public internal(set) var tuck: CGFloat = 0

    var squashSpeed: CGFloat = 0
    var leanSpeed: CGFloat = 0
    var swingSpeed: CGFloat = 0
    var liftSpeed: CGFloat = 0
    /// Nothing swings any more.
    private(set) var isSettled = true

    /// Where the springs want to go.
    struct Goal {
        var squash: CGFloat = 1
        var lean: CGFloat = 0
        var swingDamping: CGFloat = 7
    }

    static let gravity: CGFloat = 150
    private static let longestStep: CGFloat = 1 / 120

    /// Returns true when it comes down from a hop.
    mutating func step(_ dt: CGFloat, to goal: Goal) -> Bool {
        var landed = false
        var rest = dt
        while rest > 0 {
            landed = move(min(rest, Self.longestStep), to: goal) || landed
            rest -= Self.longestStep
        }
        isSettled =
            lift == 0 && abs(squash - goal.squash) < 0.004 && abs(squashSpeed) < 0.03 && abs(lean - goal.lean) < 0.03
            && abs(leanSpeed) < 0.2 && abs(swing) < 0.03 && abs(swingSpeed) < 0.2
        return landed
    }

    private mutating func move(_ dt: CGFloat, to goal: Goal) -> Bool {
        squashSpeed += ((goal.squash - squash) * 430 - squashSpeed * 15) * dt
        squash = min(max(squash + squashSpeed * dt, 0.28), 1.45)
        leanSpeed += ((goal.lean - lean) * 190 - leanSpeed * 10) * dt
        lean = min(max(lean + leanSpeed * dt, -4.5), 4.5)
        swingSpeed += (-swing * 150 - swingSpeed * goal.swingDamping) * dt
        swing = min(max(swing + swingSpeed * dt, -5), 5)

        guard lift > 0 || liftSpeed > 0 else { return false }
        liftSpeed -= Self.gravity * dt
        lift += liftSpeed * dt
        guard lift <= 0 else { return false }
        squashSpeed -= min(-liftSpeed * 0.13, 4)
        lift = 0
        liftSpeed = 0
        return true
    }

    /// For people who asked macOS for less motion.
    mutating func freeze() {
        (squash, lean, swing, lift) = (1, 0, 0, 0)
        (squashSpeed, leanSpeed, swingSpeed, liftSpeed) = (0, 0, 0, 0)
        isSettled = true
    }
}
