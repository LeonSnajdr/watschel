#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

/// Cake or flowers. Stays where it is until its window is gone.
public struct Treat: Identifiable, Sendable {
    public let id: Int
    public let occasion: Occasion
    public internal(set) var body: Body
    /// Seconds until the candle burns again.
    var pause: CGFloat = 0
    public var isLit: Bool { pause <= 0 }
}

/// Built by the ducks from three balls, which are rolled here one after the other. A finished one is a stack of
/// `RolledBall`s.
public struct Snowman: Identifiable, Sendable {
    public struct Ball: Identifiable, Sendable {
        public let id: Int
        /// From the middle of the snowman.
        public internal(set) var offset: CGFloat
        /// In sprite pixels.
        public internal(set) var radius = 1
        /// Height above the ground.
        public internal(set) var lift: CGFloat = 0
        /// Part of the snowman, no longer rolled or lifted.
        var isPlaced = false
    }

    /// In sprite pixels, from the bottom up.
    static let radii = [5, 4, 3]
    /// How high a ball lies in the finished snowman, in sprite pixels. Each one sinks in by a pixel.
    static func lift(_ ball: Int) -> Int { radii[..<ball].reduce(0) { $0 + 2 * $1 } }

    public let id: Int
    public internal(set) var body: Body
    public internal(set) var balls: [Ball] = []

    /// The duck that rolls the next ball.
    var builder: Int?
    /// Where the next ball starts, from the middle.
    var start: CGFloat = 0
    /// Progress of putting a ball on top.
    var lifting: CGFloat?
    /// Seconds since the last ball.
    var age: CGFloat = 0

    mutating func resize(by factor: CGFloat) {
        start *= factor
        for i in balls.indices {
            balls[i].offset *= factor
            balls[i].lift *= factor
        }
    }
}

public struct Snowball: Identifiable, Sendable {
    public let id: Int
    public internal(set) var place: CGPoint
    let from: CGPoint
    let target: Int
    var progress: CGFloat = 0
}

// MARK: Celebrating

extension World {
    mutating func moveTreat(_ dt: CGFloat, _ elapsed: TimeInterval) {
        if treat != nil {
            treat!.pause -= elapsed
            if treat!.body.ride(platforms) == nil { treat!.body.fall(dt, platforms, maxSpeed: 500) }
        } else if let occasion, !sleeping, let mama = ducks.first, case .rest = mama.state,
            let platform = platforms.first(where: { $0.id == mama.body.platformID && $0.contains(mama.body.x) })
        {
            // In front of mama, chicks line up behind her.
            var x = mama.body.x + (mama.facesLeft ? -60 : 60) * scale
            if !platform.contains(x) { x = 2 * mama.body.x - x }
            var body = mama.body
            body.land(on: platform, x: x)
            treat = Treat(id: newID(), occasion: occasion, body: body)
        }
    }

    /// Blows out the candle.
    public mutating func celebrate() {
        guard let treat else { return }
        self.treat!.pause = 60
        events.append(.confetti(CGPoint(x: treat.body.x, y: treat.body.y + 36 * scale)))
        for i in ducks.indices where !sleeping { cheer(i, 2.4) }
        if !sleeping { events.append(.quack(.mama)) }
    }

    mutating func cheer(_ i: Int, _ seconds: CGFloat) {
        guard isFree(i) else { return }
        ducks[i].onBack || reducesMotion ? smile(i, seconds) : set(i, .cheer, seconds)
    }
}

// MARK: Snow

extension World {
    private static let roomForSnowman: CGFloat = 220
    /// In points, about four minutes of snow.
    private static let snowForSnowman: CGFloat = 4

    private func hasRoomForSnowman(_ platform: Platform) -> Bool {
        platform.width >= Self.roomForSnowman * scale
            && snow.depth(platform.id, from: platform.minX, to: platform.maxX) >= Self.snowForSnowman
    }

    /// Whether there is any place wide enough with enough snow.
    public var canBuildSnowman: Bool {
        guard hasSnow, !sleeping, mood != .cuddly, bread.isEmpty, snowman == nil,
            let mama = ducks.first, ducks.contains(where: { !$0.stays })
        else { return false }
        // Mama goes to another place if hers is too narrow, unless she has to stay.
        return platforms.contains {
            hasRoomForSnowman($0) && (!mama.stays || $0.id == mama.body.platformID && $0.contains(mama.body.x))
        }
    }

    public mutating func buildSnowman() {
        guard canBuildSnowman else { return }
        wantsSnowman = true
    }

    /// Falls apart when somebody disturbs the ducks.
    mutating func crumble() {
        if let snowman { events.append(.puff(CGPoint(x: snowman.body.x, y: snowman.body.y + 15 * scale))) }
        if let builder = snowman?.builder, let i = index(builder), case .push = ducks[i].state { set(i, .rest, 1) }
        snowman = nil
        snowmanPause = .random(in: 5400...9000, using: &random)
    }

