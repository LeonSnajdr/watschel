#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

/// Body, head and feet turn on their own. Every picture is drawn anew on the pixel grid, so the pixels stay upright.
extension Sprites {
    /// How a duck is built, in cells of its standing sprite.
    private struct Rig {
        /// The body turns around this point.
        let middle: CGPoint
        let neck: CGPoint
        let head: (rows: ClosedRange<Int>, columns: ClosedRange<Int>)
        let body: ClosedRange<Int>
        let feet: [CGFloat]
        let leg: CGFloat
        let foot: CGFloat
    }

    private static let mamaRig = Rig(
        middle: CGPoint(x: 8.5, y: 11), neck: CGPoint(x: 12.5, y: 7), head: (0...7, 9...16), body: 7...14,
        feet: [7, 11], leg: 1, foot: 2)
    private static let chickRig = Rig(
        middle: CGPoint(x: 5, y: 8), neck: CGPoint(x: 5.5, y: 5.6), head: (0...5, 2...9), body: 5...10,
        feet: [4, 7], leg: 0, foot: 1)

    /// Turns around one point and moves it to another one.
    private struct Turn {
        let from: CGPoint
        let to: CGPoint
        let cosine: CGFloat
        let sine: CGFloat

        init(_ angle: CGFloat, around from: CGPoint, to: CGPoint) {
            self.from = from
            self.to = to
            cosine = cos(angle)
            sine = sin(angle)
        }

        func callAsFunction(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let (x, y) = (x - from.x, y - from.y)
            return CGPoint(x: to.x + x * cosine - y * sine, y: to.y + x * sine + y * cosine)
        }

        func back(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let (x, y) = (x - to.x, y - to.y)
            return CGPoint(x: from.x + x * cosine + y * sine, y: from.y - x * sine + y * cosine)
        }
    }

    private struct Cell: Hashable {
        let x: Int
        let y: Int

        init(_ x: Int, _ y: Int) { (self.x, self.y) = (x, y) }
        init(_ point: CGPoint) { self.init(Int(point.x.rounded(.down)), Int(point.y.rounded(.down))) }

        var corners: [(CGFloat, CGFloat)] {
            [(0, 0), (1, 0), (0, 1), (1, 1)].map { (CGFloat(x + $0), CGFloat(y + $1)) }
        }
    }

