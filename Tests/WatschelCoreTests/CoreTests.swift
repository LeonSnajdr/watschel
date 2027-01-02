#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation
import Testing

@testable import WatschelCore

private let screen = CGRect(x: 0, y: 70, width: 1440, height: 800)

private func build(_ windows: [WindowInfo], screens: [CGRect] = [screen]) -> [Platform] {
    platforms(windows: windows, screens: screens.map { ScreenInfo(area: $0) }, headroom: 60, minWidth: 60)
}

private func window(_ id: Int, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> WindowInfo {
    WindowInfo(id: id, frame: CGRect(x: x, y: y, width: width, height: height))
}

extension World {
    /// Runs at 30 frames per second and collects events.
    @discardableResult
    fileprivate mutating func run(_ seconds: Double, _ platforms: [Platform]) -> [Event] {
        (0..<Int(seconds * 30)).flatMap { _ in tick(1.0 / 30, platforms: platforms) }
    }
}

private func family(chicks: Int = 0, seed: UInt64 = 1, on platforms: [Platform]) -> World {
    var world = World(seed: seed)
    world.setChicks(chicks)
    world.hold(world.ducks[0].id, x: 400, y: 600)
    world.drop(world.ducks[0].id)
    world.run(6, platforms)
    return world
}

@Suite struct PlatformTests {
    @Test func floorExistsWithoutWindows() {
        #expect(build([]) == [Platform(id: -1, minX: 0, maxX: 1440, y: 70, originX: 0)])
    }

    @Test func frontWindowSplitsEdge() {
        let edges = build([window(1, 300, 200, 200, 400), window(2, 100, 100, 800, 300)]).filter { $0.id == 2 }
        #expect(edges.map(\.minX) == [100, 500])
        #expect(edges.map(\.maxX) == [300, 900])
    }

    @Test func maximisedWindowIsNoPlatform() {
        #expect(build([window(1, 0, 70, 1440, 800)]).count == 1)
    }

    @Test func coveredWindowIsNoPlatform() {
        #expect(build([window(1, 0, 70, 1440, 800), window(2, 100, 100, 500, 300)]).count == 1)
    }

    @Test func frontWindowJustAboveLeavesNoRoom() {
        #expect(build([window(1, 100, 410, 800, 200), window(2, 100, 100, 800, 300)]).allSatisfy { $0.id != 2 })
    }

    /// Used to double the work with every window.
    @Test func manyOverlappingWindows() {
        let windows = (0..<40).map { window($0, CGFloat($0) * 5, 100 + CGFloat($0), 600, 300) }
        #expect(build(windows).contains { $0.id == 0 })
    }

    @Test func windowAcrossTwoScreens() {
        let second = CGRect(x: 1440, y: 0, width: 1000, height: 900)
        let edges = build([window(1, 1200, 200, 600, 300)], screens: [screen, second])
        #expect(edges.filter { $0.id == 1 }.map(\.width) == [240, 360])
        #expect(edges.filter { $0.id < 0 }.count == 2)
    }
}

@Suite struct WorldTests {
    @Test func duckLandsOnWindowRidesAndFalls() {
        let before = build([window(1, 200, 200, 500, 250)])
        var world = family(on: before)
        world.ducks.first.map { world.nap($0.id) }
        #expect(world.ducks[0].body.platformID == 1)
        let x = world.ducks[0].body.x

        world.run(0.1, build([window(1, 260, 230, 500, 250)]))
        #expect(world.ducks[0].body.x == x + 60)
        #expect(world.ducks[0].body.y == 480)

        world.run(0.2, build([]))
        #expect(world.ducks[0].body.platformID == nil)
        world.run(5, build([]))
        #expect(world.ducks[0].body.y == 70)
    }

    @Test func fallsWhenWindowShrinksAway() {
        var world = family(on: build([window(1, 200, 200, 500, 250)]))
        world.nap(world.ducks[0].id)
        world.run(5, build([window(1, 200, 200, 100, 250)]))
        #expect(world.ducks[0].body.platformID == -1)
    }

    @Test func wakingUpDoesNotTeleport() {
        var world = family(on: build([]))
        world.call(toFloor: -1)
        _ = world.tick(50_000, platforms: build([]))
        #expect(world.ducks[0].body.platformID == nil, "still in the middle of the hop")
    }

    @Test func returnsAfterDisplayIsUnplugged() {
        let second = CGRect(x: 1440, y: 0, width: 1000, height: 900)
        var world = family(on: build([], screens: [screen, second]))
        world.hold(world.ducks[0].id, x: 2000, y: 300)
        world.drop(world.ducks[0].id)
        world.run(3, build([]))
        #expect(screen.minX...screen.maxX ~= world.ducks[0].body.x)
        #expect(world.ducks[0].body.y == 70)
    }

    @Test func chicksFollowMamaToAnotherPlatform() {
        let edges = build([window(1, 200, 200, 700, 250)])
        var world = family(chicks: 5, on: edges)
        world.run(10, edges)
        world.call(toFloor: -1)
        world.nap(world.ducks[0].id)
        world.run(1, edges)
        world.nap(world.ducks[0].id)
        world.run(12, edges)
        #expect(world.ducks.allSatisfy { $0.body.platformID == -1 })
    }

    @Test(arguments: [false, true]) func chicksRunToMamaInsteadOfFlying(cuddly: Bool) {
        let edges = build([window(1, 100, 200, 400, 250)])
        var world = family(chicks: 3, on: edges)
        world.run(10, edges)
        if cuddly { world.mood = .cuddly }
        // Mama is carried far away, down to the floor.
        world.hold(world.ducks[0].id, x: 1300, y: 75)
        world.drop(world.ducks[0].id)
        for _ in 0..<(20 * 30) {
            world.nap(world.ducks[0].id)
            let before = world.ducks
            world.run(1.0 / 30, edges)
            for (old, new) in zip(before, world.ducks).dropFirst() where new.body.platformID == nil && !new.onBack {
                #expect(abs(new.body.x - old.body.x) < 3, "only the last bit is hopped")
            }
        }
        #expect(world.ducks.allSatisfy { $0.body.platformID == -1 && abs($0.body.x - 1300) < 200 })
    }

    @Test(arguments: 0..<20 as Range<UInt64>) func breadIsEatenOrDisappears(seed: UInt64) {
        let edges = build([window(1, 200, 200, 500, 250)])
        var world = family(chicks: 3, seed: seed, on: edges)
        world.feed()
        #expect(world.bread.count == 3)
        #expect(world.run(31, edges).contains(.munch))
        #expect(world.bread.isEmpty)
    }

    @Test func sleepingFamilyGathersAndWakesForBread() {
        let edges = build([])
        var world = family(chicks: 3, on: edges)
        world.sleep()
        world.run(20, edges)
        #expect(world.ducks.allSatisfy { $0.isAsleep })
        world.feed()
        #expect(world.run(20, edges).contains(.munch))
    }

    @Test func hopsBackToEdgeUnlessTooFarBelow() {
        let edges = build([window(1, 200, 100, 500, 400)])
        for (y, platform) in [(350, 1), (150, -1)] as [(CGFloat, Int)] {
            var world = family(on: edges)
            world.hold(world.ducks[0].id, x: 400, y: y)
            world.drop(world.ducks[0].id)
            world.run(1.5, edges)
            #expect(world.ducks[0].body.platformID == platform)
        }
    }

    @Test func pettingFromTheMenuDoesNotEndNap() {
        var world = family(on: build([]))
        world.nap(world.ducks[0].id)
        world.run(10, build([]))
        world.pet(world.ducks[0].id)
        let events = world.run(5, build([]))
        #expect(world.ducks[0].isAsleep)
        #expect(!events.contains(.quack(.mama)))
    }

    /// Ducks behind a full-screen film are only looked at once a second.
    @Test(arguments: [1.0 / 60, 1.0 / 10, 1]) func napsLastTwoMinutesAtAnyRate(step: Double) {
        var world = family(on: build([]))
        world.nap(world.ducks[0].id)
        for _ in 0..<Int(115 / step) { _ = world.tick(step, platforms: build([])) }
        #expect(world.ducks[0].isAsleep)
        for _ in 0..<Int(8 / step) { _ = world.tick(step, platforms: build([])) }
        #expect(!world.ducks[0].isAsleep)
    }

    @Test func napSurvivesCarrying() {
        var world = family(on: build([]))
        world.nap(world.ducks[0].id)
        world.run(10, build([]))
        for i in 0..<60 {
            world.hold(world.ducks[0].id, x: 400 + CGFloat(i), y: 80 + CGFloat(i))
            world.run(1.0 / 30, build([]))
        }
        world.drop(world.ducks[0].id)
        world.run(5, build([]))
        #expect(world.ducks[0].isAsleep)
    }

    @Test func nappingMamaWakesForBread() {
        var world = family(on: build([]))
        world.nap(world.ducks[0].id)
        world.feed()
        #expect(world.run(15, build([])).contains(.munch))
    }

    @Test func wakesRightAfterFallingAsleep() {
        var world = family(on: build([]))
        world.sleep()
        world.run(0.1, build([]))
        world.wake()
        world.run(0.1, build([]))
        #expect(world.ducks[0].pose != .sleep)
    }

    @Test func atMostSixPiecesOfBread() {
        var world = family(on: build([]))
        for _ in 0..<5 { world.feed() }
        #expect(world.bread.count == 6)
    }

    @Test func breadFallsFast() {
        var world = family(on: build([]))
        world.feed()
        world.run(0.7, build([]))
        #expect(world.bread.allSatisfy { $0.body.y == 70 })
    }

    @Test(arguments: [0, 1440] as [CGFloat], [false, true]) func chicksDoNotStackAtTheEdge(x: CGFloat, sleeping: Bool) {
        var world = World(seed: 1)
        world.setChicks(5)
        world.setStays(world.ducks[0].id, true)
        world.hold(world.ducks[0].id, x: x, y: 100)
        world.drop(world.ducks[0].id)
        if sleeping { world.sleep() }
        world.run(30, build([]))
        let places = world.ducks.map(\.body.x).sorted()
        #expect(zip(places, places.dropFirst()).allSatisfy { $1 - $0 > 10 })
    }

    @Test func stayingDuckReachesItsBread() {
        for seed in 0..<20 as Range<UInt64> {
            let floor = build([])
            var world = family(seed: seed, on: floor)
            world.setStays(world.ducks[0].id, true)
            world.feed(world.ducks[0].id, pieces: 1)
            #expect(world.run(5, floor).contains(.munch))
        }
    }

    @Test func calmMeansNothingMoves() {
        var world = World(seed: 7)
        world.setChicks(2)
        let floor = platforms(windows: [], screens: [ScreenInfo(area: screen)], headroom: 66, minWidth: 90)
        #expect(!world.isCalm)
        var calm = 0
        for _ in 0..<3000 {
            let before = world.ducks.map(\.body.x)
            let wasCalm = world.isCalm
            _ = world.tick(1.0 / 30, platforms: floor)
            guard wasCalm, world.isCalm else { continue }
            calm += 1
            #expect(world.ducks.map(\.body.x) == before)
        }
        #expect(calm > 300)
        world.feed()
        #expect(!world.isCalm)
    }

    @Test func stayingDuckDoesNotMove() {
        var world = World(seed: 3)
        world.setChicks(0)
        world.run(3, build([]))
        let duck = world.ducks[0]
        world.setStays(duck.id, true)
        world.run(2, build([]))
        let x = world.ducks[0].body.x
        world.run(120, build([]))
        #expect(world.ducks[0].body.x == x)
    }

    /// Random windows for several minutes: ducks never leave the screen or sink below the floor.
    @Test(arguments: 0..<10 as Range<UInt64>) func neverGetsLost(seed: UInt64) {
        var random = SeededRandom(state: seed)
        var world = family(chicks: 4, seed: seed, on: build([]))
        for _ in 0..<40 {
            let windows = (1...4).map {
                window($0, .random(in: -200...1300, using: &random), .random(in: 0...600, using: &random), 500, 250)
            }
            world.run(4, build(windows))
            for duck in world.ducks {
                #expect(screen.minX...screen.maxX ~= duck.body.x)
                #expect(duck.body.y >= 70)
            }
        }
    }
}

@Suite struct SpriteTests {
    @Test(arguments: [Kind.mama, .chick], [Pose.stand, .step, .sit, .sleep, .happy, .flap, .yawn])
    func rowsHaveEqualLength(kind: Kind, pose: Pose) {
        let rows = Sprites.pixels(kind, pose)
        #expect(Set(rows.map(\.count)).count == 1)
        #expect(Set(rows.joined()).isSubset(of: Set(".wsobdecm")))
    }
}
