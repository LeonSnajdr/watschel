import Foundation
import Testing

@testable import WatschelCore

private let floor = Platform(id: -1, minX: 24, maxX: 1416, y: 70, originX: 0)
private let edge = Platform(id: 5, minX: 324, maxX: 1076, y: 400, originX: 300)
private let window = WindowInfo(id: 5, frame: CGRect(x: 300, y: 100, width: 800, height: 300))

extension World {
    @discardableResult
    fileprivate mutating func run(_ seconds: Double, _ platforms: [Platform] = [floor, edge]) -> [Event] {
        (0..<Int((seconds * 60).rounded())).flatMap { _ in tick(1.0 / 60, platforms: platforms) }
    }

    /// Moves the held ball in a straight line and returns the mouse position.
    fileprivate mutating func pull(from: CGPoint, to: CGPoint, _ seconds: Double = 1) {
        let steps = Int(seconds * 60)
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            drag(to: CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t))
            run(1.0 / 60)
        }
    }

    /// A ball that lies on the window.
    @discardableResult
    fileprivate mutating func add(_ radius: CGFloat, x: CGFloat, on platform: Platform = edge) -> Int {
        var body = Body(x: x, y: platform.y)
        body.land(on: platform, x: x)
        balls.append(RolledBall(id: newID(), body: body, area: .pi * radius * radius))
        return balls.last!.id
    }

    fileprivate func ball(_ id: Int) -> RolledBall? { balls.first { $0.id == id } }

    fileprivate mutating func carry(_ id: Int, onto target: Int) {
        let from = ball(id)!.body.feet
        _ = grab(id, at: from)
        let up = CGPoint(x: from.x, y: from.y + 150)
        pull(from: from, to: up, 0.5)
        let goal = CGPoint(x: ball(target)!.body.x, y: from.y + 150)
        pull(from: up, to: goal, 0.6)
        run(0.5)
        letGo()
        run(2)
    }

    /// Three balls on top of each other.
    fileprivate mutating func stack(x: CGFloat = 600) -> [Int] {
        let ids = [add(5, x: x), add(4, x: x + 120), add(3, x: x + 200)]
        carry(ids[1], onto: ids[0])
        carry(ids[2], onto: ids[1])
        return ids
    }
}

/// Mama stands on the floor, far away from the window.
private func winter(chicks: Int = 0, scale: CGFloat = 1, seed: UInt64 = 1, x: CGFloat = 100) -> World {
    var world = World(seed: seed)
    world.scale = scale
    world.setChicks(chicks)
    for duck in world.ducks { world.put(duck.id, at: CGPoint(x: x, y: 100)) }
    world.hasSnow = true
    // Nobody builds unless told to.
    world.snowmanPause = 1e9
    world.grounds = [window]
    world.run(3)
    for duck in world.ducks { world.setStays(duck.id, true) }
    world.run(2)
    world.fillSnow(0.6)
    world.run(0.1)
    return world
}

private func isPuff(_ event: Event) -> Bool { if case .puff = event { true } else { false } }

@Suite struct RollingTests {
    @Test(arguments: [0.5, 1, 2] as [CGFloat]) func growsWithTheSnow(scale: CGFloat) {
        var world = winter(scale: scale)
        let before = total(world.snow)
        let start = CGPoint(x: 500, y: 405)
        let isHeld = world.grab(nil, at: start)
        #expect(isHeld)
        world.pull(from: start, to: CGPoint(x: 560, y: 405), 2)
        world.run(0.5)
        let ball = world.balls[0]
        #expect(ball.body.y == 400)
        #expect(abs(ball.body.x - 560) < 2)
        #expect(total(world.snow) < before)
        #expect(ball.radius > 3.5 && ball.radius <= 6)
        #expect(ball.turn > 1)
    }

    private func total(_ snow: Snow) -> CGFloat {
        CGFloat(snow.profile(5, from: 300, to: 1100).steps.reduce(0, +)) * Snow.step * Snow.column
    }

