#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

/// A ball that can be rolled, carried, thrown and stacked. Radii and speeds are in sprite pixels, so they fit ducks of
/// any size.
public struct RolledBall: Identifiable, Sendable {
    static let maxArea: CGFloat = .pi * 36
    /// Smaller ones cannot be stacked.
    static let stackable: CGFloat = 2.2
    /// Smaller ones burst when they hit something hard.
    static let sturdy: CGFloat = 2.7
    /// A new one can be stacked at once.
    static let newArea: CGFloat = 21
    /// Around it the mouse still gets it.
    public static let room: CGFloat = 3

    public let id: Int
    /// The lowest point.
    var body: Body
    var area: CGFloat { didSet { radius = (area / .pi).squareRoot() } }
    private(set) var radius: CGFloat
    var speed = CGPoint.zero
    var turn: CGFloat = 0

    /// The one it lies on.
    var below: Int?
    /// From its place in the stack, fades away.
    var offset = CGPoint.zero

    /// Came out of the snow with this click.
    var isNew = false
    /// Seconds in which it flies past everything, after the one below was taken away.
    var tumbles: CGFloat = 0

    /// Only after the mouse moved a bit, until then it may become a click.
    var isPulled = false
    /// Where the mouse wants it to be.
    var goal = CGPoint.zero

    /// Seconds since nobody touched it.
    var age: TimeInterval = 0
    /// Seconds since three of them became a snowman, for the lowest one.
    var finished: TimeInterval?
    /// When a duck last had to jump over it.
    var lastHop = -TimeInterval.infinity

    /// Height, 1 is normal.
    public internal(set) var squash: CGFloat = 1
    var squashSpeed: CGFloat = 0
    /// How far the ones above lean to the side.
    var lean: CGFloat = 0
    var leanSpeed: CGFloat = 0

    init(id: Int, body: Body, area: CGFloat) {
        self.id = id
        self.body = body
        self.area = area
        radius = (area / .pi).squareRoot()
    }

    /// Nothing about it changes any more.
    var isSettled: Bool {
        !isPulled && (below != nil || body.platformID != nil) && speed == .zero && offset == .zero && squash == 1
            && squashSpeed == 0 && lean == 0 && leanSpeed == 0
    }

    mutating func wobble(_ dt: CGFloat, to goal: CGFloat) {
        squashSpeed += ((goal - squash) * 420 - squashSpeed * 15) * dt
        squash = min(max(squash + squashSpeed * dt, 0.6), 1.3)
        leanSpeed += (-lean * 120 - leanSpeed * 5) * dt
        lean = min(max(lean + leanSpeed * dt, -2.5), 2.5)
        // Otherwise it would never come to rest.
        if goal == 1, abs(squash - 1) < 0.004, abs(squashSpeed) < 0.03 { (squash, squashSpeed) = (1, 0) }
        if abs(lean) < 0.03, abs(leanSpeed) < 0.2 { (lean, leanSpeed) = (0, 0) }
    }
}

/// What a ball looks like.
public struct BallLook: Hashable, Sendable {
    /// What falls into place once the snowman is finished: `nil` is not there yet, otherwise how far up it still is.
    public enum Part: Hashable, Sendable {
        case plain
        case middle(arms: Int, hasButtons: Bool)
        case head(eyes: Int?, hasNose: Bool, hat: Int?)
    }

    /// Twice the radius.
    public let size: Int
    /// Rows above and below the one in the middle.
    var middle: Int { Int(Double(size) / 2 + 0.3) }
    /// 0 to 7.
    public var turn = 0
    public var part = Part.plain

    public init(radius: CGFloat, turn: CGFloat = 0, part: Part = .plain) {
        size = min(max(Int((radius * 2).rounded()), 1), 12)
        let steps = Int((turn / (2 * .pi) * 8).rounded())
        self.turn = size > 4 ? (steps % 8 + 8) % 8 : 0
        self.part = part
    }
}

// MARK: - What can be seen

extension World {
    /// Side of a sprite pixel for everything but chicks.
    var pixel: CGFloat { Self.crisp(3 * scale) }

