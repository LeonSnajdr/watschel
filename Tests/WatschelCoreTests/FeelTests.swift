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

extension World {
    /// Moves the mouse back and forth on a duck, one sprite pixel per picture.
    fileprivate mutating func rub(_ i: Int, _ seconds: Double, each: (World) -> Void = { _ in }) -> [Event] {
        (0..<Int(seconds * 60)).flatMap { frame in
            stroke(ducks[i].id, by: frame / 6 % 2 == 0 ? 3 : -3, in: 1.0 / 60)
            let events = tick(1.0 / 60, platforms: floor)
            each(self)
            return events
        }
    }

    fileprivate mutating func click(_ i: Int) -> [Event] {
        let isPressed = press(ducks[i].id)
        #expect(isPressed)
        let events = run(0.06, rate: 60)
        release(ducks[i].id)
        return events + run(0.1, rate: 60)
    }
}

private func isHeart(_ event: Event) -> Bool { if case .heart = event { true } else { false } }
private func isQuack(_ event: Event) -> Bool { if case .quack = event { true } else { false } }

@Suite struct TouchTests {
    @Test func passingByIsNotStroking() {
        var world = family(0)
        for _ in 0..<30 {
            world.stroke(world.ducks[0].id, by: 5, in: 1.0 / 60)
            _ = world.tick(1.0 / 60, platforms: floor)
        }
        #expect(world.ducks[0].feel.joy == 0)
    }

    @Test func strokingMakesHappy() {
        var world = family(0)
        let events = world.rub(0, 2)
        #expect(world.ducks[0].feel.joy > 0.3)
        #expect(world.ducks[0].pose.blush > 0)
        #expect(world.ducks[0].pose.eyes == .happy)
        #expect(events.contains(where: isHeart))
        #expect(!events.contains(where: isQuack))
        world.run(3)
        #expect(world.ducks[0].feel.joy == 0)
    }

    /// Strokes until it lies on its back.
    private func tippedMama(asleep: Bool = false) -> World {
        var world = family()
        if asleep {
            world.isNight = true
            world.run(20)
        }
        _ = world.rub(0, asleep ? 7 : 5)
        #expect(world.ducks[0].feel.tilt > 0.9)
        return world
    }

    @Test func tipsOverAndGetsUp() {
        var world = family(0)
        var highest: CGFloat = 0
        let events = world.rub(0, 4) { highest = max(highest, $0.ducks[0].feel.tilt) }
        #expect(highest > 0.9)
        #expect(events.contains { if case .bigHeart = $0 { true } else { false } })
        world.run(6)
        #expect(world.ducks[0].tipping == nil)
        #expect(world.isCalm || world.ducks[0].feel.isSettled)
    }

