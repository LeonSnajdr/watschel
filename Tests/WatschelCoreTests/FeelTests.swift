import Foundation
import Testing

@testable import WatschelCore

private let floor = [Platform(id: -1, minX: 24, maxX: 1416, y: 70, originX: 0)]

private func family(_ chicks: Int = 3, seed: UInt64 = 1) -> World {
    var world = World(seed: seed)
    world.setChicks(chicks)
    for duck in world.ducks {
        world.hold(duck.id, x: 700, y: 100)
        world.drop(duck.id)
    }
    world.run(10)
    return world
}

extension World {
    @discardableResult
    fileprivate mutating func run(_ seconds: Double, rate: Double = 30, each: (World) -> Void = { _ in }) -> [Event] {
        (0..<Int(seconds * rate)).flatMap { _ in
            let events = tick(1 / rate, platforms: floor)
            each(self)
            return events
        }
    }
}

@Suite struct FeelTests {
    @Test(arguments: [10, 30, 60] as [Double]) func springsCalmDown(rate: Double) {
        var feel = Feel()
        feel.squashSpeed = 7
        feel.leanSpeed = 40
        feel.swingSpeed = 40
        feel.liftSpeed = 27
        for i in 0..<Int(4 * rate) {
            // The rate changes in between.
            _ = feel.step(i % 3 == 0 ? 0.1 : 1 / rate, to: .init())
            #expect((0.28...1.45).contains(feel.squash))
            #expect(feel.lift >= 0)
        }
        #expect(feel.isSettled)
        #expect(abs(feel.squash - 1) < 0.01)
    }

    @Test func breathingKeepsNobodyBusy() {
        var world = family()
        world.sleep()
        world.run(30)
        #expect(world.isCalm)
        #expect(!world.isLively)
        var breaths = Set<CGFloat>()
        world.run(3) { breaths.insert($0.ducks[0].breath) }
        #expect(breaths.count > 10)
    }
}

@Suite struct SleepTests {
    @Test func nightAndMorning() {
        var world = family()
        world.isNight = true
        world.run(15)
        #expect(world.ducks.allSatisfy { $0.isAsleep && $0.wearsNightcap })
        world.isNight = false
        var order: [Int] = []
        world.run(8) { for duck in $0.ducks where !duck.isAsleep && !order.contains(duck.id) { order.append(duck.id) } }
        #expect(order == world.ducks.map(\.id), "mama first")
        #expect(world.ducks.allSatisfy { !$0.wearsNightcap && $0.feel.sleepiness == 0 })
    }

    @Test func wokenAtNightTheySleepAgain() {
        var world = family()
        world.isNight = true
        world.run(15)
        world.wake()
        #expect(!world.sleeping)
        world.run(10)
        #expect(world.ducks.allSatisfy { !$0.isAsleep })
        world.run(125)
        #expect(world.ducks.allSatisfy { $0.isAsleep })
    }

    @Test func byDayTheySleepUntilWoken() {
        var world = family()
        world.sleep()
        #expect(world.sleeping)
        world.run(600)
        #expect(world.ducks.allSatisfy { $0.isAsleep })
        world.wake()
        world.run(300)
        #expect(world.ducks.allSatisfy { !$0.isAsleep })
    }

    @Test func sleptTooLongByDayEndsInTheMorning() {
        var world = family()
        world.sleep()
        world.isNight = true
        world.run(20)
        world.isNight = false
        world.run(10)
        #expect(world.ducks.allSatisfy { !$0.isAsleep })
    }

    @Test func chicksMissMama() {
        var world = family()
        world.isNight = true
        world.run(20)
        world.hold(world.ducks[0].id, x: 1100, y: 75)
        world.drop(world.ducks[0].id)
        world.run(1)
        #expect(world.ducks.dropFirst().allSatisfy { $0.isAsleep })
        world.run(25)
        #expect(world.ducks.allSatisfy { $0.isAsleep && abs($0.body.x - 1100) < 140 })
    }

    @Test func faceChangesSlowly() {
        var world = family(0)
        world.isNight = true
        var last = world.ducks[0].feel
        world.run(15) {
            let feel = $0.ducks[0].feel
            #expect(abs(feel.sleepiness - last.sleepiness) < 0.02)
            #expect(abs(feel.squash - last.squash) < 0.08)
            #expect(abs(feel.lean - last.lean) < 0.5)
            last = feel
        }
    }

    @Test func automaticWakingIsOnlyChatter() {
        var world = family()
        world.isNight = true
        world.run(20)
        world.isNight = false
        let events = world.run(10)
        #expect(!events.contains { if case .quack = $0 { true } else { false } })
        #expect(events.contains(.chatter(.mama)))
    }
}
