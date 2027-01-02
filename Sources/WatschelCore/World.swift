#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

public struct Bread: Identifiable, Sendable {
    public let id: Int
    public internal(set) var body: Body
    var age: CGFloat = 0
}

public enum Event: Equatable, Sendable {
    /// - Parameter pitch: 1 is normal, higher is brighter.
    case quack(Kind, pitch: Double = 1)
    /// A quack nobody asked for.
    case chatter(Kind)
    case munch
    /// Snow flies up.
    case puff(CGPoint, amount: Int = 14)
    /// A flake lands there in `Snow.flight` seconds.
    case flake(CGPoint)
    case confetti(CGPoint)
    case heart(CGPoint)
    /// A big one with many small ones around it.
    case bigHeart(CGPoint)
    case dust(CGPoint)
    case snore(CGPoint)
    /// An exclamation mark.
    case startled(CGPoint)
}

/// The whole duck family. Knows nothing about AppKit: time and platforms go in, positions and events come out.
public struct World: Sendable {
    public internal(set) var ducks: [Duck] = []
    public private(set) var bread: [Bread] = []
    /// Comes from the clock only. Who was woken or sent to bed by day is known by each duck.
    public var isNight = false { didSet { if isNight != oldValue { nightChanged() } } }
    /// For people who asked macOS for less motion.
    public var reducesMotion = false
    public var mood = Mood.awake
    /// What is celebrated right now.
    public var occasion: Occasion? { didSet { if occasion != oldValue { treat = nil } } }
    /// Cake or flowers for the occasion.
    public internal(set) var treat: Treat?
    /// Whether there is snow to play with. Only as long as `grounds` are known it also lies there.
    public var hasSnow = false {
        didSet {
            guard !hasSnow else { return }
            if snowman != nil { crumble() }
            snowballs = []
            balls = []
            heldBall = nil
            heap = SnowHeap()
            hoveredBall = nil
            snow = Snow()
            wantsSnowman = false
        }
    }
    /// Everything snow can lie on, at the top edge of its frame.
    public var grounds: [WindowInfo] = []
    /// How fast it gets deeper, see `Snow`.
    public var snowRate: CGFloat = 1
    public internal(set) var snow = Snow()
    /// What the ducks are building right now.
    public internal(set) var snowman: Snowman?
    public internal(set) var snowballs: [Snowball] = []
    public internal(set) var balls: [RolledBall] = []
    var heldBall: Int?
    /// The one below the mouse.
    public internal(set) var hoveredBall: Int?
    var heap = SnowHeap()
    /// To notice a double click.
    var lastBallClick: (id: Int, time: TimeInterval)?
    /// From the held ball to the mouse.
    var grip = CGPoint.zero
    var grabbedAt = CGPoint.zero
    /// Parts of the screen where nothing is shown right now.
    public var hiddenAreas: [CGRect] = []
    var wantsSnowman = false
    /// Seconds until they build one by themselves.
    var snowmanPause: CGFloat = 300

    /// Nothing moves by itself right now, so looking less often is enough.
    public var isCalm: Bool {
        bread.isEmpty && snowballs.isEmpty && snowman == nil && ballsAreCalm
            && ducks.allSatisfy { duck in
                if case .rest = duck.state {} else if !duck.liesStill { return false }
                let feel = duck.feel
                return feel.isSettled && !duck.isTouched && [0, 1].contains(feel.sleepiness) && feel.tuck == 1 && duck.yawn == nil
                    && duck.snow == 0
            }
    }
    /// Somebody is touched or still swings, which needs the smoothest pictures.
    public var isLively: Bool {
        !ballsAreCalm || heap.isMoving || ducks.contains { duck in
            switch duck.state {
            case .held, .dizzy: return true
            case .tipped: return !duck.liesStill
            default: return duck.touch.isPressed || duck.feel.joy > 0 || !duck.feel.isSettled
            }
        }
    }
    /// 1 is the normal size.
    public var scale: CGFloat = 1 { didSet { snowman?.resize(by: scale / oldValue) } }