    @Test func stopsGrowingButStillClears() {
        var world = winter()
        let isHeld = world.grab(nil, at: CGPoint(x: 400, y: 405))
        #expect(isHeld)
        world.pull(from: CGPoint(x: 400, y: 405), to: CGPoint(x: 1000, y: 405), 4)
        world.run(0.3)
        #expect(abs(world.balls[0].radius - 6) < 0.001)
        #expect([500, 700, 900].allSatisfy { world.snow.height(5, at: $0) == 0 })
    }

    /// A quick mouse does not leave anything between two pictures.
    @Test func clearsTheWholeWay() {
        var world = winter()
        let ball = world.add(6, x: 380)
        _ = world.grab(ball, at: CGPoint(x: 380, y: 400))
        for i in 1...8 {
            world.drag(to: CGPoint(x: 380 + CGFloat(i) * 85, y: 400))
            world.run(1.0 / 30)
        }
        world.run(0.5)
        #expect(stride(from: 390, to: 1050, by: 3).allSatisfy { world.snow.height(5, at: $0) == 0 })
    }

    /// Whoever rides along leaves no tracks beside itself.
    @Test func movingTheWindowKeepsTheSnow() {
        var world = winter()
        world.add(5, x: 500)
        world.run(1)
        let before = total(world.snow)
        for i in 1...60 {
            let way = CGFloat(i) * 5
            world.grounds = [WindowInfo(id: 5, frame: window.frame.offsetBy(dx: way, dy: 0))]
            let moved = Platform(id: 5, minX: edge.minX + way, maxX: edge.maxX + way, y: 400, originX: 300 + way)
            _ = world.tick(1.0 / 60, platforms: [moved])
        }
        let after = CGFloat(world.snow.profile(5, from: 600, to: 1400).steps.reduce(0, +)) * Snow.step * Snow.column
        #expect(abs(after - before) < 60)
    }

    @Test func thinSnowCanBeGrabbed() {
        var world = winter()
        world.fillSnow(0.07)
        let places = stride(from: 400 as CGFloat, to: 1000, by: 3).filter { x in
            let strip = world.snowStrip(edge)
            return strip.grip[Int((x - strip.x) / Snow.column)] > 0
        }
        #expect(places.allSatisfy { world.edgeWithSnow(at: CGPoint(x: $0, y: 401.2)) != nil })
    }

    @Test func staysAwayFromTheEnds() {
        let world = winter()
        let strip = world.snowStrip(edge, slack: 48)
        #expect(strip.x >= window.frame.minX + 48)
        #expect(strip.x + CGFloat(strip.steps.count) * Snow.column <= window.frame.maxX - 48)
    }

    @Test func aHeapFarAwayIsNotMeant() {
        var world = winter()
        for _ in 0..<60 { world.hover(CGPoint(x: 400, y: 406), 1.0 / 60) }
        let isHeld = world.grab(nil, at: CGPoint(x: 900, y: 404))
        #expect(isHeld && world.balls[0].body.x == 900)
    }

    @Test func staysOnTheEdgeUntilLifted() {
        var world = winter()
        _ = world.grab(nil, at: CGPoint(x: 400, y: 404))
        world.pull(from: CGPoint(x: 400, y: 404), to: CGPoint(x: 450, y: 410))
        #expect(world.balls[0].body.y == 400)
        world.pull(from: CGPoint(x: 450, y: 410), to: CGPoint(x: 1400, y: 395), 2)
        #expect(world.balls[0].body.x < 1100)
        world.pull(from: CGPoint(x: 1400, y: 395), to: CGPoint(x: 900, y: 500))
        world.run(0.5)
        #expect(abs(world.balls[0].body.y - 496) < 1)
    }

