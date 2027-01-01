#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

public enum Kind: Sendable {
    case mama, chick
}

/// What a duck looks like: legs, wings and face do not depend on each other.
public struct Pose: Hashable, Sendable {
    public enum Legs: Hashable, Sendable {
        case stand, step
        /// Sits on its feet, which disappear row by row.
        case tucked(Int)
    }
    public enum Eyes: Hashable, Sendable {
        case open, half, closed, happy
        /// A spiral that turns, 0 to 7.
        case dizzy(Int)
    }

    public var legs = Legs.stand
    public var eyes = Eyes.open
    /// Red cheeks: none, small or big.
    public var blush = 0
    public var yawns = false
    public var flaps = false

    /// Rows of the sprite that belong to the feet.
    static func feet(_ kind: Kind) -> Int { kind == .mama ? 2 : 1 }

    public static let stand = Pose()
    public static let step = Pose(legs: .step)
    public static let sit = Pose(legs: .tucked(2))
    public static let sleep = Pose(legs: .tucked(2), eyes: .closed)
    public static let happy = Pose(legs: .tucked(2), eyes: .happy)
    public static let flap = Pose(flaps: true)
    public static let dizzy = Pose(eyes: .dizzy(0))
    public static let yawn = Pose(legs: .tucked(2), eyes: .closed, yawns: true)
}

/// Pixel art as rows of colour keys, facing right.
/// Ducks: `.` clear, `w` body, `s` shade, `o` outline, `b` beak, `d` dark beak, `e` eye, `c` cheek, `r` red cheek, `m` mouth.
public enum Sprites {
    public static func pixels(_ kind: Kind, _ pose: Pose) -> [[Character]] {
        let isMama = kind == .mama
        var rows = (isMama ? mama : chick).split(separator: "\n").map(Array.init)
        let eyeX = isMama ? 13 : 6
        let eyeY = 3

        switch pose.eyes {
        case .open: break
        case .half: rows[eyeY][eyeX] = "w"
        case .closed:
            rows[eyeY][eyeX] = "w"
            for x in eyeX - 1...eyeX + 1 { rows[eyeY + 1][x] = "e" }
        case .happy:
            rows[eyeY + 1][eyeX] = "w"
            rows[eyeY + 1][eyeX - 1] = "e"
            rows[eyeY + 1][eyeX + 1] = "e"
        case .dizzy(let turn):
            let ring = [(-1, 2), (0, 2), (1, 2), (1, 3), (1, 4), (0, 4), (-1, 4), (-1, 3)]
            rows[eyeY][eyeX] = "w"
            rows[eyeY + 1][eyeX] = "w"
            for i in 0..<5 {
                let (x, y) = ring[(turn + i) % 8]
                rows[y][eyeX + x] = "e"
            }
        }
        if pose.blush > 0 { for x in pose.blush > 1 ? eyeX - 2...eyeX + 1 : eyeX - 1...eyeX { rows[eyeY + 2][x] = "r" } }
        if pose.yawns {
            for x in rows[eyeY].indices where rows[eyeY][x] == "b" {
                rows[eyeY - 1][x] = "b"
                rows[eyeY][x] = "m"
                rows[eyeY + 1][x] = "m"
                rows[eyeY + 2][x] = "d"
            }
        }
        if pose.flaps {
            if isMama {
                // Remove the folded wing before drawing the raised one.
                for y in 9...12 { rows[y] = rows[y].map { $0 == "s" ? "w" : $0 } }
            }
            for (y, from, to) in wing(kind) {
                for x in from...to { rows[y][x] = "s" }
                if from > 0 { rows[y][from - 1] = "o" }
                if y < (isMama ? 7 : 6) { rows[y][to + 1] = "o" }
            }
        }
        switch pose.legs {
        case .stand: break
        case .step:
            if isMama {
                rows[15] = Array(".....bb....bb.......")
                rows[16] = Array(".....bbb...bbb......")
            } else {
                rows[11] = Array("..bb...bb...")
            }
        case .tucked(let hidden): rows.removeLast(min(hidden, Pose.feet(kind)))
        }
        return rows
    }

    /// The middle of the head, seen from the middle of the sprite.
    public static func headOffset(_ kind: Kind) -> CGFloat { kind == .mama ? 3 : 1 }

    /// Rows with the columns of a raised wing.
    static func wing(_ kind: Kind) -> [(Int, Int, Int)] { kind == .mama ? mamaWing : chickWing }

    /// Left edge of the head.
    public static func headColumn(_ kind: Kind) -> Int { kind == .mama ? 9 : 2 }

