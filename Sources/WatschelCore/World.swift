#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

public struct Duck: Identifiable, Sendable {
    enum State: Sendable {
        case rest, sleep, happy, fall, held
        case walk(to: CGFloat, hurry: Bool)
        case hop(from: CGPoint, platform: Int, x: CGFloat)
    }

    public let id: Int
    public let kind: Kind
    public internal(set) var body: Body
    public internal(set) var facesLeft = false
    /// "Hierbleiben": no walking or hopping.
    public internal(set) var stays = false
    var state = State.fall
    /// Seconds left in the current state, or progress of a hop.
    var timer: CGFloat = 0
    var steps: CGFloat = 0

    public var pose: Pose {
        switch state {
        case .rest: .sit
        case .sleep: .sleep
        case .happy: .happy
        case .fall, .held, .hop: .flap
        case .walk: Int(steps / 0.2) % 2 == 0 ? .stand : .step
        }
    }
}

public struct Bread: Identifiable, Sendable {
    public let id: Int
    public internal(set) var body: Body
    var age: CGFloat = 0
}

public enum Event: Equatable, Sendable {
    case quack(Kind)
    /// A quack nobody asked for.
    case chatter(Kind)
    case munch
}

/// The whole duck family. Knows nothing about AppKit: time and platforms go in, positions and events come out.
public struct World: Sendable {
    public private(set) var ducks: [Duck] = []
    public private(set) var bread: [Bread] = []
    public var sleeping = false {
        didSet {
            guard !sleeping else { return }
            // Also ends single naps.
            for i in ducks.indices {
                if case .sleep = ducks[i].state { set(i, .rest, 0) }
            }
        }
    }
    /// Nothing moves by itself right now, so looking less often is enough.
    public var isCalm: Bool {
        bread.isEmpty
            && ducks.allSatisfy {
                switch $0.state {
                case .rest, .sleep, .happy: true
                case .walk, .hop, .fall, .held: false
                }
            }
    }
    /// 1 is the normal size.
    public var scale: CGFloat = 1