    @Test func pushesOthers() {
        var world = winter()
        let other = world.add(3, x: 700)
        let first = world.add(4, x: 500)
        _ = world.grab(first, at: CGPoint(x: 500, y: 400))
        world.pull(from: CGPoint(x: 500, y: 400), to: CGPoint(x: 800, y: 400), 2)
        #expect(world.ball(other)!.body.x > 815)
        // Over the end of the window and down.
        world.pull(from: CGPoint(x: 800, y: 400), to: CGPoint(x: 1100, y: 400), 2)
        world.run(4)
        #expect(world.ball(other)?.body.y == 70)
    }

    @Test func ducksJumpOverIt() {
        var world = winter()
        world.hold(world.ducks[0].id, x: 700, y: 420)
        world.drop(world.ducks[0].id)
        world.run(3)
        let ball = world.add(4, x: 500)
        _ = world.grab(ball, at: CGPoint(x: 500, y: 400))
        var highest: CGFloat = 0
        for i in 0..<120 {
            world.drag(to: CGPoint(x: 500 + CGFloat(i) * 3, y: 400))
            world.run(1.0 / 60)
            highest = max(highest, world.ducks[0].feel.lift)
        }
        #expect(highest > 1.5)
    }

    @Test func onlySnowCanBeGrabbed() {
        var world = winter()
        let beside = world.grab(nil, at: CGPoint(x: 500, y: 430))
        #expect(!beside)
        world.fillSnow(0)
        let bare = world.grab(nil, at: CGPoint(x: 520, y: 404))
        #expect(!bare)
        world.fillSnow(1)
        world.hasSnow = false
        let gone = world.grab(nil, at: CGPoint(x: 800, y: 404))
        #expect(!gone)
    }

    /// Nobody has to hit the few points of snow exactly.
    @Test func snowRisesToMeetASlowMouse() {
        var world = winter()
        func look(_ world: World) -> SnowStrip { world.snowStrip(edge) }
        let before = look(world)
        // Just passing by.
        for i in 0..<60 {
            world.hover(CGPoint(x: 330 + CGFloat(i) * 12, y: 406), 1.0 / 60)
            world.run(1.0 / 60)
            #expect(world.heapLook.isEmpty)
        }
        for _ in 0..<60 { world.hover(CGPoint(x: 700, y: 406), 1.0 / 60) }
        #expect(!world.heapLook.isEmpty && !world.isLively)
        let after = look(world)
        #expect(after.x == before.x && after.steps.count == before.steps.count)
        #expect(after.steps.max()! >= before.steps.max()! + 8)
        #expect(after.grip.max()! > after.steps.max()!)
        let high = world.grab(nil, at: CGPoint(x: 706, y: 428))
        #expect(high)
        #expect(world.balls[0].body.x == 700)
        #expect(world.heapLook.isEmpty)
        world.letGo()
        world.run(3)
        // And down again.
        for _ in 0..<60 { world.hover(CGPoint(x: 500, y: 406), 1.0 / 60) }
        #expect(!world.heapLook.isEmpty)
        for _ in 0..<60 { world.hover(CGPoint(x: 500, y: 600), 1.0 / 60) }
        #expect(world.heapLook.isEmpty)
    }

    @Test func aClickMakesABall() {
        var world = winter()
        let isHeld = world.grab(nil, at: CGPoint(x: 500, y: 406))
        #expect(isHeld)
        world.letGo()
        world.run(2)
        #expect(world.balls.count == 1)
        #expect(world.balls[0].body.feet == CGPoint(x: 500, y: 400))
        #expect(world.balls[0].radius > 2.5)
        #expect(world.ballsAreCalm)
        // It lies in a small hollow.
        #expect(world.snow.height(5, at: 500) < 3)
    }

    @Test func noWallsBesideTracks() {
        var world = winter()
        world.fillSnow(1)
        world.add(5, x: 500)
        world.add(5, x: 536)
        world.run(1)
        let steps = world.snowStrip(edge).steps
        #expect(steps.min()! <= 2)
        #expect(zip(steps, steps.dropFirst()).allSatisfy { abs($0 - $1) <= 3 })
    }

