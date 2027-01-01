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

    /// Seconds since the world began. All deadlines are compared with it.
    var time: TimeInterval = 0
    var smilesUntil: TimeInterval = 0
    var yawnBegan = -TimeInterval.infinity
    var blinkBegan: TimeInterval = 2
    var bed = Bed()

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

    public var pose: Pose {
        var pose = Pose(eyes: eyes, yawns: yawn != nil)
        let hidden = Int((feel.tuck * CGFloat(Pose.feet(kind))).rounded())
        switch state {
        case .rest: pose.legs = hidden == 0 ? .stand : .tucked(hidden)
        case .fall, .held, .hop: pose.flaps = !isAsleep
        case .cheer: pose.flaps = feel.liftSpeed > 0
        case .walk, .push: pose.legs = Int(steps / 0.2) % 2 == 0 ? .stand : .step
        }
        return pose
    }

    private var eyes: Pose.Eyes {
        if yawn != nil { return .closed }
        if isAsleep { return .closed }
        if feel.sleepiness > 0.28 { return .half }
        if case .cheer = state { return .happy }
        if time < smilesUntil { return .happy }
        return time >= blinkBegan && time < blinkBegan + 0.12 ? .closed : .open
    }
}