    /// RGB colours row by row like `grid`. The ground is below the last row, the middle of the standing duck is in the
    /// middle.
    public static func tipped(_ kind: Kind, _ pose: Pose, _ tipping: Tipping, wearing pieces: [Piece] = []) -> [[Int]] {
        let rig = kind == .mama ? mamaRig : chickRig
        var pose = pose
        pose.legs = .stand
        let flaps = pose.flaps
        pose.flaps = false
        var source = pixels(kind, pose)
        var wing: [Cell: Character] = [:]
        if flaps {
            if kind == .mama { for y in 9...12 { source[y] = source[y].map { $0 == "s" ? "w" : $0 } } }
            for (y, from, to) in self.wing(kind) {
                for x in from...to { wing[Cell(x, y)] = "s" }
                if from > 0 { wing[Cell(from - 1, y)] = "o" }
                if y < (kind == .mama ? 7 : 6) { wing[Cell(to + 1, y)] = "o" }
            }
        }

        // MARK: What belongs to what
        var body = Set<Cell>()
        var head = Set<Cell>()
        var beak: [Cell: Character] = [:]
        var face: [Cell: Character] = [:]
        for (y, row) in source.enumerated() {
            for (x, key) in row.enumerated() {
                let cell = Cell(x, y)
                let isHead = rig.head.rows.contains(y) && rig.head.columns.contains(x)
                switch key {
                case "b", "d", "m": if y < 7 { beak[cell] = key }
                case "w", "s", "o", "e", "c", "r":
                    // Also the tip of the tail, which sticks up.
                    if rig.body.contains(y) || y == rig.body.lowerBound - 1 && x < 4 && !isHead { body.insert(cell) }
                    if isHead { head.insert(cell) }
                    if isHead, "ecr".contains(key) { face[cell] = key }
                default: break
                }
            }
        }
        var hat: [Cell: Int] = [:]
        var scarf: [Cell: Int] = [:]
        for piece in pieces {
            piece.forEachCell { column, row, color in
                let cell = Cell(headColumn(kind) + column, row)
                // Whatever is painted on the face goes with the face.
                if piece.slot == .head || row <= rig.head.rows.upperBound { hat[cell] = color } else { scarf[cell] = color }
            }
        }

        // MARK: Where everything goes
        func lowest(_ cells: some Sequence<Cell>, _ turn: Turn) -> CGFloat {
            cells.reduce(-.infinity) { low, cell in cell.corners.reduce(low) { max($0, turn($1.0, $1.1).y) } }
        }
        let bodyAngle = -CGFloat.pi * tipping.tilt
        let headAngle = -CGFloat.pi / 2 * tipping.headTilt
        let turnBody = Turn(bodyAngle, around: rig.middle, to: rig.middle)
        var neck = turnBody(rig.neck.x, rig.neck.y)
        // On the back, head and body both rest on the ground.
        let lies = min(max(tipping.headTilt, 0), 1)
        let bodyLow = lowest(body, turnBody)
        let headLow = lowest(Array(head) + hat.keys, Turn(headAngle, around: rig.neck, to: neck))
        neck = CGPoint(x: neck.x - 1.2 * lies, y: neck.y + (bodyLow - headLow) * lies)
        let turnHead = Turn(headAngle, around: rig.neck, to: neck)
        let turnScarf = Turn((bodyAngle + headAngle) / 2, around: rig.neck, to: neck)

        let out = min(max(tipping.tilt * 2, 0), 1)
        let hip = CGFloat(rig.body.upperBound + 1) - (rig.leg + 1) * tipping.tuck * (1 - out)
        let feet = rig.feet.enumerated().map { i, x in
            let phase = tipping.phase + CGFloat(i) * .pi
            let pull = (cos(phase) * 0.5 + 0.5) * 0.9 * tipping.kick
            let length = rig.leg + (2 - rig.leg) * min(max(tipping.tilt * 2 - 0.6, 0), 1) - pull
            return (x: x, swing: sin(phase) * 0.4 * tipping.kick, length: length)
        }
        let soles = feet.map { turnBody($0.x, hip + $0.length + 1) }

        // MARK: How big it gets
        let middle = CGFloat(source[0].count) / 2
        let ground = max(
            bodyLow, soles.map(\.y).max()!, lowest(Array(head) + hat.keys, turnHead), lowest(scarf.keys, turnScarf))
        var top = ground
        var side: CGFloat = 0
        func include(_ point: CGPoint) {
            top = min(top, point.y)
            side = max(side, abs(point.x - middle))
        }
        for (cells, turn) in [
            (Array(body) + wing.keys, turnBody), (Array(head) + hat.keys + beak.keys, turnHead), (Array(scarf.keys), turnScarf),
        ] {
            for cell in cells { for corner in cell.corners { include(turn(corner.0, corner.1)) } }
        }
        for sole in soles { for d in [-3.0, 3] { include(CGPoint(x: sole.x + d, y: sole.y + d)) } }
        // In steps, so that the panel does not change its size with every picture.
        func rounded(_ size: CGFloat) -> Int { (Int(size.rounded(.up)) / 8 + 1) * 8 }
        let half = rounded(side)
        let height = rounded(ground - top)

        // MARK: Drawing
        var keys = [[Character]](repeating: [Character](repeating: ".", count: 2 * half), count: height)
        var isSkin = [[Bool]](repeating: [Bool](repeating: false, count: 2 * half), count: height)
        var fixed = [[Character?]](repeating: [Character?](repeating: nil, count: 2 * half), count: height)
        var clothes = [[Int?]](repeating: [Int?](repeating: nil, count: 2 * half), count: height)
        for row in 0..<height {
            for column in 0..<2 * half {
                let x = CGFloat(column - half) + 0.5 + middle
                let y = CGFloat(row - height) + 0.5 + ground
                let onBody = turnBody.back(x, y)
                for foot in feet {
                    let (u, v) = (onBody.x - foot.x, onBody.y - hip)
                    let along = v * cos(foot.swing) - u * sin(foot.swing)
                    let across = u * cos(foot.swing) + v * sin(foot.swing)
                    if along >= -0.6,
                        along < foot.length ? abs(across) <= 1 : along <= foot.length + 1 && across >= -1 && across <= rig.foot
                    {
                        keys[row][column] = "b"
                    }
                }
                let bodyCell = Cell(onBody)
                if body.contains(bodyCell) {
                    isSkin[row][column] = true
                    keys[row][column] = source[bodyCell.y][bodyCell.x] == "s" ? "s" : "w"
                }
                fixed[row][column] = wing[bodyCell]
                let headCell = Cell(turnHead.back(x, y))
                if head.contains(headCell) {
                    isSkin[row][column] = true
                    keys[row][column] = "w"
                    fixed[row][column] = nil
                }
                if let key = beak[headCell] { fixed[row][column] = key }
                clothes[row][column] = scarf[Cell(turnScarf.back(x, y))] ?? hat[headCell]
            }
        }
        let skin = isSkin
        func isOpen(_ row: Int, _ column: Int) -> Bool {
            !skin.indices.contains(row) || !skin[row].indices.contains(column) || !skin[row][column]
        }
        for row in 0..<height {
            for column in 0..<2 * half where isSkin[row][column] {
                if isOpen(row - 1, column) || isOpen(row + 1, column) || isOpen(row, column - 1) || isOpen(row, column + 1) {
                    keys[row][column] = "o"
                }
            }
        }
        // Turned around their middle, so that an eye never disappears between two cells.
        for (cell, key) in face {
            let place = turnHead(CGFloat(cell.x) + 0.5, CGFloat(cell.y) + 0.5)
            let target = Cell(CGPoint(x: place.x - middle + CGFloat(half), y: place.y - ground + CGFloat(height)))
            if !isOpen(target.y, target.x) { fixed[target.y][target.x] = key }
        }

        let palette = colors(kind)
        var picture = [[Int]](repeating: [Int](repeating: Piece.clear, count: 2 * half), count: height)
        for row in 0..<height {
            for column in 0..<2 * half {
                let key = fixed[row][column] ?? keys[row][column]
                picture[row][column] = clothes[row][column] ?? palette[key] ?? Piece.clear
            }
        }
        return picture
    }
}