    /// Where another window covers a part.
    @Test func endsAreRound() {
        var world = winter()
        world.fillSnow(1)
        let part = Platform(id: 5, minX: 524, maxX: 776, y: 400, originX: 300)
        let strip = world.snowStrip(part)
        #expect(strip.steps.first! <= 3 && strip.steps.last! <= 3)
        #expect(strip.steps[30] >= 7)
        #expect(Set(strip.overhang).count > 2)
        world.fillSnow(0)
        #expect(world.snowStrip(part).overhang.allSatisfy { $0 == 0 })
    }

    @Test func aroundTheBallIsEnough() {
        var world = winter()
        let first = world.add(3, x: 500)
        let second = world.add(3, x: 530)
        #expect(world.ball(at: CGPoint(x: 484, y: 409)) == first)
        #expect(world.ball(at: CGPoint(x: 513, y: 409)) == first)
        #expect(world.ball(at: CGPoint(x: 517, y: 409)) == second)
        #expect(world.ball(at: CGPoint(x: 560, y: 409)) == nil)
        world.hover(CGPoint(x: 500, y: 409), 1.0 / 60)
        #expect(world.hoveredBall == first)
    }
}

@Suite struct RemovingTests {
    private func click(_ world: inout World, _ id: Int) {
        guard let ball = world.ball(id) else { return }
        _ = world.grab(id, at: world.feet(ball))
        world.letGo()
    }

    @Test func twoClicksBurstIt() {
        var world = winter()
        let id = world.add(4, x: 500)
        click(&world, id)
        world.run(1)
        click(&world, id)
        #expect(world.balls.count == 1)
        world.run(0.2)
        let before = world.snow.height(5, at: 520)
        click(&world, id)
        #expect(world.balls.isEmpty)
        #expect(world.snow.height(5, at: 520) > before)
    }

    @Test func twoQuickClicksOnSnowMakeABall() {
        var world = winter()
        for _ in 0..<2 {
            let place = CGPoint(x: 500, y: 406)
            let isHeld = world.grab(world.ball(at: place), at: place)
            #expect(isHeld)
            world.letGo()
            world.run(0.15)
        }
        world.run(2)
        #expect(world.balls.count == 1)
    }

    @Test func onlyOneOfASnowmanBursts() {
        var world = winter()
        let ids = world.stack()
        world.run(2)
        click(&world, ids[1])
        world.run(0.2)
        click(&world, ids[1])
        #expect(world.ball(ids[1]) == nil)
        world.run(4)
        #expect(world.ball(ids[0])?.body.feet.y == 400)
        #expect(world.ball(ids[2])?.body.feet.y == 400)
        #expect(world.ball(ids[2])?.below == nil)
        #expect(world.ballsAreCalm)
    }

    @Test func tidiesUp() {
        var world = winter()
        let ids = world.stack()
        world.run(2)
        let loose = world.add(3, x: 900)
        world.tidy(ids[2])
        #expect(world.balls.map(\.id) == [loose])
        world.tidy(loose)
        #expect(world.balls.isEmpty)
    }
}

@Suite struct ThrowingTests {
    @Test func smallOnesBurstAndGiveSnowBack() {
        var world = winter()
        world.fillSnow(0)
        let ball = world.add(2, x: 600)
        _ = world.grab(ball, at: CGPoint(x: 600, y: 400))
        world.pull(from: CGPoint(x: 600, y: 400), to: CGPoint(x: 600, y: 560), 0.5)
        world.run(0.3)
        world.letGo()
        let events = world.run(1.5)
        #expect(world.balls.isEmpty)
        #expect(events.contains(where: isPuff))
        #expect(world.snow.height(5, at: 600) > 1)
    }

    @Test func bigOnesStay() {
        var world = winter()
        let ball = world.add(5, x: 600)
        _ = world.grab(ball, at: CGPoint(x: 600, y: 400))
        world.pull(from: CGPoint(x: 600, y: 400), to: CGPoint(x: 600, y: 700), 0.5)
        world.letGo()
        world.run(4)
        #expect(world.ball(ball)?.body.y == 400)
        #expect(world.ballsAreCalm)
    }