    @Test func strokingKeepsItOnItsBack() {
        var world = tippedMama()
        _ = world.rub(0, 10) { #expect($0.ducks[0].feel.tilt > 0.9) }
        world.run(4)
        #expect(world.ducks[0].feel.tilt == 0)
    }

    @Test func aClickLetsItGetUpEarlier() {
        var world = tippedMama()
        _ = world.click(0)
        world.run(0.9)
        #expect(world.ducks[0].feel.tilt < 0.1)
    }

    @Test func sleepsOnItsBack() {
        var world = tippedMama(asleep: true)
        world.run(60)
        #expect(world.ducks[0].feel.tilt > 0.9 && world.ducks[0].isAsleep)
        #expect(world.ducks[0].pose.eyes == .closed)
        for _ in 0..<3 { _ = world.click(0) }
        world.run(2)
        #expect(world.ducks[0].feel.tilt == 0 && !world.ducks[0].isAsleep)
    }

    @Test func liftedWhileLying() {
        var world = tippedMama()
        let id = world.ducks[0].id
        var last = world.ducks[0].feel.tilt
        for i in 0..<60 {
            world.hold(id, x: 700, y: 70 + CGFloat(i))
            _ = world.tick(1.0 / 60, platforms: floor)
            #expect(abs(world.ducks[0].feel.tilt - last) < 0.16)
            last = world.ducks[0].feel.tilt
        }
        #expect(abs(last) < 0.05)
    }

    @Test func rollsBackWhileFalling() {
        var world = tippedMama()
        for _ in 0..<60 { _ = world.tick(1.0 / 60, platforms: [Platform(id: -2, minX: 0, maxX: 1400, y: -500, originX: 0)]) }
        #expect(abs(world.ducks[0].feel.tilt) < 0.05)
    }

    @Test func nobodyDragsALyingDuckAway() {
        var world = tippedMama()
        world.hasSnow = true
        world.feed()
        world.buildSnowman()
        world.celebrate()
        let x = world.ducks[0].body.x
        _ = world.rub(0, 3) { #expect($0.ducks[0].feel.tilt > 0.9 && $0.ducks[0].body.x == x) }
    }

    @Test func chickSlidesOffBeforeMamaTips() {
        var world = family()
        world.mood = .cuddly
        world.run(60)
        #expect(world.ducks[3].onBack)
        _ = world.rub(0, 6) { if $0.ducks[0].feel.tilt > 0.01 { #expect(!$0.ducks[3].onBack) } }
    }

    @Test func strokedDuckStandsStill() {
        var world = family()
        world.feed()
        _ = world.rub(0, 0.6)
        let x = world.ducks[0].body.x
        _ = world.rub(0, 2)
        #expect(world.ducks[0].body.x == x)
    }

    @Test func strokingNeverWakes() {
        var world = family()
        world.isNight = true
        world.run(20)
        let events = world.rub(0, 20) { #expect($0.ducks[0].isAsleep) }
        #expect(!events.contains(where: isQuack))
        #expect(world.ducks[0].pose.eyes == .happy)
    }

    @Test func threeTapsWakeTheFamily() {
        var world = family()
        world.isNight = true
        world.run(20)
        _ = world.click(0)
        world.run(0.5)
        #expect(!world.ducks[0].isAsleep)
        world.run(12)
        #expect(world.ducks[0].isAsleep, "one tap is not enough")
        for _ in 0..<3 { _ = world.click(0) }
        #expect(world.ducks[0].feel.sleepiness == 0)
        world.run(5)
        #expect(world.ducks.allSatisfy { $0.feel.sleepiness == 0 })
        world.run(130)
        #expect(world.ducks.allSatisfy { $0.isAsleep })
    }

    @Test func fiveQuickClicksMakeDizzy() {
        var world = family(0)
        var pitches: [Double] = []
        for _ in 0..<5 {
            for case .quack(_, let pitch) in world.click(0) { pitches.append(pitch) }
        }
        #expect(pitches == pitches.sorted() && pitches.first == 1 && pitches.last! > 1.4)
        #expect(world.ducks[0].stars != nil)
        world.run(3.5)
        #expect(world.ducks[0].stars == nil)
    }

    @Test func slowClicksDoNot() {
        var world = family(0)
        for _ in 0..<8 {
            _ = world.click(0)
            world.run(0.6)
        }
        #expect(world.ducks[0].stars == nil)
    }

    @Test func chickLeavesMamasBackWhenSheHops() {
        var world = family()
        world.mood = .cuddly
        world.run(60)
        #expect(world.ducks[3].onBack)
        _ = world.click(0)
        #expect(!world.ducks[3].onBack)
        world.run(20)
        #expect(world.ducks[3].onBack)
    }

    @Test func findsTheDuckBelowTheMouse() {
        let world = family(0)
        let duck = world.ducks[0]
        #expect(world.duck(at: CGPoint(x: duck.body.x + 20, y: 90)) == duck.id)
        #expect(world.duck(at: CGPoint(x: duck.body.x + 40, y: 90)) == nil)
        #expect(world.duck(at: CGPoint(x: duck.body.x, y: 130)) == nil)
    }

    @Test func lessMotion() {
        var world = family(0)
        world.reducesMotion = true
        _ = world.rub(0, 2)
        for _ in 0..<6 { _ = world.click(0) }
        world.run(1) {
            #expect($0.ducks[0].feel.squash == 1 && $0.ducks[0].feel.lean == 0 && $0.ducks[0].feel.lift == 0)
        }
    }

    /// Whatever happens, nothing jumps.
    @Test(arguments: 1...30 as ClosedRange<UInt64>) func everythingIsSmooth(seed: UInt64) {
        var random = SeededRandom(state: seed)
        var world = family(2, seed: seed)
        var last = world.ducks
        var held: Int?
        for _ in 0..<(60 * 90) {
            let i = Int.random(in: 0..<3, using: &random)
            let id = world.ducks[i].id
            switch Int.random(in: 0..<240, using: &random) {
            case 0...3: _ = world.press(id)
            case 4...9: for duck in world.ducks { world.release(duck.id) }
            case 10: world.isNight.toggle()
            case 11: world.startle(i)
            case 12: held = held == nil ? i : nil
            case 13: world.nap(id)
            case 14: world.feed()
            case 15...60: world.stroke(id, by: .random(in: -12...12, using: &random), in: 1.0 / 60)
            default: break
            }
            if let held {
                let duck = world.ducks[held]
                world.hold(duck.id, x: min(duck.body.x + 1, 1400), y: min(duck.body.y + duck.feel.lift * duck.pixel + 2, 300))
            } else {
                for duck in world.ducks { world.drop(duck.id) }
            }
            _ = world.tick(1.0 / 60, platforms: floor)
            for (old, new) in zip(last, world.ducks) {
                #expect(abs(new.feel.squash - old.feel.squash) < 0.25)
                #expect(abs(new.feel.lean - old.feel.lean) < 1.2)
                let height = { (duck: Duck) in duck.body.y + duck.feel.lift * duck.pixel }
                #expect(abs(height(new) - height(old)) < 12)
            }
            last = world.ducks
        }
    }
}

@Suite struct CarryingTests {
    /// Mama falls asleep, is lifted and let go. Returns the world as soon as she lies there again.
    private func drop(from height: CGFloat, asleep: Bool = true) -> World {
        var world = family(0)
        if asleep {
            world.isNight = true
            world.run(20)
        }
        for i in 0...20 {
            world.hold(world.ducks[0].id, x: 700, y: 70 + height * CGFloat(i) / 20)
            world.run(0.05)
        }
        world.drop(world.ducks[0].id)
        world.run(2.5)
        #expect(world.ducks[0].body.platformID == -1)
        return world
    }

    @Test func onlyAHighFallWakes() {
        #expect(drop(from: 200).ducks[0].isAsleep)
        #expect(!drop(from: 300).ducks[0].isAsleep)
    }

    @Test func floatingDownDoesNotWake() {
        var world = family(0)
        world.isNight = true
        world.run(20)
        world.put(world.ducks[0].id, at: CGPoint(x: 700, y: 800))
        world.run(10)
        #expect(world.ducks[0].isAsleep)
    }

    /// A window that closes below somebody who sleeps.
    @Test func losingTheWindowDoesNotWake() {
        let window = Platform(id: 5, minX: 500, maxX: 900, y: 600, originX: 476)
        var world = family(0)
        world.put(world.ducks[0].id, at: CGPoint(x: 700, y: 610))
        world.isNight = true
        for _ in 0..<600 { _ = world.tick(1.0 / 30, platforms: floor + [window]) }
        #expect(world.ducks[0].body.platformID == 5 && world.ducks[0].isAsleep)
        world.run(8)
        #expect(world.ducks[0].body.platformID == -1 && world.ducks[0].isAsleep)
    }

    @Test func feetSwingAndKick() {
        var world = family(0)
        for i in 0..<30 {
            world.hold(world.ducks[0].id, x: 700 + CGFloat(i) * 8, y: 200)
            _ = world.tick(1.0 / 60, platforms: floor)
        }
        #expect(world.ducks[0].feel.swing < -0.5)
        #expect(world.ducks[0].tipping != nil)
        world.drop(world.ducks[0].id)
        let events = world.run(3)
        #expect(events.contains { if case .dust = $0 { true } else { false } })
        #expect(world.ducks[0].tipping == nil)
    }

    @Test func caughtInTheAir() {
        var world = family(0)
        world.put(world.ducks[0].id, at: CGPoint(x: 700, y: 600))
        world.run(0.2)
        let isPressed = world.press(world.ducks[0].id)
        #expect(!isPressed)
    }
}

@Suite struct SleepTests {
    private func night() -> World {
        var world = family(0)
        world.isNight = true
        world.run(15)
        return world
    }

    /// Otherwise the battery would be empty in the morning.
    @Test func sleepingOnTheBackIsCalm() {
        var world = night()
        _ = world.rub(0, 7)
        world.run(10)
        #expect(abs(world.ducks[0].feel.tilt - 1) < 0.01)
        #expect(world.isCalm && !world.isLively)
        let picture = world.ducks[0].tipping
        world.run(5)
        #expect(world.ducks[0].tipping == picture)
    }

    @Test func pressingOnTheBackDoesNotTurn() {
        var world = night()
        _ = world.rub(0, 7)
        world.run(3)
        let isPressed = world.press(world.ducks[0].id)
        #expect(isPressed)
        world.run(0.3)
        #expect(abs(world.ducks[0].feel.tilt - 1) < 0.01)
    }

    @Test func strokingAfterATapDoesNotWake() {
        var world = night()
        _ = world.press(world.ducks[0].id)
        world.release(world.ducks[0].id)
        world.run(1)
        _ = world.rub(0, 1.5)
        world.run(12)
        #expect(world.ducks[0].isAsleep)
    }

    @Test func carryingKeepsAwake() {
        var world = night()
        world.wake()
        for _ in 0..<118 { _ = world.tick(1, platforms: floor) }
        world.hold(world.ducks[0].id, x: 700, y: 90)
        world.run(3)
        world.drop(world.ducks[0].id)
        world.run(20)
        #expect(world.ducks[0].feel.sleepiness == 0)
    }

    @Test func dizzyWithLessMotion() {
        var world = family(0)
        world.reducesMotion = true
        world.set(0, .dizzy, 3)
        world.run(0.1)
        let pose = world.ducks[0].pose
        world.run(0.5)
        #expect(world.ducks[0].stars == nil && world.ducks[0].pose == pose)
    }

    @Test func dizzyDucksCannotBeStroked() {
        var world = family(0)
        world.set(0, .dizzy, 2.8)
        _ = world.rub(0, 2)
        #expect(world.ducks[0].feel.joy == 0)
    }

    @Test func startledMamaLosesTheChickWithLessMotion() {
        var world = family()
        world.reducesMotion = true
        world.mood = .cuddly
        world.run(60)
        #expect(world.ducks[3].onBack)
        world.startle(0)
        #expect(!world.ducks[3].onBack)
    }

    @Test func newChicksShareTheTime() {
        var world = family(0)
        world.run(100)
        world.setChicks(1)
        #expect(world.ducks[1].time == world.ducks[0].time)
    }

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