/// How far a duck has tipped over.
public struct Tipping: Equatable, Sendable {
    /// 0 stands, 1 lies on its back.
    var tilt: CGFloat = 0
    /// The head follows a bit later.
    var headTilt: CGFloat = 0
    /// How much the feet kick, and how far they are.
    var kick: CGFloat = 0
    var phase: CGFloat = 0
    var tuck: CGFloat = 0

    public static let lies = Tipping(tilt: 1, headTilt: 1, kick: 1, phase: 1)

    private static let keys: [(time: CGFloat, tilt: CGFloat)] = [
        (0, 0), (0.16, -0.07), (0.66, 1.06), (0.84, 0.95), (1, 1.02), (1.15, 1), (2.3, 1), (2.5, 1.07), (3, -0.06), (3.2, 0),
    ]
    static let length: CGFloat = 3.2
    /// It can lie there as long as it wants in between.
    static let lying: ClosedRange<CGFloat> = 1.2...2.25

    static func tilt(at time: CGFloat) -> CGFloat {
        guard time > 0, let next = keys.firstIndex(where: { time < $0.time }) else { return 0 }
        let (from, to) = (keys[next - 1], keys[next])
        var t = (time - from.time) / (to.time - from.time)
        // It loses its balance slowly and falls fast.
        t = next == 2 ? 0.45 * t * t * (3 - 2 * t) + 0.55 * t * t : t * t * (3 - 2 * t)
        let rocking = next == 6 ? sin((time - from.time) * 6.5) * 0.022 * sin(.pi * (time - from.time) / (to.time - from.time)) : 0
        return from.tilt + (to.tilt - from.tilt) * t + rocking
    }
}