    /// So fast that it would be past the edge within one picture.
    @Test(arguments: [1.0 / 60, 0.1]) func landsOnTheFirstEdge(step: Double) {
        let low = Platform(id: 6, minX: 324, maxX: 1076, y: 200, originX: 300)
        var world = winter()
        let ball = world.add(5, x: 600)
        _ = world.grab(ball, at: CGPoint(x: 600, y: 400))
        world.pull(from: CGPoint(x: 600, y: 400), to: CGPoint(x: 600, y: 800), 0.5)
        world.letGo(speed: CGPoint(x: 0, y: -5000))
        for _ in 0..<Int(5 / step) { _ = world.tick(step, platforms: [floor, edge, low]) }
        #expect(world.ball(ball)?.body.y == 400)
    }

    @Test func coveredEdgeDoesNotCatch() {
        let left = Platform(id: 5, minX: 324, maxX: 500, y: 400, originX: 300)
        let right = Platform(id: 5, minX: 800, maxX: 1076, y: 400, originX: 300)
        var world = winter()
        let ball = world.add(5, x: 900)
        _ = world.grab(ball, at: CGPoint(x: 900, y: 400))
        world.pull(from: CGPoint(x: 900, y: 400), to: CGPoint(x: 650, y: 600), 1)
        world.letGo()
        world.run(4, [floor, left, right])
        #expect(world.ball(ball)?.body.y == 70)
    }

    @Test func ridesAlongAndFalls() {
        var world = winter()
        let ball = world.add(4, x: 600)
        world.run(0.2)
        let moved = Platform(id: 5, minX: 424, maxX: 1176, y: 450, originX: 400)
        world.run(0.2, [floor, moved])
        #expect(world.ball(ball)?.body.feet == CGPoint(x: 700, y: 450))
        world.run(4, [floor])
        #expect(world.ball(ball)?.body.y == 70)
    }

    @Test func otherScreens() {
        let below = Platform(id: -2, minX: 24, maxX: 1416, y: -830, originX: 0)
        var world = winter()
        let ball = world.add(5, x: 600)
        world.run(8, [below])
        #expect(world.ball(ball)?.body.y == -830)
        // That screen is gone, too.
        world.run(10, [Platform(id: -1, minX: 3024, maxX: 4416, y: 70, originX: 3000)])
        #expect(world.balls.isEmpty)
    }

    @Test func fastOnesComeToRest() {
        let wide = Platform(id: -1, minX: 24, maxX: 9000, y: 70, originX: 0)
        var world = winter()
        let ball = world.add(5, x: 300, on: wide)
        _ = world.grab(ball, at: CGPoint(x: 300, y: 70))
        world.pull(from: CGPoint(x: 300, y: 70), to: CGPoint(x: 300, y: 200), 0.5)
        world.letGo(speed: CGPoint(x: 3000, y: 0))
        world.run(8, [wide])
        #expect(world.ball(ball)?.speed == .zero)
        #expect(world.ballsAreCalm)
    }

    @Test func rollsOutAndRests() {
        var world = winter()
        let ball = world.add(4, x: 500)
        _ = world.grab(ball, at: CGPoint(x: 500, y: 400))
        world.pull(from: CGPoint(x: 500, y: 400), to: CGPoint(x: 560, y: 400), 0.3)
        world.letGo(speed: CGPoint(x: 400, y: 0))
        world.run(5)
        #expect(world.ball(ball)!.body.x > 600)
        #expect(world.ballsAreCalm)
        #expect(!world.isLively)
    }
}