    /// RGB colours row by row, `Piece.clear` where nothing is. Grows if clothes stick out at the top, and equally on
    /// both sides if they stick out there, so that the feet stay in the middle.
    public static func grid(_ kind: Kind, _ pose: Pose, wearing pieces: [Piece] = []) -> [[Int]] {
        let colors = colors(kind)
        let rows = pixels(kind, pose).map { $0.map { colors[$0] ?? Piece.clear } }
        let width = rows[0].count
        var top = 0
        var side = 0
        for piece in pieces {
            piece.forEachCell { column, row, _ in
                let x = headColumn(kind) + column
                top = max(top, -row)
                side = max(side, -x, x - width + 1)
            }
        }

        let edge = [Int](repeating: Piece.clear, count: side)
        var grid = [[Int]](repeating: [Int](repeating: Piece.clear, count: width + 2 * side), count: top)
        grid += rows.map { edge + $0 + edge }
        for piece in pieces {
            piece.forEachCell { column, row, color in
                // Sitting ducks are shorter, long scarves end at the ground.
                guard top + row < grid.count else { return }
                grid[top + row][side + headColumn(kind) + column] = color
            }
        }
        return grid
    }

    static func colors(_ kind: Kind) -> [Character: Int] {
        let body: [Character: Int] =
            kind == .mama
            ? ["w": 0xFFFAF0, "s": 0xDCCFB8, "o": 0x6B5140]
            : ["w": 0xFFD95A, "s": 0xEEB437, "o": 0x8A5A1E]
        return body.merging(["b": 0xF58A2C, "d": 0xD66D17, "e": 0x33241C, "c": 0xF9B0A0, "m": 0xA8433F, "r": 0xF0647A]) { first, _ in first }
    }

    public static let bread: [[Character]] = """
        .oooooo.
        obbbbbbo
        obccccbo
        obccccbo
        .occcco.
        .occcco.
        .occcco.
        .oooooo.
        """.split(separator: "\n").map(Array.init)

    public static let star: [[Character]] = """
        ..y..
        ..y..
        yyyyy
        .yyy.
        .y.y.
        """.split(separator: "\n").map(Array.init)

    public static let exclamation: [[Character]] = """
        rr
        rr
        rr
        ..
        rr
        """.split(separator: "\n").map(Array.init)

    public static let heart: [[Character]] = """
        .h.h.
        hhhhh
        hhhhh
        .hhh.
        ..h..
        """.split(separator: "\n").map(Array.init)

    public static let gift: [[Character]] = """
        ..rr..rr..
        .r..rr..r.
        ..rrrrrr..
        pppprrpppp
        pppprrpppp
        rrrrrrrrrr
        pppprrpppp
        pppprrpppp
        pppprrpppp
        """.split(separator: "\n").map(Array.init)

    /// `k` and `K` flame, `w` candle and plate.
    public static func cake(isLit: Bool) -> [[Character]] {
        (isLit ? ["......K......", "......k......"] : [".............", "............."])
            .map(Array.init) + cakeWithoutFlame
    }

    private static let cakeWithoutFlame: [[Character]] = """
        ......v......
        ......v......
        ...ppppppp...
        ..ppvpppvpp..
        ..nnnnnnnnn..
        .ppppppppppp.
        .vppvppvppvp.
        .nnnnnnnnnnn.
        .nnnnnnnnnnn.
        wwwwwwwwwwwww
        """.split(separator: "\n").map(Array.init)

    public static let bouquet: [[Character]] = """
        ..p.r.p..
        .pypryrp.
        ..pryrp..
        .ggprpgg.
        ..ggggg..
        ...vvv...
        ..vpppv..
        ...vvv...
        ..vvvvv..
        """.split(separator: "\n").map(Array.init)

    /// `o` outline, `s` shade, `w` snow, the rest belongs to a snowman. The lowest row is the ground, the middle column
    /// the middle of the ball.
    public static func ball(_ look: BallLook) -> [[Character]] {
        let radius = Double(look.size) / 2
        let middle = look.middle
        var cells: [(x: Int, y: Int, key: Character)] = []
        for y in -middle...middle {
            for x in -middle...middle {
                let distance = Double(x * x + y * y).squareRoot()
                if distance > radius + 0.3 { continue }
                var key: Character = Double(x - y) > radius * 0.55 || Double(-y) > radius * 0.45 ? "s" : "w"
                if distance > radius - 0.75 {
                    key = radius > 1.9 ? "o" : x - y > 1 ? "s" : "w"
                } else if key == "w", radius > 2, isSpot(Double(x), Double(y), radius, look.turn) {
                    key = "s"
                }
                cells.append((x, y + middle, key))
            }
        }
        switch look.part {
        case .plain: break
        case .middle(let arms, let hasButtons):
            if hasButtons { cells += [(0, middle + 1, "k"), (0, middle - (radius < 3 ? 1 : 2), "k")] }
            for i in 0..<arms { cells += [(middle + i, middle + i, "b"), (-middle - i, middle + i, "b")] }
        case .head(let eyes, let hasNose, let hat):
            if let eyes { cells += [(-1, middle + 1 + eyes, "k"), (1, middle + 1 + eyes, "k")] }
            if hasNose { cells += (0...2).map { ($0, middle - 1, "c") } }
            if let hat {
                let side = Int(radius.rounded())
                let brim = 2 * middle + hat
                for x in -side...side { cells += [(x, brim, "R"), (x, brim + 1, "r")] }
                for x in 1 - side..<side { cells.append((x, brim + 2, "r")) }
                cells.append((0, brim + 3, "v"))
            }
        }
        let side = cells.map { abs($0.x) }.max()!
        let top = cells.map(\.y).max()!
        var rows = [[Character]](repeating: [Character](repeating: ".", count: 2 * side + 1), count: top + 1)
        for cell in cells where cell.y >= 0 { rows[top - cell.y][side + cell.x] = cell.key }
        return rows
    }