    var platforms: [Platform] = []
    var random: SeededRandom
    private var nextID = 0
    var events: [Event] = []

    private static let breadLifetime: CGFloat = 30
    private static let maxBread = 6

    public init(seed: UInt64 = .random(in: 0...(.max))) {
        random = SeededRandom(state: seed)
    }

    // MARK: Actions

    /// Mama is always there, chicks come and go.
    public mutating func setChicks(_ count: Int) {
        while ducks.count > count + 1 { ducks.removeLast() }
        while ducks.count < count + 1 {
            let start = ducks.first?.body
            var duck = Duck(
                id: newID(), kind: ducks.isEmpty ? .mama : .chick,
                body: Body(x: start?.x ?? 0, y: (start?.y ?? 0) + 40 * scale))
            duck.time = ducks.first?.time ?? 0
            ducks.append(duck)
        }
    }

    /// Lovely, also for somebody who sleeps.
    public mutating func pet(_ id: Int) {
        guard let i = index(id) else { return }
        smile(i, 1.5)
        events.append(.heart(head(i)))
        if ducks[i].feel.sleepiness < 0.3 { events.append(.quack(ducks[i].kind)) }
    }

    mutating func smile(_ i: Int, _ seconds: TimeInterval) { ducks[i].smilesUntil = ducks[i].time + seconds }

    public mutating func setStays(_ id: Int, _ stays: Bool) {
        guard let i = index(id) else { return }
        ducks[i].stays = stays
        if stays, case .walk = ducks[i].state { set(i, .rest, 2) }
    }

    /// Lets a duck float down from somewhere.
    public mutating func put(_ id: Int, at place: CGPoint) {
        guard let i = index(id) else { return }
        ducks[i].body = Body(x: place.x, y: place.y)
        ducks[i].state = .fall
    }

    /// Moves a duck with the mouse. `x`, `y` is where its feet are.
    public mutating func hold(_ id: Int, x: CGFloat, y: CGFloat) {
        guard let i = index(id) else { return }
        if case .held = ducks[i].state {
            // The feet stay behind.
            let way = (x - ducks[i].body.x) / (ducks[i].pixel * scale)
            ducks[i].feel.swingSpeed -= min(max(way, -5), 5) * 3.4
        } else {
            ducks[i].feel.squashSpeed += 3.5
            ducks[i].touch = Touch()
            if case .tipped = ducks[i].state { ducks[i].feel.joy = max(ducks[i].feel.joy, 0.6) }
        }
        ducks[i].state = .held
        ducks[i].onBack = false
        ducks[i].feel.lift = 0
        ducks[i].feel.liftSpeed = 0
        ducks[i].body.letGo()
        ducks[i].body.x = x
        ducks[i].body.y = y
    }

    public mutating func drop(_ id: Int) {
        guard let i = index(id), case .held = ducks[i].state else { return }
        ducks[i].state = .fall
        if ducks[i].feel.sleepiness < 0.3 { stayUp(i) }
        // Let go in front of a window: back up to its edge, if that is not too far.
        let body = ducks[i].body
        let edge = platforms
            .filter { $0.id > 0 && $0.contains(body.x) && $0.y > body.y && $0.y - body.y < 250 }
            .min { $0.y < $1.y }
        if let edge { return hop(i, to: edge, x: body.x) }
        ducks[i].body.droppedFrom = body.y
    }

    /// Drops bread around one duck, by default mama.
    public mutating func feed(_ id: Int? = nil, pieces: Int = 3) {
        guard let duck = id.flatMap(index).map({ ducks[$0] }) ?? ducks.first else { return }
        wake()
        let platform = platforms.first { $0.id == duck.body.platformID && $0.contains(duck.body.x) }
        for piece in 0..<pieces where bread.count < Self.maxBread {
            // A duck that stays where it is cannot walk to its bread.
            let isInReach = duck.stays && piece == 0
            var x = duck.body.x + (isInReach ? 0 : .random(in: -120...120, using: &random) * scale)
            if let platform { x = min(max(x, platform.minX), platform.maxX) }
            bread.append(Bread(id: newID(), body: Body(x: x, y: duck.body.y + 90 * scale)))
        }
    }

