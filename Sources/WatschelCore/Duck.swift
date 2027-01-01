#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

public struct Duck: Identifiable, Sendable {
    enum State: Sendable {
        case rest, fall, held
        case walk(to: CGFloat, hurry: Bool)
        /// Jumps for joy.
        case cheer
        /// Rolls a snowball, moved by `build`.
        case push
        /// Falls on its back for joy. Lies there as long as it likes.
        case tipped(since: CGFloat)
        /// Clicked too often.
        case dizzy
        case hop(from: CGPoint, platform: Int, x: CGFloat)
    }

    public let id: Int
    public let kind: Kind
    public internal(set) var body: Body
    public internal(set) var facesLeft = false
    /// "Hierbleiben": no walking or hopping.
    public internal(set) var stays = false
    /// Sits on mama's back, or hops there right now.
    public internal(set) var onBack = false
    public internal(set) var feel = Feel()
    var state = State.fall
    /// Seconds left in the current state, or progress of a hop.
    var timer: CGFloat = 0
    var steps: CGFloat = 0
    /// For people who asked macOS for less motion.
    var isStill = false

    /// Seconds since the world began. All deadlines are compared with it.
    var time: TimeInterval = 0
    var smilesUntil: TimeInterval = 0
    var yawnBegan = -TimeInterval.infinity
    var blinkBegan: TimeInterval = 2
    var bed = Bed()
    var touch = Touch()
    /// On the head after a snowball, 0 to 1.
    var snow: CGFloat = 0
    var snowSince: TimeInterval = 0
    /// When it throws one back.
    var throwsAt: TimeInterval?

    /// Side of a sprite pixel for ducks of normal size.
    public var pixel: CGFloat { kind == .mama ? 3 : 2.5 }
    public var isAsleep: Bool { feel.sleepiness > 0.7 }

    /// From 0 to 1, nil if it does not yawn.
    var yawn: CGFloat? {
        let progress = (time - yawnBegan) / 1.3
        return progress >= 0 && progress < 1 ? progress : nil
    }

    /// Added to `feel.squash`. Never keeps anybody busy.
    public var breath: CGFloat { 0.04 * sin(time * 2.1 + Double(id)) * feel.sleepiness }

    /// Layers of snow, 0 to 3.
    public var snowOnHead: Int { Int((snow * 3).rounded(.up)) }

    /// Angle of the stars around a dizzy head.
    public var stars: CGFloat? {
        if case .dizzy = state, !isStill { return (time * 5).truncatingRemainder(dividingBy: 2 * .pi) }
        return nil
    }

    public var pose: Pose {
        var pose = Pose(eyes: eyes, blush: feel.joy > 0.55 ? 2 : feel.joy > 0.25 ? 1 : 0, yawns: yawn != nil)
        let hidden = Int((feel.tuck * CGFloat(Pose.feet(kind))).rounded())
        switch state {
        case .rest, .dizzy, .tipped: pose.legs = hidden == 0 ? .stand : .tucked(hidden)
        case .fall, .held, .hop: pose.flaps = !isAsleep && abs(feel.tilt) < 0.3 && (isStill || Int(time * 11) % 2 == 0)
        case .cheer: pose.flaps = feel.liftSpeed > 0
        case .walk, .push: pose.legs = Int(steps / 0.2) % 2 == 0 ? .stand : .step
        }
        return pose
    }

    /// Nil as long as it can be shown with one of the normal pictures.
    public var tipping: Tipping? {
        guard abs(feel.tilt) > 0.012 || abs(feel.headTilt) > 0.012 || feel.kick > 0.05 else { return nil }
        return Tipping(tilt: feel.tilt, headTilt: feel.headTilt, kick: feel.kick, phase: feel.phase, tuck: feel.tuck)
    }

    /// Stroked while lying on its back.
    var isTickled: Bool { time - touch.lastStroke < 0.35 }

    /// Fast asleep on its back.
    var liesStill: Bool {
        guard case .tipped(let since) = state, Tipping.lying.contains(since) else { return false }
        return isAsleep && !isTickled && feel.joy == 0 && feel.isSettled
    }

    private var eyes: Pose.Eyes {
        if case .dizzy = state { return .dizzy(isStill ? 0 : Int(time * 13) % 8) }
        if yawn != nil { return .closed }
        if case .tipped = state, !isAsleep { return .happy }
        let smiles = feel.joy > 0.1 || time < smilesUntil
        if isAsleep { return smiles ? .happy : .closed }
        if feel.sleepiness > 0.28, !smiles { return .half }
        if case .cheer = state { return .happy }
        if smiles || touch.isPressed || time - touch.lastClick < 0.6 { return .happy }
        return time >= blinkBegan && time < blinkBegan + 0.12 ? .closed : .open
    }
}