    private var platforms: [Platform] = []
    private var random: SeededRandom
    private var nextID = 0
    private var events: [Event] = []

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
            ducks.append(
                Duck(
                    id: newID(), kind: ducks.isEmpty ? .mama : .chick,
                    body: Body(x: start?.x ?? 0, y: (start?.y ?? 0) + 40 * scale)))
        }
    }

    /// - Parameter quietly: no quack and no waking up, for when the mouse just passes by.
    public mutating func pet(_ id: Int, quietly: Bool = false) {
        guard let i = index(id) else { return }
        switch ducks[i].state {
        case .sleep where quietly:
            break
        case .rest, .sleep, .walk, .happy:
            set(i, .happy, 1.5)
            if !quietly { events.append(.quack(ducks[i].kind)) }
        case .fall, .held, .hop:
            break
        }
    }

    public mutating func nap(_ id: Int) {
        guard let i = index(id), ducks[i].body.platformID != nil else { return }
        set(i, .sleep, 120)
    }

    public mutating func setStays(_ id: Int, _ stays: Bool) {
        guard let i = index(id) else { return }
        ducks[i].stays = stays
        if stays, case .walk = ducks[i].state { set(i, .rest, 2) }
    }

    /// Moves a duck with the mouse. `x`, `y` is where its feet are.
    public mutating func hold(_ id: Int, x: CGFloat, y: CGFloat) {
        guard let i = index(id) else { return }
        ducks[i].state = .held
        ducks[i].body.letGo()
        ducks[i].body.x = x
        ducks[i].body.y = y
    }

    public mutating func drop(_ id: Int) {
        guard let i = index(id), case .held = ducks[i].state else { return }
        ducks[i].state = .fall
        // Let go in front of a window: back up to its edge, if that is not too far.
        let body = ducks[i].body
        let edge = platforms
            .filter { $0.id > 0 && $0.contains(body.x) && $0.y > body.y && $0.y - body.y < 250 }
            .min { $0.y < $1.y }
        if let edge { hop(i, to: edge, x: body.x) }
    }

    /// Drops bread around one duck, by default mama.
    public mutating func feed(_ id: Int? = nil, pieces: Int = 3) {
        guard let duck = id.flatMap(index).map({ ducks[$0] }) ?? ducks.first else { return }
        sleeping = false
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
        sleeping = false
        guard !ducks.isEmpty, let floor = platforms.first(where: { $0.id == id }) else { return }
        for i in ducks.indices { ducks[i].stays = false }
        if case .held = ducks[0].state { return }
        hop(0, to: floor, x: (floor.minX + floor.maxX) / 2)
        events.append(.quack(.mama))
    }

    // MARK: Time

    public mutating func tick(_ elapsed: TimeInterval, platforms: [Platform]) -> [Event] {
        // After the Mac wakes up, elapsed can be hours.
        let dt = CGFloat(min(max(elapsed, 0), 0.1))
        self.platforms = platforms

        for i in bread.indices {
            bread[i].age += dt
            if bread[i].body.ride(platforms) == nil { bread[i].body.fall(dt, platforms, maxSpeed: 500) }
        }
        bread.removeAll { $0.age > Self.breadLifetime }

        for i in ducks.indices { move(i, dt) }

        defer { events = [] }
        return events
    }

    private mutating func move(_ i: Int, _ dt: CGFloat) {
        switch ducks[i].state {
        case .held:
            return
        case .hop(let from, let id, let x):
            fly(i, dt, from: from, to: id, x: x)
            return
        case .fall:
            ducks[i].body.fall(dt, platforms, maxSpeed: 170 * scale)
            if ducks[i].body.platformID != nil { set(i, .rest, .random(in: 0.5...1.5, using: &random)) }
            return
        case .rest, .sleep, .happy, .walk:
            break
        }

        guard let platform = ducks[i].body.ride(platforms) else {
            ducks[i].state = .fall
            return
        }
        ducks[i].timer -= dt

        if case .happy = ducks[i].state, ducks[i].timer > 0 { return }
        if case .sleep = ducks[i].state, ducks[i].timer > 0 { return }
        if eatOrChaseBread(i, platform) { return step(i, dt, platform) }
        if i > 0, followMama(i, platform) { return step(i, dt, platform) }
        if sleeping {
            set(i, .sleep, 0)
            return
        }
        if case .walk = ducks[i].state { return step(i, dt, platform) }
        if ducks[i].timer <= 0 { decide(i, platform) }
    }

    private mutating func step(_ i: Int, _ dt: CGFloat, _ platform: Platform) {
        guard case .walk(let target, let hurry) = ducks[i].state else { return }
        let x = ducks[i].body.x
        let goal = min(max(target, platform.minX), platform.maxX)
        let distance = (hurry ? 90 : 35) * scale * dt
        ducks[i].steps += hurry ? dt * 2 : dt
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
        if Int.random(in: 0..<8, using: &random) == 0 { events.append(.chatter(duck.kind)) }

        let roll = duck.stays || duck.kind == .chick ? 9 : Int.random(in: 0..<10, using: &random)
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
            set(i, .happy, 1.2)
            events.append(.munch)
            return true
        }
        if ducks[i].stays { return false }
        ducks[i].state = .walk(to: goal, hurry: true)
        return true
    }

    /// Chicks line up behind mama. Returns false once a chick is in its place.
    private mutating func followMama(_ i: Int, _ platform: Platform) -> Bool {
        let mama = ducks[0]
        guard !ducks[i].stays, let mamaPlatform = mama.body.platformID else { return false }
        guard let target = platforms.first(where: { $0.id == mamaPlatform && $0.contains(mama.body.x) })
        else { return false }

        // Behind mama, or in front of her if there is no room. Closer together on short edges.
        let count = CGFloat(ducks.count - 1)
        let left = mama.body.x - target.minX
        let right = target.maxX - mama.body.x
        var gap = (sleeping ? 30 : 38) * scale
        let needed = gap * count + 16 * scale
        let behind = mama.facesLeft ? right : left
        let onRight = behind >= needed ? mama.facesLeft : right > left
        gap = min(gap, max((onRight ? right : left) - 16 * scale, 0) / count)
        let place = mama.body.x + (onRight ? 1 : -1) * (gap * CGFloat(i) + 16 * scale)

        if target != platform {
            guard ducks[i].timer <= 0 else { return false }
            hop(i, to: target, x: place)
            return true
        }

        let goal = min(max(place, platform.minX), platform.maxX)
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

    private mutating func hop(_ i: Int, to platform: Platform, x: CGFloat) {
        let from = CGPoint(x: ducks[i].body.x, y: ducks[i].body.y)
        let goal = min(max(x, platform.minX), platform.maxX)
        ducks[i].facesLeft = goal < from.x
        ducks[i].body.letGo()
        // Relative to the window, so the duck still lands on it if it moves meanwhile.
        set(i, .hop(from: from, platform: platform.id, x: goal - platform.originX), 0)
    }

    private mutating func fly(_ i: Int, _ dt: CGFloat, from: CGPoint, to id: Int, x: CGFloat) {
        guard let target = platforms.first(where: { $0.id == id && $0.contains($0.originX + x) }) else {
            ducks[i].state = .fall
            return
        }
        ducks[i].timer += dt / 0.9
        let t = ducks[i].timer
        if t >= 1 {
            ducks[i].body.land(on: target, x: target.originX + x)
            set(i, .rest, .random(in: 1...3, using: &random))
        } else {
            ducks[i].body.x = from.x + (target.originX + x - from.x) * t
            ducks[i].body.y = from.y + (target.y - from.y) * t + 4 * 60 * scale * t * (1 - t)
        }
    }

    // MARK: Helpers

    private mutating func set(_ i: Int, _ state: Duck.State, _ timer: CGFloat) {
        ducks[i].state = state
        ducks[i].timer = timer
    }

    private func index(_ id: Int) -> Int? { ducks.firstIndex { $0.id == id } }

    private mutating func newID() -> Int {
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