    mutating func build(_ dt: CGFloat, _ elapsed: TimeInterval) {
        guard hasSnow else { return }
        guard snowman != nil else {
            if mood == .awake, !sleeping, occasion == nil { snowmanPause -= elapsed }
            if snowmanPause <= 0 { wantsSnowman = true }
            if sleeping || mood == .cuddly { wantsSnowman = false }
            if wantsSnowman { startSnowman() }
            return
        }
        guard let platform = snowman!.body.ride(platforms) else { return crumble() }
        // Waits for somebody who is played with.
        if let i = snowman!.builder.flatMap(index), ducks[i].body.platformID != nil {
            switch ducks[i].state {
            case .dizzy, .tipped: return
            default: if ducks[i].isTouched { return }
            }
        }
        snowman!.age += dt
        // Everything takes much less, unless somebody is in the way.
        guard !sleeping, mood != .cuddly, bread.isEmpty, snowman!.age < 40 else { return crumble() }

        if let progress = snowman!.lifting {
            lift(progress + dt / 0.7)
        } else if let builder = snowman!.builder {
            guard let i = index(builder), canBuild(i, platform)
            else { return crumble() }
            snowman!.balls.last?.isPlaced == false ? push(i, dt, platform) : goToStart(i, platform)
        } else {
            chooseBuilder(platform)
        }
    }

    private mutating func startSnowman() {
        guard !sleeping, mood != .cuddly, bread.isEmpty, heldBall == nil, let mama = ducks.first, case .rest = mama.state, isFree(0) else { return }
        let room = Self.roomForSnowman * scale
        guard let platform = platforms.first(where: { $0.id == mama.body.platformID && $0.contains(mama.body.x) }),
            hasRoomForSnowman(platform)
        else {
            if let other = platforms.filter(hasRoomForSnowman).max(by: { $0.width < $1.width }), !mama.stays {
                hop(0, to: other, x: (other.minX + other.maxX) / 2)
            } else {
                wantsSnowman = false
                snowmanPause = 600
            }
            return
        }
        wantsSnowman = false
        var body = mama.body
        // Not in front of another one, if possible.
        let places = stride(from: platform.minX + room / 2, through: platform.maxX - room / 2, by: 10 * scale)
            .filter { x in !balls.contains { $0.body.platformID == platform.id && abs($0.body.x - x) < 75 * scale } }
        let x = places.min { abs($0 - mama.body.x) < abs($1 - mama.body.x) } ?? mama.body.x
        body.land(on: platform, x: min(max(x, platform.minX + room / 2), platform.maxX - room / 2))
        snowman = Snowman(id: newID(), body: body)
    }

    /// Mama rolls the first ball, chicks the others from the opposite side.
    private mutating func chooseBuilder(_ platform: Platform) {
        let helpers = ducks.indices.filter { canBuild($0, platform) && isFree($0) }
        let number = snowman!.balls.count
        // Small chicks need a while from the other end of the screen, and somebody may be played with.
        let isSomebodyComing = ducks.contains { duck in
            if duck.isTouched { return !duck.stays }
            return switch duck.state {
            case .walk, .hop, .fall: !duck.stays && !helpers.contains { ducks[$0].id == duck.id }
            default: false
            }
        }
        let canWait = snowman!.age < (isSomebodyComing ? 30 : 6)
        guard !helpers.isEmpty else { return canWait ? () : crumble() }
        if helpers.count <= number, helpers.count < ducks.count, canWait { return }
        let i = helpers[number % helpers.count]
        let middle = snowman!.body.x
        let left = middle - platform.minX
        let right = platform.maxX - middle
        let mamaIsLeft = ducks[0].body.x <= middle
        let onLeft = number == 0 ? mamaIsLeft : !mamaIsLeft
        let room = (onLeft ? left : right) - halfWidth(i)
        // Another window may be in the way by now.
        guard room > 60 * scale else { return crumble() }
        snowman!.start = (onLeft ? -1 : 1) * min(room, 180 * scale)
        snowman!.builder = ducks[i].id
        snowman!.age = 0
    }

    /// The same window can have several edges, if another one is in front of it.
    private func canBuild(_ i: Int, _ platform: Platform) -> Bool {
        ducks[i].body.platformID == platform.id && platform.contains(ducks[i].body.x) && !ducks[i].stays
            && !ducks[i].bed.isIn
    }

    private func halfWidth(_ i: Int) -> CGFloat { (ducks[i].kind == .mama ? 26 : 15) * scale }