    /// Mama hops to the middle of a screen floor and the chicks follow.
    public mutating func call(toFloor id: Int) {
        wake()
        guard !ducks.isEmpty, let floor = platforms.first(where: { $0.id == id }) else { return }
        for i in ducks.indices { ducks[i].stays = false }
        if case .held = ducks[0].state { return }
        hop(0, to: floor, x: (floor.minX + floor.maxX) / 2)
        events.append(.quack(.mama))
    }

    // MARK: Time

    public mutating func tick(_ elapsed: TimeInterval, platforms: [Platform]) -> [Event] {
        // After the Mac wakes up, elapsed can be hours. Deadlines pass meanwhile, but nobody jumps.
        let elapsed = max(elapsed, 0)
        let dt = CGFloat(min(elapsed, 0.1))
        self.platforms = platforms

        for i in bread.indices {
            bread[i].age += elapsed
            if bread[i].body.ride(platforms) == nil { bread[i].body.fall(dt, platforms, maxSpeed: 500) }
        }
        bread.removeAll { $0.age > Self.breadLifetime }

        snowFalls(elapsed)
        build(dt, elapsed)
        moveBalls(dt, elapsed)
        for i in ducks.indices {
            ducks[i].time += elapsed
            enjoy(i, elapsed)
            getSleepy(i, elapsed)
            shakeOff(i, dt)
            move(i, dt, elapsed)
            settle(i, dt)
        }
        moveTreat(dt, elapsed)
        moveSnowballs(dt)
        tread()
        snow.settle()

        defer { events = [] }
        return events
    }

    /// Nothing else is going on, so the duck may follow, eat, build or cheer.
    func isFree(_ i: Int) -> Bool {
        let duck = ducks[i]
        guard duck.feel.sleepiness <= 0.5, !duck.isTouched else { return false }
        switch duck.state {
        case .rest, .walk, .cheer, .push: return true
        case .held, .hop, .fall, .dizzy, .tipped: return false
        }
    }

    private mutating func move(_ i: Int, _ dt: CGFloat, _ elapsed: TimeInterval) {
        switch ducks[i].state {
        case .held:
            return
        case .hop(let from, let id, let x):
            if ducks[i].onBack, !isCarrying { return getOff(i) }
            fly(i, dt, from: from, to: id, x: x)
            return
        case .fall:
            let isDropped = ducks[i].body.droppedFrom != nil
            ducks[i].body.fall(
                dt, platforms, maxSpeed: (isDropped ? 1400 : 170) * scale,
                gravity: isDropped ? Feel.gravity * ducks[i].pixel * scale : 900)
            if ducks[i].body.platformID != nil { land(i) }
            return
        case .rest, .walk, .cheer, .push, .dizzy, .tipped:
            break
        }

        guard let platform = ducks[i].body.ride(platforms) else {
            ducks[i].onBack = false
            ducks[i].state = .fall
            return
        }
        ducks[i].timer -= elapsed
        if ducks[i].onBack, !sitOnMama(i, platform) { return }

        switch ducks[i].state {
        case .dizzy:
            if ducks[i].timer <= 0 { set(i, .rest, 1) }
            return
        case .tipped(let since):
            return lie(i, since, dt)
        case .cheer where ducks[i].timer > 0 && !reducesMotion && !ducks[i].touch.isPressed && ducks[i].feel.joy <= 0.1:
            if ducks[i].feel.lift == 0 { ducks[i].feel.liftSpeed = 31 }
            return
        case .push:
            return
        default:
            break
        }
        guard isFree(i) else {
            if case .walk = ducks[i].state { set(i, .rest, 1) }
            return missMama(i, platform, elapsed)
        }
        if ducks[i].time < ducks[i].smilesUntil || ducks[i].yawn != nil {
            if case .walk = ducks[i].state { set(i, .rest, 1) }
            return
        }
        if snowman?.builder == ducks[i].id { return step(i, dt, platform) }
        if eatOrChaseBread(i, platform) { return step(i, dt, platform) }
        if i > 0, followMama(i, platform) { return step(i, dt, platform) }
        if ducks[i].bed.isIn { return set(i, .rest, 0) }
        if case .walk = ducks[i].state { return step(i, dt, platform) }
        if ducks[i].timer <= 0 { decide(i, platform) }
    }