@Suite struct StackingTests {
    @Test func becomesASnowman() {
        var world = winter()
        let ids = world.stack()
        #expect(world.ball(ids[1])?.below == ids[0])
        #expect(world.ball(ids[2])?.below == ids[1])
        world.run(3)
        #expect(world.ball(ids[0])!.finished! > 1)
        #expect(world.look(world.ball(ids[2])!).part == .head(eyes: 0, hasNose: true, hat: 0))
        #expect(world.look(world.ball(ids[1])!).part == .middle(arms: 4, hasButtons: true))
        #expect(world.look(world.ball(ids[0])!).part == .plain)
        #expect(world.ballsAreCalm)
        // There is no room for a fourth one.
        let fourth = world.add(3, x: 900)
        world.carry(fourth, onto: ids[2])
        #expect(world.ball(fourth)?.below == nil)
    }

    @Test func smallOnesCannotBeStacked() {
        var world = winter()
        let big = world.add(5, x: 600)
        let small = world.add(2, x: 700)
        world.carry(small, onto: big)
        #expect(world.ball(small)?.below == nil)
    }

    @Test func headComesOffAndBackOn() {
        var world = winter()
        let ids = world.stack()
        world.run(2)
        let head = world.ball(ids[2])!.body.feet
        _ = world.grab(ids[2], at: head)
        world.drag(to: CGPoint(x: head.x + 3, y: head.y))
        world.run(0.1)
        #expect(world.ball(ids[2])?.below == ids[1])
        world.pull(from: head, to: CGPoint(x: 900, y: 420), 1)
        world.letGo()
        world.run(2)
        #expect(world.ball(ids[0])!.finished == nil)
        #expect(world.look(world.ball(ids[2])!).part == .plain)
        world.carry(ids[2], onto: ids[1])
        world.run(2)
        #expect(world.ball(ids[0])!.finished != nil)
    }

    @Test func twoAtOnceAndAllTogether() {
        var world = winter()
        let ids = [world.add(5, x: 600), world.add(4, x: 800), world.add(3, x: 900)]
        world.carry(ids[2], onto: ids[1])
        world.carry(ids[1], onto: ids[0])
        #expect(world.ball(ids[1])?.below == ids[0])
        #expect(world.ball(ids[2])?.below == ids[1])
        let feet = world.ball(ids[0])!.body.feet
        _ = world.grab(ids[0], at: feet)
        world.pull(from: feet, to: CGPoint(x: 700, y: 440), 1)
        world.letGo()
        world.run(2)
        #expect(world.ball(ids[2])?.below == ids[1])
        #expect(world.ball(ids[0])!.body.y == 400)
    }

    @Test func fallsApartFromHighUp() {
        var world = winter()
        let ids = world.stack()
        let feet = world.ball(ids[0])!.body.feet
        _ = world.grab(ids[0], at: feet)
        world.pull(from: feet, to: CGPoint(x: 700, y: 750), 1)
        world.letGo()
        world.run(6)
        #expect(world.balls.allSatisfy { $0.below == nil })
        #expect(world.ballsAreCalm)
    }

    @Test func clickMakesItWobble() {
        var world = winter(chicks: 2)
        let ids = world.stack()
        world.run(6)
        let feet = world.ball(ids[1])!.body.feet
        _ = world.grab(ids[1], at: feet)
        world.run(0.1)
        world.letGo()
        #expect(world.ball(ids[0])!.leanSpeed > 0)
        world.run(3)
        #expect(world.snowballs.isEmpty)
        #expect(world.ball(ids[1])?.below == ids[0])
    }

    /// What the ducks built lasts, whatever happens next.
    @Test func ducksHandOverTheirSnowman() {
        var world = winter(chicks: 2)
        for duck in world.ducks { world.setStays(duck.id, false) }
        world.buildSnowman()
        for _ in 0..<90 where world.balls.isEmpty { world.run(1) }
        #expect(world.balls.count == 3)
        world.run(3)
        let head = world.balls[2]
        _ = world.grab(head.id, at: head.body.feet)
        world.pull(from: head.body.feet, to: CGPoint(x: 400, y: 400), 1)
        world.letGo()
        world.feed()
        world.run(45)
        #expect(world.balls.count == 3)
        // They trampled a lot of it.
        world.fillSnow(1)
        #expect(world.canBuildSnowman)
        world.buildSnowman()
        world.run(2)
        #expect(world.balls.count == 3)
    }

