import Foundation
import Testing

@testable import WatschelCore

@Suite struct ActingTests {
    private let floor = [Platform(id: -1, minX: 24, maxX: 1416, y: 70, originX: 0)]

    private func family() -> World {
        var world = World(seed: 3)
        world.setChicks(2)
        for duck in world.ducks { world.put(duck.id, at: CGPoint(x: 700, y: 90)) }
        for _ in 0..<240 { _ = world.tick(1.0 / 60, platforms: floor) }
        return world
    }

    @Test(arguments: Act.allCases) func everybodyCalmsDown(act: Act) {
        var world = family()
        world.perform(act)
        var events: [Event] = []
        for _ in 0..<3600 { events += world.tick(1.0 / 60, platforms: floor) }
        #expect(!events.isEmpty)
        #expect(world.ducks.allSatisfy { $0.isAsleep == (act == .sleep) })
        #expect(!world.isLively)
    }

    @Test func onlyWhoIsMeant() {
        var world = family()
        world.perform(.dizzy, chicks: true)
        #expect(world.ducks.map { $0.stars != nil } == [false, true, true])
        world.perform(.dizzy, chicks: false)
        #expect(world.ducks[0].stars != nil)
    }

    @Test func thingsOutOfSnow() {
        var world = family()
        world.addSnowman()
        #expect(world.balls.isEmpty)
        world.hasSnow = true
        for _ in 0..<2 { world.addSnowman() }
        world.addBall()
        for _ in 0..<240 { _ = world.tick(1.0 / 60, platforms: floor) }
        #expect(world.balls.count == 7)
        #expect(world.balls.count { $0.finished != nil } == 2)
    }
}