    private mutating func goToStart(_ i: Int, _ platform: Platform) {
        let side: CGFloat = snowman!.start < 0 ? -1 : 1
        let goal = min(
            max(snowman!.body.x + snowman!.start + side * (halfWidth(i) + pixel), platform.minX), platform.maxX)
        if abs(ducks[i].body.x - goal) < 1 {
            snowman!.balls.append(Snowman.Ball(id: newID(), offset: snowman!.start))
            ducks[i].steps = 0
            set(i, .push, 0)
        } else {
            ducks[i].state = .walk(to: goal, hurry: true)
        }
    }

    private mutating func push(_ i: Int, _ dt: CGFloat, _ platform: Platform) {
        let number = snowman!.balls.count - 1
        let side: CGFloat = snowman!.start < 0 ? -1 : 1
        let radius = Snowman.radii[number]
        // Balls for the top stop beside the first one.
        let end = number == 0 ? 0 : CGFloat(Snowman.radii[0] + radius) * pixel
        let way = abs(snowman!.start)
        let distance = max(abs(snowman!.balls[number].offset) - 32 * scale * dt, end)
        let progress = way > end ? (way - distance) / (way - end) : 1
        snowman!.balls[number].offset = side * distance
        snowman!.balls[number].radius = 1 + Int((CGFloat(radius - 1) * progress).rounded())

        set(i, .push, 0)
        ducks[i].steps += dt
        ducks[i].facesLeft = side > 0
        let behind = CGFloat(snowman!.balls[number].radius) * pixel + halfWidth(i)
        ducks[i].body.land(on: platform, x: snowman!.body.x + side * (distance + behind))

        guard distance <= end else { return }
        // One step back, so that nobody stands in front of it.
        set(i, .walk(to: ducks[i].body.x + side * (30 + 24 * CGFloat(number)) * scale, hurry: false), 0)
        snowman!.builder = nil
        snowman!.age = 0
        if number > 0 { snowman!.lifting = 0 } else { snowman!.balls[0].isPlaced = true }
    }

    /// Puts the last ball on top.
    private mutating func lift(_ progress: CGFloat) {
        let number = snowman!.balls.count - 1
        let t = min(progress, 1)
        let start = CGFloat(Snowman.radii[0] + Snowman.radii[number]) * pixel * (snowman!.start < 0 ? -1 : 1)
        snowman!.balls[number].offset = start * (1 - t)
        snowman!.balls[number].lift = CGFloat(Snowman.lift(number)) * pixel * t + 60 * scale * t * (1 - t)
        snowman!.lifting = t < 1 ? t : nil
        guard t >= 1 else { return }
        snowman!.balls[number].isPlaced = true
        snowman!.age = 0
        guard number == Snowman.radii.count - 1 else { return }
        snowmanPause = .random(in: 5400...9000, using: &random)
        handOver(snowman!)
        snowman = nil
    }

    /// Who can throw snowballs and be hit by them.
    private var players: [Int] {
        ducks.indices.filter { i in
            ducks[i].body.platformID != nil && isFree(i) && !hiddenAreas.contains { $0.contains(ducks[i].body.feet) }
        }
    }

    public func canThrow(_ id: Int) -> Bool {
        hasSnow && players.count > 1 && players.contains { ducks[$0].id == id }
    }

    /// - Parameter id: the duck that throws, nil for any.
    public mutating func throwSnowball(_ id: Int? = nil) {
        let players = players
        guard hasSnow, snowballs.count < 3,
            let i = players.filter({ id == nil || ducks[$0].id == id }).randomElement(using: &random),
            let target = players.filter({ $0 != i }).randomElement(using: &random)
        else { return }
        let from = CGPoint(x: ducks[i].body.x, y: ducks[i].body.y + 30 * scale)
        ducks[i].facesLeft = ducks[target].body.x < from.x
        if !reducesMotion { ducks[i].feel.leanSpeed += ducks[i].facesLeft ? -16 : 16 }
        snowballs.append(Snowball(id: newID(), place: from, from: from, target: ducks[target].id))
    }

    mutating func moveSnowballs(_ dt: CGFloat) {
        for ball in snowballs.indices {
            guard let i = index(snowballs[ball].target) else {
                snowballs[ball].progress = 1
                continue
            }
            snowballs[ball].progress += dt / 0.9
            let t = min(snowballs[ball].progress, 1)
            let from = snowballs[ball].from
            let goal = CGPoint(x: ducks[i].body.x, y: ducks[i].body.y + 25 * scale)
            snowballs[ball].place = CGPoint(
                x: from.x + (goal.x - from.x) * t, y: from.y + (goal.y - from.y) * t + 4 * 70 * scale * t * (1 - t))
            if t >= 1 {
                events.append(.puff(goal))
                hit(i, radius: 1, fromLeft: goal.x > from.x, byUser: false)
            }
        }
        snowballs.removeAll { $0.progress >= 1 }
    }
}
