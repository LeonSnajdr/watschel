import Foundation
import Testing
@testable import WatschelCore

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return calendar
}()

private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

@Suite struct OccasionTests {
    private func occasion(_ date: Date, _ days: [SpecialDay] = []) -> Occasion? {
        Occasion(at: date, days: days, calendar: calendar)
    }

    @Test func comesBackEveryYear() {
        let days = [SpecialDay(occasion: .birthday, month: 5, day: 14)]
        #expect(occasion(date(2027, 5, 14, 0), days) == .birthday)
        #expect(occasion(date(2031, 5, 14, 23, 59), days) == .birthday)
        #expect(occasion(date(2027, 5, 15, 0), days) == nil)
    }

    @Test func leapDay() {
        let days = [SpecialDay(occasion: .anniversary, month: 2, day: 29)]
        #expect(occasion(date(2027, 2, 28), days) == .anniversary)
        #expect(occasion(date(2028, 2, 28), days) == nil)
        #expect(occasion(date(2028, 2, 29), days) == .anniversary)
    }

    @Test func newYearLastsUntilOne() {
        #expect(occasion(date(2026, 12, 31, 0, 30)) == nil)
        #expect(occasion(date(2026, 12, 31, 12)) == .newYear)
        #expect(occasion(date(2027, 1, 1, 0, 59)) == .newYear)
        #expect(occasion(date(2027, 1, 1, 1)) == nil)
        #expect(occasion(date(2026, 12, 31), [SpecialDay(occasion: .birthday, month: 12, day: 31)]) == .birthday)
    }

    @Test func nightBeginsLaterOnNewYear() {
        #expect(DayPhase(date(2026, 12, 31, 22), calendar: calendar).isNight)
        #expect(!DayPhase(date(2026, 12, 31, 23), isLate: true, calendar: calendar).isNight)
        #expect(!DayPhase(date(2027, 1, 1, 0, 59), isLate: true, calendar: calendar).isNight)
        #expect(!DayPhase(date(2027, 1, 1, 7), calendar: calendar).isNight)
        #expect(DayPhase(date(2027, 1, 1, 1), calendar: calendar).isNight)
    }

    @Test func moods() {
        func mood(_ hour: Int, _ minute: Int) -> Mood {
            let date = date(2027, 1, 5, hour, minute)
            return Mood(at: date, isNight: DayPhase(date, calendar: calendar).isNight, calendar: calendar)
        }
        #expect(mood(21, 29) == .awake)
        #expect(mood(21, 30) == .tired)
        #expect(mood(21, 50) == .cuddly)
        #expect(mood(3, 0) == .cuddly)
        #expect(mood(7, 0) == .awake)
    }
}

private let floor = [Platform(id: -1, minX: 24, maxX: 1416, y: 70, originX: 0)]

private func family(_ chicks: Int = 3, seed: UInt64 = 1, x: CGFloat = 700, on platforms: [Platform] = floor) -> World {
    var world = World(seed: seed)
    world.setChicks(chicks)
    for duck in world.ducks {
        world.hold(duck.id, x: x, y: 400)
        world.drop(duck.id)
    }
    world.run(10, platforms)
    return world
}

extension World {
    @discardableResult
    fileprivate mutating func run(_ seconds: Double, _ platforms: [Platform] = floor, each: (World) -> Void = { _ in })
        -> [Event]
    {
        (0..<Int(seconds * 30)).flatMap { _ in
            let events = tick(1.0 / 30, platforms: platforms)
            each(self)
            return events
        }
    }
}

