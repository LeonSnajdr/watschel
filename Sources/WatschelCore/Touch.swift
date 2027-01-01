#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

/// What the mouse did to a duck lately.
struct Touch: Sendable {
    var isPressed = false
    var clicks = 0
    var lastClick = -TimeInterval.infinity
    /// Taps on somebody who sleeps.
    var taps = 0
    var lastTap = -TimeInterval.infinity

    // Stroking
    var direction: CGFloat = 0
    /// How far the mouse went in one direction, in sprite pixels.
    var way: CGFloat = 0
    var turns: [TimeInterval] = []
    var speed: CGFloat = 0
    var lastStroke = -TimeInterval.infinity
    /// Counts down to the next heart.
    var heart: CGFloat = 0
}

extension Duck {
    var isStroked: Bool { time - touch.lastStroke < 0.25 }
    /// Somebody plays with it, nothing else matters now.
    var isTouched: Bool { touch.isPressed || feel.joy > 0.1 || feel.lift > 0 || time - touch.lastClick < 0.6 }
}

extension World {
    // MARK: Stroking

    /// The topmost duck at a place on the screen, with a bit of room around it.
    public func duck(at place: CGPoint) -> Int? {
        ducks.last { duck in
            let pixel = duck.pixel * scale
            let size = duck.kind == .mama ? CGSize(width: 20, height: 17) : CGSize(width: 12, height: 12)
            let x = abs(place.x - duck.body.x) / pixel
            let y = (place.y - duck.body.y) / pixel - duck.feel.lift
            return x < size.width / 2 + 1.2 && y > -1.5 && y < size.height + 1.2
        }?.id
    }

    /// The mouse moved over a duck. Only going back and forth is stroking, so nothing happens when it just passes by.
    /// - Parameter seconds: how long that took.
    public mutating func stroke(_ id: Int, by distance: CGFloat, in seconds: TimeInterval) {
        guard let i = index(id), distance != 0 else { return }
        switch ducks[i].state {
        case .held, .dizzy: return
        default: break
        }
        let way = distance / (ducks[i].pixel * scale)
        var touch = ducks[i].touch
        let time = ducks[i].time
        let direction: CGFloat = way < 0 ? -1 : 1
        if direction != touch.direction {
            if touch.way > 2.5 { touch.turns.append(time) }
            touch.direction = direction
            touch.way = 0
        }
        touch.way += abs(way)
        touch.speed = touch.speed * 0.7 + abs(way) / max(seconds, 0.008) * 0.3
        touch.turns.removeAll { time - $0 >= 0.7 }
        let strokes = touch.turns.count >= 2
        if strokes { touch.lastStroke = time }
        ducks[i].touch = touch

        if case .tipped = ducks[i].state { return }
        // It leans into the hand.
        let pull = min(max(way, -4), 4)
        ducks[i].feel.leanSpeed += pull * (strokes ? 3.2 * (1 - ducks[i].feel.sleepiness * 0.6) : 0.35)
        if strokes, ducks[i].feel.sleepiness < 0.5, !ducks[i].bed.isIn { stayUp(i) }
    }

    /// Joy and hearts.
    mutating func enjoy(_ i: Int, _ elapsed: TimeInterval) {
        let duck = ducks[i]
        if case .tipped = duck.state {
            // Only the smile of somebody who sleeps fades meanwhile.
            if duck.isAsleep, !duck.isTickled { ducks[i].feel.joy = max(0, duck.feel.joy - elapsed / 2) }
            return
        }
        guard duck.isStroked else {
            ducks[i].feel.joy = max(0, duck.feel.joy - elapsed / 1.6)
            return
        }
        let speed = min(max(duck.touch.speed / 48, 0.5), 1.35)
        ducks[i].feel.joy = min(1, duck.feel.joy + elapsed / 3 * (1 - duck.feel.sleepiness * 0.35) * speed)
        let joy = ducks[i].feel.joy
        if joy > 0.45 { ducks[i].touch.heart -= elapsed * min((joy - 0.3) * 11, 5) }
        if ducks[i].touch.heart < 0 {
            ducks[i].touch.heart = 1
            heart(i)
        }
        if joy >= 1, !reducesMotion, !duck.onBack, duck.body.platformID != nil {
            set(i, .tipped(since: 0), 0)
            if !duck.isAsleep { events.append(.quack(duck.kind, pitch: 1.25)) }
        }
    }

    // MARK: On the back

    /// Tips over, lies there and rolls back. Stroking keeps it there, and so does sleeping.
    mutating func lie(_ i: Int, _ since: CGFloat, _ dt: CGFloat) {
        let duck = ducks[i]
        let pixel = duck.pixel * scale
        let stays = Tipping.lying.contains(since) && (duck.isTickled || duck.isAsleep)
        let now = stays ? since : since + dt
        func passes(_ time: CGFloat) -> Bool { since < time && now >= time }
        ducks[i].state = .tipped(since: now)

        if passes(0.14) { ducks[i].feel.liftSpeed = 11 }
        if passes(0.6) {
            ducks[i].feel.squashSpeed -= 2.6
            events.append(.dust(duck.body.feet))
            events.append(.bigHeart(CGPoint(x: duck.body.x, y: duck.body.y + 15 * pixel)))
        }
        if passes(2.55) { ducks[i].feel.liftSpeed = 10 }
        if (0.9...2.35).contains(now), !duck.isAsleep || duck.isTickled {
            ducks[i].touch.heart -= dt * (duck.isTickled ? 5 : 3)
            if ducks[i].touch.heart < 0 {
                ducks[i].touch.heart = 1
                heart(i)
            }
        }
        guard now >= Tipping.length else { return }
        heart(i)
        ducks[i].feel.joy = 0.25
        ducks[i].touch.turns = []
        set(i, .rest, 1)
    }