    private static let startlingHeight: CGFloat = 250

    private mutating func land(_ i: Int) {
        let pixel = ducks[i].pixel * scale
        ducks[i].feel.squashSpeed -= 4
        set(i, .rest, .random(in: 0.5...1.5, using: &random))
        guard let start = ducks[i].body.droppedFrom else { return }
        ducks[i].body.droppedFrom = nil
        let height = start - ducks[i].body.y
        if height > 6 * pixel { events.append(.dust(ducks[i].body.feet)) }
        if height > Self.startlingHeight, ducks[i].feel.sleepiness > 0.3 { startle(i) }
    }

    /// Everything about the looks that goes on in every state.
    private mutating func settle(_ i: Int, _ dt: CGFloat) {
        let duck = ducks[i]
        if duck.time > duck.blinkBegan + 0.12 { ducks[i].blinkBegan = duck.time + .random(in: 2...5, using: &random) }

        var sits = false
        switch duck.state {
        case .rest: sits = duck.feel.lift == 0 && (duck.feel.sleepiness > 0.5 || !duck.isTouched)
        case .dizzy: sits = duck.feel.lift == 0
        case .tipped: sits = duck.feel.sleepiness > 0.5
        default: break
        }
        ducks[i].feel.tuck = min(max(duck.feel.tuck + (sits ? 8 : -8) * dt, 0), 1)

        ducks[i].isStill = reducesMotion
        guard !reducesMotion else { return ducks[i].feel.freeze() }
        var goal = Feel.Goal()
        if case .tipped(let since) = duck.state { setTipping(&goal, duck, since) }
        if case .held = duck.state {
            goal.squash = 1.09
            goal.kick = duck.isAsleep ? 0 : 0.8
            goal.tiltDamping = 15
        } else if duck.touch.isPressed {
            goal.squash = 0.6
        } else if case .dizzy = duck.state {
            goal.squash = 0.9
        } else if case .tipped = duck.state {
            // Only as round as it is.
        } else if duck.isStroked {
            goal.squash = 0.95 - 0.12 * duck.feel.joy
        }
        if duck.isAsleep { goal.swingDamping = 3.5 }
        if let yawn = duck.yawn, !duck.touch.isPressed { goal.squash += 0.09 * sin(yawn * .pi) }
        let z = duck.feel.sleepiness
        let nods = duck.bed.isIn && z > 0.25 && z < 0.75
        goal.lean = (duck.facesLeft ? -1 : 1) * (1.3 * z + (nods ? max(0, sin(z * 26)) * 1.5 : 0))
        goal.lean *= 1 - min(max(duck.feel.tilt, 0), 1)
        if case .dizzy = duck.state { goal.lean = sin(duck.time * 6) * 2.4 }
        _ = ducks[i].feel.step(dt, to: goal)
    }

    /// Where hearts and dreams come from.
    func head(_ i: Int) -> CGPoint {
        let duck = ducks[i]
        let pixel = duck.pixel * scale
        let side = Sprites.headOffset(duck.kind)
        let height: CGFloat = duck.kind == .mama ? 17 : 12
        return CGPoint(
            x: duck.body.x + ((duck.facesLeft ? -side : side) * (1 - 2 * min(max(duck.feel.tilt, 0), 1)) + duck.feel.lean) * pixel,
            // Not in the face of somebody who is squashed right now.
            y: duck.body.y + (duck.feel.lift + height * max(duck.feel.squash, 1)) * pixel)
    }