@Suite struct EveningTests {
    @Test(arguments: 1...5) func chicksCuddleUp(chicks: Int) {
        var world = family(chicks)
        world.mood = .cuddly
        world.run(60)
        let mama = world.ducks[0].body
        for chick in world.ducks.dropFirst() { #expect(abs(chick.body.x - mama.x) < 110) }
        #expect(world.ducks.filter(\.onBack).count == (chicks >= 2 ? 1 : 0))
        if chicks >= 2 { #expect(world.ducks.last!.body.y == 90) }
        // Nobody sits inside somebody else.
        let places = world.ducks.filter { !$0.onBack }.map(\.body.x).sorted()
        #expect(zip(places, places.dropFirst()).allSatisfy { $1 - $0 > 20 })

        world.sleep()
        world.run(12)
        #expect(world.ducks.allSatisfy { $0.isAsleep })
        #expect(world.isCalm)
    }

    @Test func cuddlesAtTheEndOfAnEdge() {
        var world = family(x: 30)
        world.mood = .cuddly
        world.run(60)
        let places = world.ducks.filter { !$0.onBack }.map(\.body.x).sorted()
        #expect(zip(places, places.dropFirst()).allSatisfy { $1 - $0 > 20 })
    }

    @Test func getsOffInTheMorningAndForBread() {
        var world = family()
        world.mood = .cuddly
        world.run(60)
        world.feed()
        world.run(0.5)
        #expect(!world.ducks[3].onBack)
        world.run(60)
        #expect(world.ducks[3].onBack)
        world.mood = .awake
        world.run(3)
        #expect(world.ducks.allSatisfy { !$0.onBack && $0.body.y == 70 })
    }

    @Test func chickOnBackCanBeTakenAway() {
        var world = family()
        world.mood = .cuddly
        world.run(60)
        world.hold(world.ducks[3].id, x: 100, y: 300)
        world.run(1)
        #expect(world.ducks[3].body.x == 100)
        world.hold(world.ducks[0].id, x: 900, y: 500)
        world.run(3)
        #expect(!world.ducks[3].onBack)
    }

    @Test func onlyOneOnTheBack() {
        var world = family(3)
        world.mood = .cuddly
        world.run(60)
        world.setChicks(5)
        world.run(60)
        #expect(world.ducks.map(\.onBack) == [false, false, false, false, false, true])
    }

    @Test func fiveChicksAtTheEnd() {
        var world = family(5, x: 30)
        world.mood = .cuddly
        world.run(90)
        #expect(world.ducks[5].onBack)
    }

    @Test func yawnsWhenTired() {
        var world = family()
        var yawned = Set<Int>()
        world.run(60) { for duck in $0.ducks where duck.yawn != nil { yawned.insert(duck.id) } }
        #expect(yawned.isEmpty)
        world.mood = .tired
        world.run(120) { for duck in $0.ducks where duck.yawn != nil { yawned.insert(duck.id) } }
        #expect(yawned.count == 4)
    }
}

@Suite struct CelebrationTests {
    @Test func cakeStandsBesideMama() {
        var world = family()
        world.occasion = .birthday
        world.run(30)
        let cake = world.treat
        #expect(cake?.body.y == 70)
        let events = { world.celebrate(); return world.run(1) }()
        #expect(events.contains { if case .confetti = $0 { true } else { false } })
        #expect(world.treat?.isLit == false)
        world.run(65)
        #expect(world.treat?.isLit == true)
        world.occasion = nil
        #expect(world.treat == nil)
    }

    @Test func cakeFallsWhenItsWindowCloses() {
        let window = Platform(id: 5, minX: 500, maxX: 900, y: 400, originX: 476)
        var world = family(on: floor + [window])
        world.occasion = .birthday
        world.run(1, floor + [window])
        world.hold(world.ducks[0].id, x: 700, y: 420)
        world.drop(world.ducks[0].id)
        world.occasion = nil
        world.occasion = .birthday
        world.run(4, floor + [window])
        world.run(4)
        #expect(world.treat?.body.y == 70)
    }
}

@Suite struct SnowTests {
    private let window = WindowInfo(id: 5, frame: CGRect(x: 100, y: 100, width: 600, height: 300))

    private func snowy() -> Snow {
        var snow = Snow()
        for _ in 0..<1200 { _ = snow.fall(1, on: [window], rate: 1) }
        return snow
    }

    @Test func growsAndStops() {
        let snow = snowy()
        #expect(snow.height(5, at: 400) > 5)
        #expect(snow.height(5, at: 400) < 14)
        #expect(snow.profile(5, from: 100, to: 700).steps.count == 200)
        #expect(snow.profile(5, from: 400, to: 500).steps.count == 33)
    }

    @Test func slidesOffWhenTheWindowMoves() {
        var snow = snowy()
        var slides = 0
        for i in 1...20 {
            let moved = WindowInfo(id: 5, frame: window.frame.offsetBy(dx: CGFloat(i) * 5, dy: 0))
            slides += snow.fall(1.0 / 30, on: [moved], rate: 1).count
        }
        #expect(slides > 3)
        #expect(snow.profile(5, from: 200, to: 800).steps.allSatisfy { $0 == 0 })
    }

    @Test func mouseWipesOnlyWhatIsVisible() {
        var snow = snowy()
        let edge = [Platform(id: 5, minX: 424, maxX: 676, y: 400, originX: 100)]
        let puffs = snow.sweep(from: CGPoint(x: 100, y: 404), to: CGPoint(x: 600, y: 404), platforms: edge)
        #expect(!puffs.isEmpty)
        #expect(snow.height(5, at: 500) == 0)
        #expect(snow.height(5, at: 300) > 5)
        #expect(snow.sweep(from: CGPoint(x: 100, y: 300), to: CGPoint(x: 600, y: 300), platforms: edge).isEmpty)
    }

    @Test func resizingAndClosing() {
        var snow = snowy()
        _ = snow.fall(0, on: [WindowInfo(id: 5, frame: CGRect(x: 100, y: 100, width: 90, height: 300))], rate: 1)
        #expect(snow.profile(5, from: 0, to: 900).steps.count == 30)
        _ = snow.fall(0, on: [], rate: 1)
        #expect(snow.profile(5, from: 0, to: 900).steps.isEmpty)
    }

    @Test func ducksLeaveTracks() {
        var world = family(0)
        world.hasSnow = true
        world.grounds = [WindowInfo(id: -1, frame: CGRect(x: 0, y: 0, width: 1440, height: 70))]
        world.setStays(world.ducks[0].id, true)
        for _ in 0..<400 { _ = world.tick(1, platforms: floor) }
        #expect(world.snow.height(-1, at: world.ducks[0].body.x) <= 3)
    }

    @Test(arguments: 0...5) func buildsASnowman(chicks: Int) {
        var world = family(chicks)
        world.hasSnow = true
        #expect(world.canBuildSnowman)
        world.buildSnowman()
        var seconds = 0
        while world.balls.isEmpty, seconds < 120 { world.run(1); seconds += 1 }
        #expect(world.snowman == nil)
        #expect(world.balls.map { ($0.radius * 2).rounded() } == [10, 8, 6])
        #expect(world.balls[0].finished != nil)
        // Nobody hides it.
        let middle = world.balls[0].body.x
        #expect(world.ducks.allSatisfy { abs($0.body.x - middle) > 30 })
        world.run(10)
        #expect(world.isCalm || world.ducks.contains { if case .walk = $0.state { true } else { false } })
        for _ in 0..<1900 { _ = world.tick(1, platforms: floor) }
        #expect(world.balls.isEmpty)
    }

    @Test func snowmanNeedsRoomAndPeace() {
        let short = [Platform(id: 5, minX: 600, maxX: 750, y: 400, originX: 580)]
        var world = family(on: floor + short)
        world.hasSnow = true
        world.hold(world.ducks[0].id, x: 700, y: 410)
        world.drop(world.ducks[0].id)
        world.run(4, floor + short)
        world.buildSnowman()
        world.run(8, floor + short)
        #expect(world.snowman?.body.y == 70)
        world.feed()
        let events = world.run(1, floor + short)
        #expect(world.snowman == nil)
        #expect(events.contains { if case .puff = $0 { true } else { false } })
    }

    /// Mama has to stay, so the only chick builds and needs a while to arrive.
    @Test(arguments: [false, true]) func builderComesFromFarAway(fromSameWindow: Bool) {
        let left = Platform(id: 5, minX: 24, maxX: 400, y: 400, originX: 0)
        let right = Platform(id: 5, minX: 600, maxX: 1416, y: 400, originX: 0)
        let edges = fromSameWindow ? [left, right] + floor : floor + [right]
        var world = family(1, on: edges)
        world.scale = 0.5
        world.hasSnow = true
        func put(_ i: Int, _ x: CGFloat, _ y: CGFloat) {
            world.hold(world.ducks[i].id, x: x, y: y)
            world.drop(world.ducks[i].id)
        }
        put(0, 1300, 410)
        world.run(3, edges)
        world.setStays(world.ducks[0].id, true)
        put(1, 50, fromSameWindow ? 410 : 80)
        world.run(0.5, edges)
        world.buildSnowman()
        world.run(70, edges)
        #expect(world.balls.count == 3)
    }

    @Test func carriedBuilderDoesNotLeaveABall() {
        var world = family()
        world.hasSnow = true
        world.buildSnowman()
        world.run(6)
        world.hold(world.ducks[0].id, x: 100, y: 500)
        world.run(1)
        #expect(world.snowman == nil)
        world.hasSnow = false
        #expect(!world.canBuildSnowman)
    }

    @Test func nobodyThrowsAtItself() {
        var world = family(0)
        world.hasSnow = true
        world.throwSnowball()
        #expect(world.snowballs.isEmpty)
        #expect(!world.canThrow(world.ducks[0].id))
    }

    @Test func snowballHits() {
        var world = family(3)
        world.hasSnow = true
        world.throwSnowball()
        #expect(world.snowballs.count == 1)
        let events = world.run(1.5)
        #expect(events.contains { if case .puff = $0 { true } else { false } })
        #expect(world.snowballs.isEmpty)
    }

    @Test func coveredEdgeStopsBuilding() {
        var world = family()
        world.hasSnow = true
        world.buildSnowman()
        while world.snowman?.balls.first?.isPlaced != true { world.run(0.1) }
        let middle = world.snowman!.body.x
        let narrow = [Platform(id: -1, minX: middle - 1, maxX: middle + 1, y: 70, originX: 0)]
        var most = 0
        world.run(20, narrow) { most = max(most, $0.snowman?.balls.count ?? 0) }
        #expect(most <= 3)
        #expect(world.snowman == nil)
    }

    @Test func snowEndsWhileBuilding() {
        var world = family(0)
        world.hasSnow = true
        world.buildSnowman()
        while world.ducks[0].state.isPush == false { world.run(0.1) }
        world.hasSnow = false
        world.sleep()
        world.run(10)
        #expect(world.isCalm)
    }

    @Test func noSnowmanAtBedtime() {
        var world = family()
        world.hasSnow = true
        world.mood = .cuddly
        #expect(!world.canBuildSnowman)
        world.buildSnowman()
        world.mood = .awake
        world.run(20)
        #expect(world.snowman == nil)
    }

    @Test func nobodyHasToBuild() {
        var world = family()
        world.hasSnow = true
        world.buildSnowman()
        while !world.ducks.contains(where: \.state.isPush) { world.run(0.1) }
        for duck in world.ducks { world.setStays(duck.id, true) }
        world.run(1)
        #expect(world.snowman == nil)
        #expect(!world.canBuildSnowman)
    }

    @Test func growsWithTheDucks() {
        var world = family()
        world.hasSnow = true
        world.buildSnowman()
        while (world.snowman?.balls.count { $0.isPlaced } ?? 0) < 2 { world.run(0.1) }
        #expect(world.snowman!.balls[1].lift == 30)
        world.scale = 1.5
        #expect(world.snowman!.balls[1].lift == 45)
    }

    @Test func fullSnowNeedsNoDrawing() {
        var snow = snowy()
        let version = snow.version
        for _ in 0..<100 { _ = snow.fall(1, on: [window], rate: 1) }
        #expect(snow.version == version)
    }
}

@Suite struct ChaosTests {
    /// Everything at once, for a simulated hour per seed.
    @Test(arguments: 1...8 as ClosedRange<UInt64>) func nothingBreaks(seed: UInt64) {
        var random = SeededRandom(state: seed)
        var world = family(Int(seed) % 6, seed: seed)
        var window = CGRect(x: 300, y: 200, width: 500, height: 300)
        var hasWindow = true
        for _ in 0..<(20 * 60 * 30) {
            let duck = world.ducks.randomElement(using: &random)!.id
            switch Int.random(in: 0..<3000, using: &random) {
            case 0: world.occasion = Occasion.allCases.randomElement(using: &random)
            case 1: world.occasion = nil
            case 2: world.mood = [.awake, .tired, .cuddly].randomElement(using: &random)!
            case 3: world.sleeping ? world.wake() : world.sleep()
            case 4, 5: world.buildSnowman()
            case 6: world.throwSnowball(duck)
            case 7: world.hasSnow.toggle()
            case 8: world.feed()
            case 9: world.setChicks(.random(in: 0...5, using: &random))
            case 10: world.pet(duck)
            case 11: world.celebrate()
            case 12: world.setStays(duck, Bool.random(using: &random))
            case 13: hasWindow.toggle()
            case 14: window.origin.x = .random(in: -200...1200, using: &random)
            case 15: window.size.width = .random(in: 100...900, using: &random)
            case 16: world.hold(duck, x: .random(in: -50...1500, using: &random), y: .random(in: 0...900, using: &random))
            case 17: for duck in world.ducks { world.drop(duck.id) }
            case 18: world.nap(duck)
            case 19: world.call(toFloor: -1)
            case 20...60: _ = world.press(duck)
            case 61...120: world.release(duck)
            case 121...160: for _ in 0..<20 { world.stroke(duck, by: .random(in: -20...20, using: &random), in: 0.03) }
            case 161: world.isNight.toggle()
            case 162: world.scale = [0.5, 1, 2].randomElement(using: &random)!
            case 163...200:
                let edge = world.platforms.randomElement(using: &random) ?? floor[0]
                _ = world.grab(nil, at: CGPoint(x: .random(in: edge.minX...edge.maxX, using: &random), y: edge.y + 5))
            case 201...240:
                if let ball = world.balls.randomElement(using: &random) { _ = world.grab(ball.id, at: ball.body.feet) }
            case 241...400:
                if let ball = world.balls.randomElement(using: &random), Bool.random(using: &random) {
                    world.drag(to: CGPoint(x: ball.body.x, y: ball.body.y + 70))
                } else {
                    world.drag(to: CGPoint(x: .random(in: -100...1500, using: &random), y: .random(in: 0...900, using: &random)))
                }
            case 401...440:
                world.letGo(speed: CGPoint(x: .random(in: -3000...3000, using: &random), y: .random(in: -2000...2000, using: &random)))
            case 441...460: world.letGo()
            default: break
            }
            let windows = hasWindow ? [WindowInfo(id: 1, frame: window)] : []
            let screen = CGRect(x: 0, y: 70, width: 1440, height: 800)
            let edges = platforms(windows: windows, screens: [screen], headroom: 66, minWidth: 90, inset: 24)
            world.grounds = windows + [WindowInfo(id: -1, frame: CGRect(x: 0, y: 69, width: 1440, height: 1))]
            _ = world.tick(1.0 / 30, platforms: edges)
            #expect(world.balls.count <= 12)
            for ball in world.balls {
                #expect(ball.body.x.isFinite && ball.body.y.isFinite && ball.radius <= 6.001)
                #expect(ball.below == nil || world.balls.contains { $0.id == ball.below })
            }
            for duck in world.ducks {
                #expect(duck.body.x.isFinite && duck.body.y.isFinite && duck.body.y >= 0)
                if case .held = duck.state { continue }
                if duck.onBack, duck.body.platformID != nil { #expect(abs(duck.body.x - world.ducks[0].body.x) < 40) }
            }
            if let snowman = world.snowman { #expect(snowman.balls.count <= 3) }
        }
        for duck in world.ducks { world.drop(duck.id) }
        world.letGo()
        world.wake()
        world.run(40)
        #expect(world.ballsAreCalm)
        #expect(world.ducks.allSatisfy { $0.body.platformID != nil || $0.state.isHop })
    }
}

extension Duck.State {
    fileprivate var isPush: Bool { if case .push = self { true } else { false } }
    fileprivate var isHop: Bool { if case .hop = self { true } else { false } }
}