    func setTipping(_ goal: inout Feel.Goal, _ duck: Duck, _ since: CGFloat) {
        goal.tilt = Tipping.tilt(at: since)
        goal.kicksPerSecond = duck.isAsleep ? 7 : duck.isTickled ? 25 : 15
        guard duck.feel.tilt > 0.9, since < 2.4 else { return }
        goal.kick = duck.isAsleep ? (duck.isTickled ? 0.35 : 0) : 1
    }

    mutating func heart(_ i: Int) {
        let head = head(i)
        let pixel = ducks[i].pixel * scale
        events.append(.heart(CGPoint(x: head.x + .random(in: -3...3, using: &random) * pixel, y: head.y + 2 * pixel)))
    }

    // MARK: Clicking

    /// The mouse button went down. False in the air, where a duck is caught right away.
    public mutating func press(_ id: Int) -> Bool {
        guard let i = index(id), ducks[i].body.platformID != nil, ducks[i].feel.lift < 4 else { return false }
        ducks[i].touch.isPressed = true
        ducks[i].feel.squashSpeed -= 3
        return true
    }

    /// The mouse moved too far away, or the duck is gone.
    public mutating func cancelPress(_ id: Int) {
        if let i = index(id) { ducks[i].touch.isPressed = false }
    }

    /// The mouse button went up again at the same place.
    public mutating func release(_ id: Int) {
        guard let i = index(id), ducks[i].touch.isPressed else { return }
        ducks[i].touch.isPressed = false
        let kind = ducks[i].kind
        let time = ducks[i].time
        guard ducks[i].feel.sleepiness <= 0.3 else { return tap(i) }

        stayUp(i)
        if case .tipped(let since) = ducks[i].state {
            // Gets up a bit earlier.
            if (0.66...2.3).contains(since) { ducks[i].state = .tipped(since: 2.3) }
            return events.append(.quack(kind, pitch: 1.2))
        }
        ducks[i].touch.clicks = time - ducks[i].touch.lastClick < 0.55 ? ducks[i].touch.clicks + 1 : 1
        ducks[i].touch.lastClick = time
        if case .dizzy = ducks[i].state { return events.append(.quack(kind, pitch: 0.75)) }

        let clicks = ducks[i].touch.clicks
        events.append(.quack(kind, pitch: 1 + Double(min(clicks - 1, 4)) * 0.13))
        ducks[i].feel.squashSpeed += 7
        if ducks[i].feel.lift < 1, !reducesMotion { ducks[i].feel.liftSpeed = 15 + CGFloat(min(clicks, 4)) * 3 }
        if clicks >= 5 {
            ducks[i].touch.clicks = 0
            ducks[i].feel.joy = 0
            set(i, .dizzy, 2.8)
        } else {
            heart(i)
        }
    }

    /// Taps wake it up bit by bit.
    private mutating func tap(_ i: Int) {
        let time = ducks[i].time
        ducks[i].touch.taps = time - ducks[i].touch.lastTap < 2.5 ? ducks[i].touch.taps + 1 : 1
        ducks[i].touch.lastTap = time
        if ducks[i].touch.taps >= 3 { return startle(i) }
        ducks[i].bed.drowsyUntil = time + 3.5
        if case .tipped = ducks[i].state {} else { ducks[i].yawnBegan = time + 0.35 }
        events.append(.quack(ducks[i].kind, pitch: 0.62 + Double(ducks[i].touch.taps) * 0.08))
    }

    /// Wide awake at once. Mama wakes the chicks, one after the other.
    mutating func startle(_ i: Int) {
        ducks[i].feel.sleepiness = 0
        ducks[i].bed.wearsNightcap = false
        ducks[i].touch.taps = 0
        getUp(i, after: 0)
        ducks[i].bed.isIn = false
        if case .tipped = ducks[i].state {
            set(i, .rest, 1)
            ducks[i].feel.joy = 0.3
        }
        if !reducesMotion {
            ducks[i].feel.liftSpeed = 24
            ducks[i].feel.squashSpeed += 6
        }
        events.append(.quack(ducks[i].kind, pitch: 1.35))
        let head = head(i)
        events.append(.startled(CGPoint(x: head.x, y: head.y + 3 * ducks[i].pixel * scale)))
        guard i == 0 else { return }
        for chick in ducks.indices where ducks[chick].onBack { getOff(chick) }
        for chick in ducks.indices.dropFirst() where ducks[chick].feel.sleepiness > 0.3 {
            getUp(chick, after: 0.5 + 0.6 * Double(chick - 1))
        }
    }
}