    private mutating func step(_ i: Int, _ dt: CGFloat, _ platform: Platform) {
        guard case .walk(let target, let hurry) = ducks[i].state else { return }
        let x = ducks[i].body.x
        let goal = min(max(target, platform.minX), platform.maxX)
        // The further behind, the faster.
        let speed = hurry ? min(max(abs(goal - x), 90 * scale), 240 * scale) : 35 * scale
        // Slower with half closed eyes.
        let distance = speed * dt * (1 - ducks[i].feel.sleepiness)
        ducks[i].steps += hurry ? dt * min(speed / (45 * scale), 4) : dt
        if goal != x { ducks[i].facesLeft = goal < x }
        if abs(goal - x) <= distance {
            ducks[i].body.land(on: platform, x: goal)
            set(i, .rest, .random(in: 2...7, using: &random))
        } else {
            ducks[i].body.land(on: platform, x: x + (goal < x ? -distance : distance))
        }
    }

    /// What a duck does when it gets bored.
    private mutating func decide(_ i: Int, _ platform: Platform) {
        let duck = ducks[i]
        if mood != .awake, Int.random(in: 0..<3, using: &random) == 0 {
            ducks[i].yawnBegan = duck.time
            return set(i, .rest, 1.4)
        }
        if Int.random(in: 0..<8, using: &random) == 0 { events.append(.chatter(duck.kind)) }

        let staysHere = duck.stays || duck.kind == .chick || mood == .cuddly || watchesSnowman
        let roll = staysHere ? 9 : Int.random(in: 0..<10, using: &random)
        if roll == 0, let other = platforms.filter({ $0.id != platform.id }).randomElement(using: &random) {
            hop(i, to: other, x: .random(in: other.minX...other.maxX, using: &random))
        } else if roll < 7 {
            let x = duck.body.x + .random(in: -250...250, using: &random) * scale
            set(i, .walk(to: x, hurry: false), 0)
        } else {
            set(i, .rest, .random(in: 2...7, using: &random))
        }
    }

    private mutating func eatOrChaseBread(_ i: Int, _ platform: Platform) -> Bool {
        let x = ducks[i].body.x
        let near = bread.indices
            .filter { bread[$0].body.platformID == platform.id && platform.contains(bread[$0].body.x) }
            .min { abs(bread[$0].body.x - x) < abs(bread[$1].body.x - x) }
        guard let near else { return false }
        let goal = bread[near].body.x
        if abs(goal - x) < 20 * scale {
            bread.remove(at: near)
            set(i, .rest, 1.2)
            smile(i, 1.2)
            events.append(.munch)
            return true
        }
        if ducks[i].stays { return false }
        ducks[i].state = .walk(to: goal, hurry: true)
        return true
    }

    /// Where a chick belongs, nil if it may be anywhere.
    private func place(_ i: Int) -> (platform: Platform, x: CGFloat, gap: CGFloat)? {
        let mama = ducks[0]
        guard !ducks[i].stays, !ducks[i].onBack, let mamaPlatform = mama.body.platformID,
            let target = platforms.first(where: { $0.id == mamaPlatform && $0.contains(mama.body.x) })
        else { return nil }
        if mood == .cuddly { return (target, cuddlePlace(i, on: target), 0) }

        // Behind mama, or in front of her if there is no room. Closer together on short edges.
        let count = CGFloat(ducks.count - 1)
        let left = mama.body.x - target.minX
        let right = target.maxX - mama.body.x
        var gap = (ducks[i].bed.isIn ? 30 : 38) * scale
        let needed = gap * count + 16 * scale
        let behind = mama.facesLeft ? right : left
        let onRight = behind >= needed ? mama.facesLeft : right > left
        gap = min(gap, max((onRight ? right : left) - 16 * scale, 0) / count)
        return (target, mama.body.x + (onRight ? 1 : -1) * (gap * CGFloat(i) + 16 * scale), gap)
    }