    /// Half points are whole pixels on Retina displays, so all sprite pixels get the same size.
    public static func crisp(_ pixel: CGFloat) -> CGFloat { (pixel * 2).rounded() / 2 }

    /// Ducks keep away from the ends of an edge, balls and snow do not.
    public static func inset(_ scale: CGFloat) -> CGFloat { 24 * scale }

    var wholeEdges: [Platform] {
        let inset = Self.inset(scale)
        return platforms.map {
            Platform(id: $0.id, minX: $0.minX - inset, maxX: $0.maxX + inset, y: $0.y, originX: $0.originX)
        }
    }

    public var holdsBall: Bool { heldBall != nil }
    /// Also for those above the one in the hand.
    public func isHeld(_ ball: RolledBall) -> Bool { root(ball).0.id == heldBall }

    /// The lowest point of a ball on the screen.
    public func feet(_ ball: RolledBall) -> CGPoint {
        let (root, level) = root(ball)
        return CGPoint(x: ball.body.x + root.lean * CGFloat(level) * 0.9 * pixel, y: ball.body.y)
    }

    public func look(_ ball: RolledBall) -> BallLook {
        let (root, level) = root(ball)
        guard let finished = root.finished, level > 0 else { return BallLook(radius: ball.radius, turn: ball.turn) }
        let time = reducesMotion ? 10 : finished
        func drop(at start: TimeInterval, from height: CGFloat) -> Int? {
            let t = min((time - start) / 0.28, 1)
            return t <= 0 ? nil : Int((height * (1 - t * t)).rounded())
        }
        let part: BallLook.Part =
            level == 1
            ? .middle(arms: Int((4 * min(max((time - 0.52) / 0.15, 0), 1)).rounded()), hasButtons: time > 0.42)
            : .head(eyes: drop(at: 0.1, from: 4), hasNose: time > 0.3, hat: drop(at: 0.72, from: 16))
        return BallLook(radius: ball.radius, turn: ball.turn, part: part)
    }

    /// Where the held ball would end up.
    public var seat: (place: CGPoint, look: BallLook)? {
        guard let i = heldBall.flatMap(ballIndex), balls[i].isPulled, balls[i].body.platformID == nil, let seat = seat(for: i)
        else { return nil }
        let (root, level) = root(balls[seat])
        let place = CGPoint(x: balls[seat].body.x + root.lean * CGFloat(level) * 0.9 * pixel, y: top(balls[seat]))
        return (place, BallLook(radius: balls[i].radius))
    }

    // MARK: Stacks

    func ballIndex(_ id: Int) -> Int? { balls.firstIndex { $0.id == id } }

    private func root(_ ball: RolledBall) -> (RolledBall, level: Int) {
        var root = ball
        var level = 0
        while let below = root.below.flatMap(ballIndex) {
            root = balls[below]
            level += 1
        }
        return (root, level)
    }

    private func above(_ i: Int) -> Int? { balls.firstIndex { $0.below == balls[i].id } }

    /// This one and all above it.
    private func chain(_ i: Int) -> [Int] {
        var chain = [i]
        while let next = above(chain.last!) { chain.append(next) }
        return chain
    }

    /// Where the next one lies, which covers the topmost row of the picture.
    private func top(_ ball: RolledBall) -> CGFloat {
        ball.body.y + CGFloat(2 * BallLook(radius: ball.radius).middle) * pixel
    }

    private func seat(for i: Int) -> Int? {
        let ball = balls[i]
        let own = chain(i)
        guard ball.radius >= RolledBall.stackable, ball.tumbles <= 0 else { return nil }
        return balls.indices
            .filter { other in
                let target = balls[other]
                let (root, level) = root(target)
                return !own.contains(other) && root.id != heldBall && above(other) == nil
                    && target.radius >= RolledBall.stackable && level + 1 + own.count <= 3 && root.body.platformID != nil
                    && abs(ball.body.x - target.body.x) < (target.radius + ball.radius) * 0.75 * pixel
                    && ball.body.y > target.body.y + target.radius * 0.4 * pixel
            }
            .min { abs(balls[$0].body.x - ball.body.x) < abs(balls[$1].body.x - ball.body.x) }
    }
}

