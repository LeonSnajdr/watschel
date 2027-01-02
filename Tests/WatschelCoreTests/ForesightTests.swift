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
        for i in 1...2 { #expect(look(i, CGRect(x: 100, y: 100, width: 600 + i, height: 300)) == 1) }
        for i in 3...20 { #expect(look(i, CGRect(x: 100, y: 100, width: 600 + i, height: 300)) == (isPulled ? 1 : 0)) }
        // And out again.
        for i in 21...40 { _ = look(i, frame) }
        #expect(look(41, frame) == 1)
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