    /// Too far from its place to go on sleeping.
    func isAway(_ i: Int, _ platform: Platform) -> Bool {
        guard let place = place(i) else { return false }
        return place.platform != platform || climbs(i) && canClimb
            || abs(min(max(place.x, platform.minX), platform.maxX) - ducks[i].body.x) > 15 * scale
    }

    /// Chicks line up behind mama. Returns false once a chick is in its place.
    private mutating func followMama(_ i: Int, _ platform: Platform) -> Bool {
        guard let (target, x, gap) = place(i) else { return false }
        // Everybody watches the snowman grow from where they are.
        if target == platform, watchesSnowman { return false }
        if mood == .cuddly { return cuddle(i, platform, at: x, on: target) }
        if target != platform {
            run(i, from: platform, to: target, x: x)
            return true
        }

        let goal = min(max(x, platform.minX), platform.maxX)
        let distance = abs(goal - ducks[i].body.x)
        if case .walk = ducks[i].state {
            ducks[i].state = .walk(to: goal, hurry: distance > gap)
            return true
        }
        guard distance > gap * 0.25 else { return false }
        ducks[i].state = .walk(to: goal, hurry: distance > gap)
        return true
    }

    // MARK: Hopping

    /// Runs as close as possible to a place on another platform, and only hops the rest.
    mutating func run(_ i: Int, from platform: Platform, to target: Platform, x: CGFloat) {
        let landing = min(max(x, target.minX), target.maxX)
        let start = min(max(landing, platform.minX), platform.maxX)
        if abs(start - ducks[i].body.x) <= 12 * scale {
            hop(i, to: target, x: start)
        } else {
            ducks[i].state = .walk(to: start, hurry: true)
        }
    }

    mutating func hop(_ i: Int, to platform: Platform, x: CGFloat) {
        ducks[i].onBack = false
        let from = CGPoint(x: ducks[i].body.x, y: ducks[i].body.y)
        let goal = min(max(x, platform.minX), platform.maxX)
        ducks[i].facesLeft = goal < from.x
        ducks[i].body.letGo()
        ducks[i].body.droppedFrom = nil
        // Relative to the window, so the duck still lands on it if it moves meanwhile.
        set(i, .hop(from: from, platform: platform.id, x: goal - platform.originX), 0)
    }

    private mutating func fly(_ i: Int, _ dt: CGFloat, from: CGPoint, to id: Int, x: CGFloat) {
        guard let target = platforms.first(where: { $0.id == id && $0.contains($0.originX + x) }) else {
            ducks[i].state = .fall
            ducks[i].onBack = false
            return
        }
        ducks[i].timer += dt / 0.9
        let goal = target.y + (ducks[i].onBack ? Self.back.height * scale : 0)
        let arc: CGFloat = ducks[i].onBack ? 25 : 60
        let t = ducks[i].timer
        if t >= 1 {
            ducks[i].body.land(on: target, x: target.originX + x)
            ducks[i].body.y = goal
            ducks[i].feel.squashSpeed -= 3
            set(i, .rest, .random(in: 1...3, using: &random))
        } else {
            ducks[i].body.x = from.x + (target.originX + x - from.x) * t
            ducks[i].body.y = from.y + (goal - from.y) * t + 4 * arc * scale * t * (1 - t)
        }
    }

    // MARK: Helpers

    mutating func set(_ i: Int, _ state: Duck.State, _ timer: CGFloat) {
        ducks[i].state = state
        ducks[i].timer = timer
    }

    func index(_ id: Int) -> Int? { ducks.firstIndex { $0.id == id } }

    mutating func newID() -> Int {
        nextID += 1
        return nextID
    }
}

/// SplitMix64. Only needed so tests can repeat the same run.
struct SeededRandom: RandomNumberGenerator, Sendable {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