// MARK: - The mouse

extension World {
    /// Takes a ball into the hand, or makes a new one out of the snow there.
    public mutating func grab(_ id: Int?, at place: CGPoint) -> Bool {
        guard hasSnow, heldBall == nil else { return false }
        if let id {
            guard let i = ballIndex(id) else { return false }
            // In the air it is caught at once.
            balls[i].isPulled = balls[i].below == nil && balls[i].body.platformID == nil
            balls[i].speed = .zero
            balls[i].tumbles = 0
            heldBall = id
            grip = CGPoint(x: place.x - balls[i].body.x, y: place.y - balls[i].body.y)
        } else {
            guard let edge = edgeWithSnow(at: place) else { return false }
            let isHeap = heap.rise > 0.5 && heap.edge == edge.id && abs(heap.x - place.x) < SnowHeap.reach
            let x = isHeap ? heap.x : place.x
            snow.take(edge.id, x, 3.5 * pixel)
            heap.rise = 0
            var body = Body(x: x, y: edge.y)
            body.land(on: edge, x: x)
            var ball = RolledBall(id: newID(), body: body, area: RolledBall.newArea)
            ball.isNew = true
            ball.squashSpeed = 5
            balls.append(ball)
            heldBall = ball.id
            grip = CGPoint(x: 0, y: place.y - edge.y)
            events.append(.puff(place, amount: 7))
            makeRoom()
        }
        guard let i = heldBall.flatMap(ballIndex) else { return false }
        balls[i].goal = balls[i].body.feet
        balls[i].squashSpeed += 2
        for j in chain(i) { balls[j].age = 0 }
        grabbedAt = place
        return true
    }

    public mutating func drag(to place: CGPoint) {
        guard let i = heldBall.flatMap(ballIndex) else { return }
        balls[i].goal = CGPoint(x: place.x - grip.x, y: place.y - grip.y)
        guard !balls[i].isPulled, hypot(place.x - grabbedAt.x, place.y - grabbedAt.y) > 5 else { return }
        balls[i].isPulled = true
        balls[i].isNew = false
        if balls[i].below != nil {
            balls[i].below = nil
            balls[i].offset = .zero
            balls[i].body.letGo()
        }
    }

    /// - Parameter speed: how fast the mouse moved, in points per second.
    public mutating func letGo(speed: CGPoint = .zero) {
        guard let i = heldBall.flatMap(ballIndex) else { return heldBall = nil }
        heldBall = nil
        guard balls[i].isPulled else { return click(i) }
        balls[i].isPulled = false
        let fast = CGPoint(
            x: min(max(speed.x / pixel, -170), 170) * 0.8, y: min(max(speed.y / pixel, -120), 140) * 0.8)
        balls[i].speed = fast
        if let edge = edge(below: i, in: wholeEdges), abs(balls[i].body.y - edge.y) < pixel, fast.y < 40 {
            balls[i].speed.y = 0
            balls[i].body.land(on: edge, x: balls[i].body.x)
        } else {
            balls[i].body.letGo()
            if seat(for: i) != nil, abs(fast.x) < 45, fast.y < 40 { balls[i].speed = .zero }
        }
    }

    /// A snowman wobbles. Twice in a row bursts the ball.
    private mutating func click(_ i: Int) {
        if balls[i].isNew {
            // Hops out of the snow and stays there.
            balls[i].isNew = false
            guard !reducesMotion else { return }
            balls[i].speed.y = 36
            return balls[i].body.letGo()
        }
        let time = ducks.first?.time ?? 0
        if let last = lastBallClick, last.id == balls[i].id, time - last.time < 0.5 {
            lastBallClick = nil
            return breakUp(i, staysAsSnow: true)
        }
        lastBallClick = (balls[i].id, time)
        let (root, _) = root(balls[i])
        guard root.finished != nil, let bottom = ballIndex(root.id) else { return balls[i].squashSpeed -= 3 }
        balls[bottom].leanSpeed += 26
    }

