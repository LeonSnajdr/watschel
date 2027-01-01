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

    /// `o` outline, `s` shade, `w` snow.
    public static func snowball(radius: Int) -> [[Character]] {
        (-radius...radius).map { y in
            (-radius...radius).map { x in
                let distance = Double(x * x + y * y).squareRoot()
                if distance > Double(radius) + 0.3 { return "." }
                if distance > Double(radius) - 0.75 { return radius > 1 ? "o" : "w" }
                return Double(x + y) > Double(radius) * 0.55 || Double(y) > Double(radius) * 0.45 ? "s" : "w"
            }
        }
    }

    /// The finished snowman. Balls overlap by one pixel, like `Snowman.lift` stacks them.
    public static let snowman: [[Character]] = {
        let hat = 3
        let middle = 8
        let height = Snowman.lift(2) + 2 * Snowman.radii[2] + 1
        var rows = [[Character]](repeating: [Character](repeating: ".", count: 2 * middle + 1), count: height + hat)
        for (i, radius) in Snowman.radii.enumerated() {
            for (y, row) in snowball(radius: radius).enumerated() {
                let top = rows.count - Snowman.lift(i) - 2 * radius - 1
                for (x, key) in row.enumerated() where key != "." { rows[top + y][middle - radius + x] = key }
            }
        }
        func draw(_ row: Int, _ column: Int, _ art: String) {
            for (i, key) in art.enumerated() where key != "." { rows[row][column + i] = key }
        }
        draw(0, middle, "v")
        draw(1, middle - 2, "rrrrr")
        draw(2, middle - 3, "rrrrrrr")
        draw(3, middle - 3, "rrrrrrr")
        draw(5, middle - 1, "k.k")
        draw(7, middle, "ccc")
        draw(12, middle, "k")
        draw(15, middle, "k")
        draw(10, 0, "b...............b")
        draw(11, 0, ".b.............b.")
        draw(12, 0, "..b...........b..")
        draw(13, 0, "...b.........b...")
        return rows
    }()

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