    @Test func nobodyBuildsWhileABallIsHeld() {
        var world = winter(chicks: 1)
        for duck in world.ducks { world.setStays(duck.id, false) }
        _ = world.grab(nil, at: CGPoint(x: 500, y: 404))
        world.buildSnowman()
        world.run(3)
        #expect(world.snowman == nil)
        world.letGo()
        world.run(8)
        #expect(world.snowman != nil)
    }

    @Test func meltsAfterAWhile() {
        var world = winter()
        world.add(4, x: 1000)
        let ids = world.stack()
        for _ in 0..<11 { _ = world.tick(60, platforms: [floor, edge]) }
        #expect(world.balls.map(\.id) == ids)
        for _ in 0..<20 { _ = world.tick(60, platforms: [floor, edge]) }
        world.run(1)
        #expect(world.balls.isEmpty)
    }

    @Test func thereIsALimit() {
        var world = winter()
        let ids = world.stack()
        for i in 0..<20 {
            world.run(1)
            world.add(3, x: 330 + CGFloat(i) * 12)
            world.fillSnow(0.6)
            let place = CGPoint(x: 1000, y: 404)
            if world.grab(nil, at: place) { world.letGo() }
            world.run(20)
        }
        #expect(world.balls.count <= 13)
        #expect(ids.allSatisfy { world.ball($0) != nil })
    }

    /// The fifth snowman takes the place of the oldest one.
    @Test func newSnowmanStays() {
        var world = winter()
        for i in 0..<5 {
            var body = Body(x: 400 + CGFloat(i) * 120, y: 400)
            body.land(on: edge, x: body.x)
            world.handOver(Snowman(id: world.newID(), body: body))
            world.run(5)
        }
        #expect(world.balls.count == 12)
        #expect(world.balls.map(\.body.x).max() == 880)
        #expect(world.balls.map(\.body.x).min() == 520)
    }

    @Test(arguments: [0.5, 0.87, 1, 1.74, 2] as [CGFloat]) func picturesTouch(scale: CGFloat) {
        var world = winter(scale: scale)
        for radius in [2.3, 3.4, 4.2, 5.74] as [CGFloat] {
            world.balls = []
            let low = world.add(radius, x: 600)
            let high = world.add(3, x: 600)
            world.balls[1].below = low
            world.run(0.1)
            let rows = CGFloat(Sprites.ball(world.look(world.ball(low)!)).count)
            let gap = world.ball(high)!.body.y - 400 - rows * World.crisp(3 * scale)
            #expect(abs(gap + World.crisp(3 * scale)) < 0.01)
        }
    }

    @Test func nobodyIsTakenAwayWhilePressed() {
        let narrow = Platform(id: 7, minX: 50, maxX: 150, y: 300, originX: 30)
        var world = winter()
        world.setStays(world.ducks[0].id, false)
        world.put(world.ducks[0].id, at: CGPoint(x: 100, y: 310))
        for _ in 0..<60 { _ = world.tick(1.0 / 60, platforms: [floor, edge, narrow]) }
        let isPressed = world.press(world.ducks[0].id)
        #expect(isPressed)
        world.buildSnowman()
        world.run(2, [floor, edge, narrow])
        #expect(world.ducks[0].body.feet.y == 300)
    }

    @Test func snowEnds() {
        var world = winter()
        _ = world.stack()
        _ = world.grab(nil, at: CGPoint(x: 1000, y: 404))
        world.hasSnow = false
        world.drag(to: CGPoint(x: 900, y: 500))
        world.letGo()
        world.run(4)
        #expect(world.balls.isEmpty && !world.holdsBall)
        #expect(world.isCalm)
    }