    /// Only this one bursts, those above tumble down.
    private mutating func breakUp(_ i: Int, staysAsSnow: Bool) {
        let ball = balls[i]
        for (n, j) in chain(i).dropFirst().enumerated() {
            balls[j].body.x = feet(balls[j]).x
            balls[j].below = nil
            balls[j].offset = .zero
            balls[j].speed = CGPoint(x: n == 0 ? 30 : -30, y: 16)
            balls[j].tumbles = 1.2
            balls[j].age = 0
            balls[j].body.letGo()
        }
        if staysAsSnow, let edge = wholeEdges.first(where: { $0.id == root(ball).0.body.platformID }) {
            snow.give(edge.id, ball.body.x, ball.area * 9, reach: 2 * ball.radius * pixel)
        }
        burst(i)
    }

    /// Takes a ball away, or the whole snowman.
    public mutating func tidy(_ id: Int) {
        guard let i = ballIndex(id) else { return }
        let root = root(balls[i]).0
        guard root.finished != nil, let bottom = ballIndex(root.id) else { return breakUp(i, staysAsSnow: false) }
        for id in chain(bottom).map({ balls[$0].id }) { if let i = ballIndex(id) { burst(i) } }
    }

    /// The same as a click with the mouse.
    public mutating func clickBall(_ id: Int) {
        if let i = ballIndex(id) { click(i) }
    }
}

// MARK: - Time

extension World {
    private static let longestStep: CGFloat = 1 / 120
    private static let maxBalls = 12
    private static let looseLifetime: TimeInterval = 10 * 60
    private static let snowmanLifetime: TimeInterval = 30 * 60
    private static let gravity: CGFloat = 150

    /// Everybody stays where they are until they have cheered.
    var watchesSnowman: Bool { snowman != nil || balls.contains { ($0.finished ?? 10) < 1.2 } }

    var ballsAreCalm: Bool { heldBall == nil && balls.allSatisfy { $0.isSettled && ($0.finished ?? 10) > 1.2 } }

    mutating func moveBalls(_ dt: CGFloat, _ elapsed: TimeInterval) {
        guard !balls.isEmpty else { return }
        let edges = wholeEdges
        melt(elapsed)

        for i in balls.indices where balls[i].below == nil && !balls[i].isPulled && balls[i].body.platformID != nil {
            if balls[i].body.ride(edges) == nil { balls[i].speed = .zero }
        }
        var rest = dt
        while rest > 0, !balls.allSatisfy(\.isSettled) {
            let step = min(rest, Self.longestStep)
            // From the bottom up, because the others follow the one below.
            for ball in balls.map({ ($0.id, root($0).level) }).sorted(by: { $0.1 < $1.1 }) {
                if let i = ballIndex(ball.0) { move(i, step, edges) }
            }
            rest -= Self.longestStep
        }
        // Also when everything rests, but the window moved.
        for level in 1...2 {
            for i in balls.indices where balls[i].below != nil && root(balls[i]).level == level { stayOnTop(i) }
        }
        for i in balls.indices { finish(i, elapsed) }
        watchBalls()
    }

    private mutating func melt(_ elapsed: TimeInterval) {
        let held = heldBall.flatMap(ballIndex).map(chain) ?? []
        for i in balls.indices where !held.contains(i) { balls[i].age += elapsed }
        let old = balls.filter {
            $0.age > (root($0).0.finished == nil ? Self.looseLifetime : Self.snowmanLifetime)
        }
        for ball in old { if let i = ballIndex(ball.id) { burst(i) } }
    }

    /// The oldest loose one goes first, then the oldest snowman, never the one in the hand.
    mutating func makeRoom() {
        while balls.count > Self.maxBalls {
            let held = heldBall.flatMap(ballIndex).map(chain) ?? []
            let others = balls.indices.filter { !held.contains($0) }
            let loose = others.filter { root(balls[$0]).0.finished == nil }
            if let oldest = loose.max(by: { balls[$0].age < balls[$1].age }) {
                burst(oldest)
            } else if let oldest = others.filter({ balls[$0].below == nil }).max(by: { balls[$0].age < balls[$1].age }) {
                for id in chain(oldest).map({ balls[$0].id }) { if let i = ballIndex(id) { burst(i) } }
            } else {
                return
            }
        }
    }