    /// Three spots that show how it turns.
    private static func isSpot(_ x: Double, _ y: Double, _ radius: Double, _ turn: Int) -> Bool {
        (0..<3).contains { i in
            let angle = Double(i) * 2.1 - Double(turn) * .pi / 4
            let distance = radius * (0.35 + 0.13 * Double(i))
            return hypot(x - cos(angle) * distance, y - sin(angle) * distance) < 0.62
        }
    }

    /// The same picture with snow on top of everything, but not on eyes and beak.
    /// - Parameter layers: 1 to 3.
    public static func snowy(_ grid: [[Int]], _ kind: Kind, layers: Int) -> [[Int]] {
        guard let first = grid.first else { return grid }
        let colors = colors(kind)
        let face = Set("ebdm".compactMap { colors[$0] })
        var rows = [[Int](repeating: Piece.clear, count: first.count)] + grid
        for x in first.indices {
            guard let top = rows.firstIndex(where: { $0[x] != Piece.clear }), top <= rows.count - 4,
                !face.contains(rows[top][x])
            else { continue }
            rows[top - 1][x] = 0xFFFFFF
            for y in top..<top + layers where rows[y][x] != Piece.clear && !face.contains(rows[y][x]) {
                rows[y][x] = y == top + layers - 1 ? 0xDCE8F4 : 0xFFFFFF
            }
        }
        return rows
    }

    /// Pennants between two posts, for the top edge of a window.
    public static func garland(_ count: Int) -> [[Character]] {
        let colors: [Character] = ["p", "b", "y", "g", "r"]
        var rows = [[Character]](repeating: [Character](repeating: ".", count: count * 7 + 2), count: 10)
        for row in rows.indices {
            rows[row][0] = "w"
            rows[row][count * 7 + 1] = "w"
        }
        for i in 0..<count {
            let color = colors[i % colors.count]
            let sag = [0, 1, 2, 1, 0][i % 5]
            for (row, cells) in [0..<5, 0..<5, 1..<4, 2..<3].enumerated() {
                for x in cells { rows[sag + row][i * 7 + 2 + x] = color }
            }
        }
        return rows
    }

    public static let confetti: [[Character]] = [["p", "p"]]

    public static let flake: [[Character]] = [Array(".v."), Array("vvv"), Array(".v.")]
    public static let snow: [[Character]] = [["v"]]
    public static let petal: [[Character]] = [["p", "p"], ["p", "d"]]
    public static let leaf: [[Character]] = [Array(".l."), Array("lld"), Array("dl.")]
    public static let butterfly: [[[Character]]] = [
        [Array("b.b"), Array("bkb"), Array("bkb"), Array(".k.")], [Array("..."), Array("bkb"), Array(".k."), Array(".k.")],
    ]

    public static let snore: [[Character]] = """
        zzzz
        ..z.
        .z..
        zzzz
        """.split(separator: "\n").map(Array.init)

    private static let mamaWing = [(3, 3, 3), (4, 3, 4), (5, 3, 5), (6, 4, 6), (7, 5, 7), (8, 5, 8), (9, 5, 9)]
    private static let chickWing = [(4, 0, 1), (5, 0, 2), (6, 1, 3), (7, 2, 4)]

    private static let mama = """
        ...........oooo.....
        ..........owwwwo....
        .........owwwwwwo...
        .........owwwewwobb.
        .........owwwewwbbbb
        .........owwccwwodd.
        ..o......owwwwwwo...
        .owoooooowwwwwwo....
        .owwwwwwwwwwwwwo....
        .owwwssssswwwwwwo...
        .owwswwwwwswwwwwo...
        ..owwsswwwswwwwwo...
        ..owwwwssswwwwwo....
        ...oowwwwwwwwoo.....
        .....oooooooo.......
        ......bb..bb........
        ......bbb.bbb.......
        """

    private static let chick = """
        ....oooo....
        ...owwwwo...
        ..owwwwwwo..
        ..owwwewwobb
        ..owwwewwbb.
        o.owwccwwo..
        wowwwwwwo...
        owwwsswwwo..
        owwsssswwo..
        .owwwwwwwo..
        ..ooooooo...
        ...bb.bb....
        """
}