    @Test func lessMotion() {
        var world = winter()
        world.reducesMotion = true
        let ids = world.stack()
        #expect(world.ball(ids[0])!.finished != nil)
        #expect(world.balls.allSatisfy { $0.squash == 1 && $0.lean == 0 })
    }
}

@Suite struct HitTests {
    /// Throws a ball at mama from the left.
    private func hit(_ world: inout World, radius: CGFloat = 4) -> [Event] {
        let duck = world.ducks[0].body
        let start = CGPoint(x: duck.x - 120, y: duck.y + 60)
        let id = world.add(radius, x: 500)
        _ = world.grab(id, at: CGPoint(x: 500, y: 400))
        world.drag(to: start)
        world.balls[world.ballIndex(id)!].body = Body(x: start.x, y: start.y)
        world.letGo(speed: CGPoint(x: 400, y: 0))
        return world.run(0.9)
    }

    @Test func onlyShakesItOff() {
        var world = winter(chicks: 2, x: 400)
        let events = hit(&world)
        #expect(events.contains(.quack(.mama, pitch: 1.3)))
        #expect(world.ducks.map(\.snowOnHead) == [3, 0, 0])
        for _ in 0..<(20 * 60) {
            world.run(1.0 / 60)
            #expect(world.snowballs.isEmpty && world.ducks[1].snowOnHead == 0 && world.ducks[2].snowOnHead == 0)
        }
        #expect(world.ducks[0].snowOnHead == 0)
        #expect(world.isCalm)
    }

    @Test func wakes() {
        var world = winter(chicks: 1, x: 400)
        world.sleep()
        world.run(10)
        let events = hit(&world)
        #expect(world.ducks[0].feel.sleepiness < 0.3)
        #expect(world.ducks[0].snowOnHead > 0)
        #expect(events.contains { if case .startled = $0 { true } else { false } })
    }

    @Test func nobodyMindsOnTheBack() {
        for state in [Duck.State.dizzy, .tipped(since: 1.3)] {
            var world = winter(x: 400)
            world.ducks[0].state = state
            world.ducks[0].timer = 3
            _ = hit(&world)
            #expect(world.ducks[0].snowOnHead == 0)
            #expect(world.balls.isEmpty)
        }
    }

    @Test func chickGetsOffFirst() {
        var world = winter(chicks: 3, x: 400)
        for duck in world.ducks { world.setStays(duck.id, false) }
        world.mood = .cuddly
        world.run(20)
        #expect(world.ducks[3].onBack)
        world.hit(0, radius: 3, fromLeft: true, byUser: true)
        #expect(!world.ducks[3].onBack)
    }
}

@Suite struct BallPictureTests {
    @Test func everySizeAndTurn() {
        for size in 1...12 {
            for turn in 0..<8 {
                let parts: [BallLook.Part] = [
                    .plain, .middle(arms: 4, hasButtons: true), .head(eyes: 4, hasNose: true, hat: 16),
                    .head(eyes: nil, hasNose: false, hat: nil),
                ]
                for part in parts {
                    let look = BallLook(radius: CGFloat(size) / 2, turn: CGFloat(turn) * .pi / 4, part: part)
                    let rows = Sprites.ball(look)
                    #expect(rows.allSatisfy { $0.count == rows[0].count && $0.count % 2 == 1 })
                    #expect(rows.last!.contains { $0 != "." })
                }
            }
        }
    }

    @Test func snowLeavesTheFaceFree() {
        for kind in [Kind.mama, .chick] {
            let grid = Sprites.grid(kind, .sit)
            let snowy = Sprites.snowy(grid, kind, layers: 3)
            #expect(snowy.count == grid.count + 1)
            let face = Set([0xF58A2C, 0x33241C])
            for (y, row) in grid.enumerated() {
                for (x, color) in row.enumerated() where face.contains(color) { #expect(snowy[y + 1][x] == color) }
            }
            #expect(snowy.flatMap { $0 }.contains(0xFFFFFF))
        }
    }
}