    private mutating func move(_ i: Int, _ dt: CGFloat, _ edges: [Platform]) {
        let id = balls[i].id
        if reducesMotion {
            (balls[i].squash, balls[i].squashSpeed, balls[i].lean, balls[i].leanSpeed) = (1, 0, 0, 0)
        } else {
            balls[i].wobble(dt, to: balls[i].isPulled && balls[i].body.platformID == nil ? 1.05 : 1)
        }
        if balls[i].below != nil {
            let fade = exp(-16 * dt)
            let offset = CGPoint(x: balls[i].offset.x * fade, y: balls[i].offset.y * fade)
            balls[i].offset = hypot(offset.x, offset.y) < 0.02 ? .zero : offset
            return stayOnTop(i)
        }

        let before = balls[i].body.x
        if balls[i].isPulled {
            follow(i, dt, edges)
        } else if id == heldBall {
            return
        } else if balls[i].body.platformID != nil {
            roll(i, dt, edges)
        } else {
            fly(i, dt, edges)
        }
        guard let i = ballIndex(id), balls[i].below == nil else { return }
        balls[i].tumbles = max(0, balls[i].tumbles - dt)
        if !balls[i].isPulled, balls[i].tumbles == 0, hitDuck(i) { return }
        if let edge = edge(below: i, in: edges), abs(balls[i].body.y - edge.y) < pixel {
            rolled(i, by: (balls[i].body.x - before) / pixel, edges)
        }
    }

    private mutating func stayOnTop(_ i: Int) {
        guard let below = balls[i].below.flatMap(ballIndex) else { return balls[i].below = nil }
        balls[i].body.x = balls[below].body.x + balls[i].offset.x * pixel
        balls[i].body.y = top(balls[below]) + balls[i].offset.y * pixel
    }

    /// The edge it lies on or is rolled along.
    private func edge(below i: Int, in edges: [Platform]) -> Platform? {
        edges.first { $0.id == balls[i].body.platformID && $0.contains(balls[i].body.x) }
    }

    /// Goes after the mouse, heavy ones slower. Close to an edge it is rolled along there.
    private mutating func follow(_ i: Int, _ dt: CGFloat, _ edges: [Platform]) {
        let radius = balls[i].radius
        var body = balls[i].body
        var goal = balls[i].goal
        let current = edge(below: i, in: edges).flatMap { (-30...6 * pixel).contains(goal.y - $0.y) ? $0 : nil }
        let edge = current ?? edges
            .filter { $0.contains(body.x) && abs(goal.y - $0.y) <= 6 }
            .min { abs(goal.y - $0.y) < abs(goal.y - $1.y) }
        body.platformID = edge?.id
        if let edge {
            let room = min(radius * pixel, edge.width / 2)
            goal = CGPoint(x: min(max(goal.x, edge.minX + room), edge.maxX - room), y: edge.y)
        }
        let share = 1 - exp(-dt * 34 / (1 + radius * 0.28))
        let way = (goal.x - body.x) * share
        body.x += way
        body.y += (goal.y - body.y) * share
        if edge != nil, abs(goal.y - body.y) < 0.2 { body.y = goal.y }
        balls[i].body = body
        balls[i].leanSpeed -= way / pixel * 9
    }

    private mutating func roll(_ i: Int, _ dt: CGFloat, _ edges: [Platform]) {
        guard balls[i].speed.x != 0 else { return }
        balls[i].speed.x *= 1 - min(1, dt * (2.2 + balls[i].radius * 0.3))
        if abs(balls[i].speed.x) < 1.5 { balls[i].speed.x = 0 }
        place(i, at: balls[i].body.x + balls[i].speed.x * dt * pixel, edges)
    }

