public enum Kind: Sendable {
    case mama, chick
}

public enum Pose: Hashable, Sendable {
    case stand, step, sit, sleep, happy, flap
}

/// Pixel art as rows of colour keys, facing right.
/// Ducks: `.` clear, `w` body, `s` shade, `o` outline, `b` beak, `d` dark beak, `e` eye, `c` cheek.
public enum Sprites {
    public static func pixels(_ kind: Kind, _ pose: Pose) -> [[Character]] {
        let isMama = kind == .mama
        var rows = (isMama ? mama : chick).split(separator: "\n").map(Array.init)
        let eyeX = isMama ? 13 : 6
        let eyeY = 3

        switch pose {
        case .stand:
            break
        case .step:
            if isMama {
                rows[15] = Array(".....bb....bb.......")
                rows[16] = Array(".....bbb...bbb......")
            } else {
                rows[11] = Array("..bb...bb...")
            }
        case .sit:
            rows.removeLast(isMama ? 2 : 1)
        case .sleep:
            rows.removeLast(isMama ? 2 : 1)
            rows[eyeY][eyeX] = "w"
            for x in eyeX - 1...eyeX + 1 { rows[eyeY + 1][x] = "e" }
        case .happy:
            rows.removeLast(isMama ? 2 : 1)
            rows[eyeY + 1][eyeX] = "w"
            rows[eyeY + 1][eyeX - 1] = "e"
            rows[eyeY + 1][eyeX + 1] = "e"
        case .flap:
            if isMama {
                // Remove the folded wing before drawing the raised one.
                for y in 9...12 { rows[y] = rows[y].map { $0 == "s" ? "w" : $0 } }
            }
            for (y, from, to) in isMama ? mamaWing : chickWing {
                for x in from...to { rows[y][x] = "s" }
                if from > 0 { rows[y][from - 1] = "o" }
                if y < (isMama ? 7 : 6) { rows[y][to + 1] = "o" }
            }
        }
        return rows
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
