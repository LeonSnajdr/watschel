import Foundation
import Testing

@testable import WatschelCore

@Suite struct ForesightTests {
    private let frame = CGRect(x: 100, y: 100, width: 600, height: 300)

    /// How far beside the window everything is, if a picture takes 1/60 of a second.
    private func error(ahead: TimeInterval, _ place: (TimeInterval) -> CGFloat) -> CGFloat {
        var foresight = Foresight()
        var worst: CGFloat = 0
        for i in 0..<240 {
            let time = Double(i) / 60
            let window = WindowInfo(id: 1, frame: frame.offsetBy(dx: place(time).rounded(), dy: 0))
            let seen = foresight.look([window], at: time, ahead: ahead)[0].frame.minX
            worst = max(worst, abs(seen - frame.minX - place(time + 1.0 / 60)))
        }
        return worst
    }

    @Test func staysOnTheWindow() {
        let swing = { (time: TimeInterval) in 150 * CGFloat(1 - cos(time * 5)) }
        #expect(error(ahead: 0, swing) > 11)
        #expect(error(ahead: 1.0 / 60, swing) < 4)
    }

    @Test func knowsHowWrongItIs() {
        func slack(_ seconds: Double, still: Double = 0, _ place: (TimeInterval) -> CGFloat) -> CGFloat {
            var foresight = Foresight()
            var worst: CGFloat = 0
            for i in 0..<Int((seconds + still) * 60) {
                let time = Double(i) / 60
                let window = WindowInfo(id: 1, frame: frame.offsetBy(dx: place(min(time, seconds)).rounded(), dy: 0))
                _ = foresight.look([window], at: time, ahead: 1.0 / 60)
                worst = time > seconds + 0.5 ? 0 : max(worst, foresight.slack[1]?.width ?? 0)
                if time > seconds + 0.5 { #expect(foresight.slack[1] == nil) }
            }
            return worst
        }
        #expect(slack(1) { _ in 0 } == 0)
        #expect(slack(1) { 60 * $0 } < 3)
        #expect(slack(1, still: 1) { 70 * sin($0 * 21) } == 0)
        #expect(slack(1) { 70 * sin($0 * 21) } > 20)
    }

    @Test func restsAndJumps() {
        var foresight = Foresight()
        let window = WindowInfo(id: 1, frame: frame)
        for i in 0..<10 { #expect(foresight.look([window], at: Double(i) / 60, ahead: 1.0 / 60) == [window]) }
        // To the other half of the screen, and smaller.
        let far = WindowInfo(id: 1, frame: frame.offsetBy(dx: 900, dy: 0))
        #expect(foresight.look([far], at: 10.0 / 60, ahead: 1.0 / 60) == [far])
        let small = WindowInfo(id: 1, frame: CGRect(x: 1000, y: 100, width: 500, height: 300))
        #expect(foresight.look([small], at: 11.0 / 60, ahead: 1.0 / 60) == [small])
        #expect(foresight.look([small], at: 1, ahead: 1.0 / 60) == [small])
    }

    /// What macOS tells while a window goes into the Dock.
    @Test(arguments: [false, true]) func nobodyStandsOnAWarpedWindow(isPulled: Bool) {
        var foresight = Foresight()
        func look(_ i: Int, _ frame: CGRect) -> Int {
            foresight.look([WindowInfo(id: 1, frame: frame)], at: Double(i) / 60, isPulled: isPulled, ahead: 0).count
        }
        #expect(look(0, frame) == 1)
        for i in 50...60 { #expect(look(i, CGRect(x: 100, y: 100, width: 540 + i, height: 300)) == 1) }
        for i in 61...80 {
            #expect(look(i, CGRect(x: 100, y: 100 - (i - 60) * 10, width: 660 - i, height: 300)) == (isPulled ? 1 : 0))
        }
    }

    @Test func nobodyStandsOnAWindowThatComesOut() {
        var foresight = Foresight()
        func look(_ i: Int, _ frame: CGRect?) -> Int {
            foresight.look(frame.map { [WindowInfo(id: 1, frame: $0)] } ?? [], at: Double(i) / 60, ahead: 0).count
        }
        _ = look(0, nil)
        _ = look(1, CGRect(x: 700, y: 20, width: 130, height: 120))
        for i in 2...25 { #expect(look(i, CGRect(x: 700 - i * 20, y: 20, width: 130 + i * 20, height: 300)) == 0) }
        for i in 26...40 { _ = look(i, frame) }
        #expect(look(41, frame) == 1)
    }

    /// Nothing falls from a window that only got a side bar, or with changes far apart.
    @Test func otherAnimationsAreHarmless() {
        var foresight = Foresight()
        for i in 0..<60 {
            let wider = WindowInfo(id: 1, frame: CGRect(x: 100, y: 100, width: 600 + i, height: 300))
            #expect(foresight.look([wider], at: Double(i) / 60, ahead: 0).count == 1)
        }
        for i in 0..<10 {
            let other = WindowInfo(id: 1, frame: CGRect(x: 100, y: 100 - i * 20, width: 600 + i, height: 300))
            #expect(foresight.look([other], at: 10 + Double(i), ahead: 0).count == 1)
        }
    }
}

@Suite struct DockTests {
    private let screen = ScreenInfo(
        area: CGRect(x: 0, y: 60, width: 1400, height: 800), dock: CGRect(x: 300, y: 0, width: 800, height: 60))

    private func edges(_ size: CGFloat = 1) -> [Platform] {
        platforms(windows: [], screens: [screen], headroom: 66 * size, minWidth: 90 * size, inset: 24 * size)
    }

    @Test func standsOnTheDockOrBesideIt() {
        #expect(edges().map(\.y) == [60, 0, 0])
        #expect(edges().map(\.minX) == [324, 24, 1124])
        for (x, y) in [(700, 60), (100, 0), (1300, 0), (290, 0), (310, 60)] as [(CGFloat, CGFloat)] {
            var world = World(seed: 1)
            world.setChicks(0)
            world.put(world.ducks[0].id, at: CGPoint(x: x, y: 400))
            world.ducks[0].stays = true
            for _ in 0..<240 { _ = world.tick(1.0 / 60, platforms: edges()) }
            #expect(world.ducks[0].body.y == y && abs(world.ducks[0].body.x - x) < 40)
        }
    }

    private func world(_ x: CGFloat, speed: CGFloat, on part: Int) -> World {
        var world = World(seed: 1)
        world.hasSnow = true
        let floor = edges().first { $0.id == Platform.floor(0, part: part) }!
        var body = Body(x: x, y: floor.y)
        body.land(on: floor, x: x)
        var ball = RolledBall(id: 900, body: body, area: 80)
        ball.speed.x = speed
        world.balls.append(ball)
        return world
    }

    @Test func ballsDoNotClimbIt() {
        var beside = world(270, speed: 80, on: 1)
        for _ in 0..<240 {
            _ = beside.tick(1.0 / 60, platforms: edges())
            #expect(beside.balls[0].body.y == 0 && beside.balls[0].body.x <= 301)
        }
        // And from its end they fall.
        var above = world(1070, speed: 80, on: 0)
        var last: CGFloat = 60
        for _ in 0..<240 {
            _ = above.tick(1.0 / 60, platforms: edges())
            #expect(last - above.balls[0].body.y < 20)
            last = above.balls[0].body.y
        }
        #expect(last == 0)
    }

    @Test func snowIsGoneWhenTheDockAppears() {
        var world = World(seed: 1)
        world.hasSnow = true
        world.grounds = [WindowInfo(id: Platform.floor(0), frame: CGRect(x: 0, y: -1, width: 1400, height: 1))]
        world.fillSnow(1)
        world.grounds = []
        _ = world.tick(1.0 / 60, platforms: edges())
        #expect(edges().allSatisfy { world.snowStrip($0).steps.isEmpty })
    }

    @Test func tooSmallToStandOn() {
        let tiny = ScreenInfo(area: screen.area, dock: CGRect(x: 640, y: 0, width: 120, height: 60))
        let floor = platforms(windows: [], screens: [tiny], headroom: 132, minWidth: 180, inset: 48)
        #expect(floor.map(\.y) == [0])
    }

    @Test func noRoomBesideIt() {
        let wide = ScreenInfo(area: screen.area, dock: CGRect(x: 40, y: 0, width: 1320, height: 60))
        #expect(platforms(windows: [], screens: [wide], headroom: 66, minWidth: 90, inset: 24).count == 1)
    }

    /// Two that were measured.
    @Test func isNeverWiderThanTheRealOne() {
        #expect((900...957).contains(dockWidth(tiles: 22, height: 60)))
        #expect((690...743).contains(dockWidth(tiles: 22, height: 50)))
    }
}