    /// Falls down beyond the end of its edge.
    private mutating func place(_ i: Int, at x: CGFloat, _ edges: [Platform]) {
        if let edge = edges.first(where: { $0.id == balls[i].body.platformID && $0.contains(x) }) {
            balls[i].body.land(on: edge, x: x)
        } else if hitsDock(from: balls[i].body, to: x, edges) {
            balls[i].speed.x *= -0.3
        } else {
            balls[i].body.x = x
            balls[i].body.letGo()
        }
    }

    /// Beside the Dock its side is a wall.
    private func hitsDock(from body: Body, to x: CGFloat, _ edges: [Platform]) -> Bool {
        func isInside(_ x: CGFloat) -> Bool {
            edges.contains { $0.id < 0 && $0.contains(x) && $0.y > body.y }
                && !edges.contains { $0.id < 0 && $0.contains(x) && $0.y <= body.y }
        }
        return !isInside(body.x) && isInside(x)
    }

    private mutating func fly(_ i: Int, _ dt: CGFloat, _ edges: [Platform]) {
        let start = balls[i].body
        let slow = balls[i].speed.y <= 0 && hypot(balls[i].speed.x, balls[i].speed.y) < 150
        let seat = slow ? seat(for: i) : nil
        if let seat, abs(balls[i].speed.x) < 45 {
            balls[i].body.x += (balls[seat].body.x - start.x) * min(1, dt * 12)
            balls[i].speed.x *= 1 - 8 * dt
        }
        let x = balls[i].body.x + balls[i].speed.x * dt * pixel
        if hitsDock(from: balls[i].body, to: x, edges) { balls[i].speed.x *= -0.3 } else { balls[i].body.x = x }
        balls[i].speed.y -= Self.gravity * dt
        balls[i].body.y += balls[i].speed.y * dt * pixel
        let body = balls[i].body
        if let seat, body.y <= top(balls[seat]) { return stack(i, on: seat) }
        // The first edge on the way down.
        if let edge = edges.filter({ $0.contains(body.x) && $0.y <= start.y && $0.y >= body.y }).max(by: { $0.y < $1.y }) {
            return touchDown(i, edge)
        }
        let floors = edges.filter { $0.id < 0 }
        let left = floors.map(\.minX).min() ?? .infinity
        let right = floors.map(\.maxX).max() ?? -.infinity
        let bottom = floors.map(\.y).min() ?? .infinity
        if body.y < bottom - 300 || body.x < left - 300 || body.x > right + 300 {
            let gone = Set(chain(i).map { balls[$0].id })
            balls.removeAll { gone.contains($0.id) }
        }
    }

    private mutating func touchDown(_ i: Int, _ edge: Platform) {
        let ball = balls[i]
        let force = hypot(ball.speed.x * 0.7, ball.speed.y)
        balls[i].body.land(on: edge, x: ball.body.x)
        if ball.radius < RolledBall.sturdy, force > 52 {
            snow.give(edge.id, ball.body.x, ball.area * 9)
            return burst(i)
        }
        if force > 75 {
            for (n, j) in chain(i).dropFirst().enumerated() {
                balls[j].below = nil
                balls[j].offset = .zero
                balls[j].speed = CGPoint(x: ball.speed.x * 0.4 + (n == 0 ? 22 : -22), y: 18)
                balls[j].body.letGo()
            }
        }
        if force > 20 { events.append(.puff(balls[i].body.feet, amount: 4 + Int(ball.radius))) }
        balls[i].squashSpeed -= min(force * 0.06, 5)
        balls[i].speed = CGPoint(x: ball.speed.x * (force > 45 ? 0.75 : 1), y: 0)
        if ball.speed.y < -45 {
            balls[i].speed.y = -ball.speed.y * 0.16
            balls[i].body.letGo()
        }
    }

    private mutating func stack(_ i: Int, on seat: Int) {
        let target = balls[seat]
        balls[i].offset = CGPoint(
            x: (balls[i].body.x - target.body.x) / pixel, y: (balls[i].body.y - top(target)) / pixel)
        balls[i].below = target.id
        balls[i].speed = .zero
        balls[i].body.letGo()
        balls[i].squashSpeed -= 3
        balls[seat].squashSpeed -= 3
        events.append(.puff(CGPoint(x: target.body.x, y: top(target)), amount: 6))
        guard let bottom = ballIndex(root(target).0.id) else { return }
        balls[bottom].leanSpeed += min(max(balls[i].offset.x, -3), 3) * 5 + .random(in: -3...3, using: &random)
        for j in chain(bottom) { balls[j].age = 0 }
    }

    /// Three in a stack get a face, arms and a hat, and everybody is happy about it.
    private mutating func finish(_ i: Int, _ elapsed: TimeInterval) {
        guard balls[i].below == nil, chain(i).count == 3 else { return balls[i].finished = nil }
        let before = balls[i].finished
        let now = before.map { $0 + elapsed } ?? 0
        balls[i].finished = now
        guard let before, before < 1.05, now >= 1.05 else { return }
        balls[i].leanSpeed += 8
        let head = balls[chain(i)[2]]
        events.append(.bigHeart(CGPoint(x: head.body.x, y: top(head) + 4 * pixel)))
        for duck in ducks.indices { cheer(duck, 2.2 + 0.2 * CGFloat(duck)) }
        if isFree(0) { events.append(.chatter(.mama)) }
    }

    private mutating func burst(_ i: Int) {
        let ball = balls[i]
        events.append(
            .puff(CGPoint(x: ball.body.x, y: ball.body.y + ball.radius * pixel), amount: 8 + Int(ball.radius * 3)))
        if let above = above(i) {
            balls[above].below = nil
            balls[above].offset = .zero
            balls[above].body.letGo()
        }
        if heldBall == ball.id { heldBall = nil }
        balls.remove(at: i)
    }

    // MARK: Rolling

    private mutating func rolled(_ i: Int, by way: CGFloat, _ edges: [Platform]) {
        guard abs(way) > 0.004 else { return }
        balls[i].turn += way / max(balls[i].radius, 1)
        grow(i, way)
        letJump(i, way)
        guard above(i) == nil else { return }
        for other in balls.indices where other != i && balls[other].below == nil && balls[other].id != heldBall {
            guard balls[other].body.platformID == balls[i].body.platformID, above(other) == nil else { continue }
            let distance = (balls[other].body.x - balls[i].body.x) / pixel
            let gap = balls[i].radius + balls[other].radius + 0.5 - abs(distance)
            // Away from it, and not through it.
            guard gap > 0, distance * way > 0 else { continue }
            let push = way > 0 ? gap : -gap
            balls[other].turn += push / max(balls[other].radius, 1)
            balls[other].age = 0
            place(other, at: balls[other].body.x + push * pixel, edges)
            if balls[other].body.platformID != nil { grow(other, push) }
        }
    }

    /// Clears the snow below, and picks it up until it is big enough.
    /// - Parameter way: where it came along since the last time.
    private mutating func grow(_ i: Int, _ way: CGFloat) {
        let ball = balls[i]
        guard let id = ball.body.platformID else { return }
        // A bit more than what was there, otherwise a snowman takes forever.
        let reach = max(1.2, ball.radius * 0.75) + abs(way) / 2
        let snow = snow.take(id, ball.body.x - way / 2 * pixel, reach * pixel) / 9 * 1.6
        guard snow > 0 else { return }
        if above(i) == nil { balls[i].area = min(ball.area + snow, RolledBall.maxArea) }
        if Int(balls[i].radius * 2) > Int(ball.radius * 2) { balls[i].squashSpeed += 1.6 }
        if Int.random(in: 0..<5, using: &random) == 0 { events.append(.puff(ball.body.feet, amount: 2)) }
    }

    /// Ducks hop over it.
    private mutating func letJump(_ i: Int, _ way: CGFloat) {
        let ball = balls[i]
        guard ball.radius > 1.5, !reducesMotion else { return }
        for duck in ducks.indices where ducks[duck].time - ball.lastHop > 0.9 && isFree(duck) && !ducks[duck].onBack {
            let width: CGFloat = ducks[duck].kind == .mama ? 20 : 10
            guard ducks[duck].body.platformID == ball.body.platformID,
                abs(ducks[duck].body.x - ball.body.x) < (ball.radius + width * 0.3) * pixel
            else { continue }
            balls[i].lastHop = ducks[duck].time
            ducks[duck].feel.liftSpeed = 20 + ball.radius * 2
            ducks[duck].feel.squashSpeed += 5
            events.append(.chatter(ducks[duck].kind))
        }
    }

    private mutating func watchBalls() {
        guard mood != .cuddly,
            let ball = heldBall.flatMap(ballIndex).map({ balls[$0] }).flatMap({ $0.isPulled ? $0 : nil })
                ?? balls.first(where: { abs($0.speed.x) > 5 })
        else { return }
        for i in ducks.indices where isFree(i) && !ducks[i].onBack && ducks[i].snowOnHead == 0 {
            guard case .rest = ducks[i].state, abs(ball.body.x - ducks[i].body.x) > 4 * pixel else { continue }
            ducks[i].facesLeft = ball.body.x < ducks[i].body.x
        }
    }

    // MARK: Hitting

    /// Returns true if it met somebody, then the ball is gone.
    private mutating func hitDuck(_ i: Int) -> Bool {
        let ball = balls[i]
        guard hypot(ball.speed.x, ball.speed.y) > 28, above(i) == nil else { return false }
        let hit = ducks.indices.first { duck in
            let body = ducks[duck].body
            let size = ducks[duck].pixel * scale
            let width: CGFloat = ducks[duck].kind == .mama ? 20 : 12
            let height: CGFloat = ducks[duck].kind == .mama ? 17 : 12
            return abs(body.x - ball.body.x) < width / 2 * size + 0.6 * ball.radius * pixel
                && ball.body.y < body.y + height * size && top(ball) > body.y + 2 * size
        }
        guard let hit else { return false }
        self.hit(hit, radius: ball.radius, fromLeft: ball.speed.x > 0, byUser: true)
        burst(i)
        return true
    }

    /// Snow in the face, from wherever it comes. Nobody minds who lies on its back, is dizzy or carried.
    mutating func hit(_ i: Int, radius: CGFloat, fromLeft: Bool, byUser: Bool) {
        switch ducks[i].state {
        case .held, .dizzy, .tipped: return
        default: break
        }
        if i == 0 { for chick in ducks.indices where ducks[chick].onBack { getOff(chick) } }
        let pitch = byUser ? 1.3 : 1.2
        if ducks[i].feel.sleepiness > 0.3 {
            startle(i)
        } else {
            events.append(byUser ? .quack(ducks[i].kind, pitch: pitch) : .chatter(ducks[i].kind))
            if !reducesMotion, ducks[i].body.platformID != nil { ducks[i].feel.liftSpeed = 13 }
        }
        stayUp(i)
        let time = ducks[i].time
        ducks[i].snow = min(max(radius / 4, 0.25), 1)
        ducks[i].snowSince = time
        ducks[i].touch.lastClick = time
        ducks[i].feel.squashSpeed -= 6
        ducks[i].feel.leanSpeed += (fromLeft ? 1 : -1) * (22 + radius * 4)
    }

    /// Shakes the snow off.
    mutating func shakeOff(_ i: Int, _ dt: CGFloat) {
        guard ducks[i].snow > 0 else { return }
        let time = ducks[i].time
        let since = time - ducks[i].snowSince
        if since > 1.45 {
            ducks[i].snow = 0
        } else if since > 1, !reducesMotion {
            ducks[i].feel.leanSpeed += sin(time * 52) * 620 * dt
            if .random(in: 0..<1, using: &random) < dt * 12 { events.append(.puff(head(i), amount: 3)) }
        }
    }

    /// The ducks are done, now it is there for everybody.
    mutating func handOver(_ snowman: Snowman) {
        var below: Int?
        for radius in Snowman.radii {
            var ball = RolledBall(id: newID(), body: snowman.body, area: .pi * CGFloat(radius * radius))
            ball.below = below
            below = ball.id
            balls.append(ball)
        }
        for level in 1...2 { stayOnTop(balls.count - 3 + level) }
        balls[balls.count - 3].finished = 0
        makeRoom()
    }
}
