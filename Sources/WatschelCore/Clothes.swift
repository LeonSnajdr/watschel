import Foundation

/// Something a duck can wear. Fits mama and chicks, because their heads have the same size.
public struct Piece: Codable, Hashable, Identifiable, Sendable {
    public enum Slot: String, Codable, CaseIterable, Sendable {
        case head, neck
    }

    /// Cells relative to the top left corner of the head.
    public static let columns = -3...10
    public static let rows = -5...10
    public static let clear = -1

    public let id: String
    public let name: String
    public let slot: Slot
    /// RGB colours row by row, `clear` where nothing is.
    public internal(set) var cells: [Int]

    public init(id: String = UUID().uuidString, name: String, slot: Slot, cells: [Int] = Piece.empty) {
        precondition(cells.count == Self.empty.count)
        self.id = id
        self.name = name
        self.slot = slot
        self.cells = cells
    }

    /// The same piece with another name, unless there is nothing but spaces.
    public func renamed(_ name: String) -> Piece {
        let name = Self.shortened(name.trimmingCharacters(in: .whitespacesAndNewlines))
        return name.isEmpty ? self : Piece(id: id, name: name, slot: slot, cells: cells)
    }

    public static let empty = [Int](repeating: clear, count: columns.count * rows.count)

    /// Names have to fit below a tile.
    static func shortened(_ name: String) -> String { String(name.unicodeScalars.prefix(30)) }

    public static func index(column: Int, row: Int) -> Int? {
        guard columns.contains(column), rows.contains(row) else { return nil }
        return (row - rows.lowerBound) * columns.count + column - columns.lowerBound
    }

    /// Calls `body` for every cell that is not clear.
    public func forEachCell(_ body: (_ column: Int, _ row: Int, _ color: Int) -> Void) {
        for (i, color) in cells.enumerated() where color != Self.clear {
            body(
                i % Self.columns.count + Self.columns.lowerBound, i / Self.columns.count + Self.rows.lowerBound, color)
        }
    }

    /// Pieces also come from files of other people, so nothing is taken for granted.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = Self.shortened(try values.decode(String.self, forKey: .name))
        slot = try values.decode(Slot.self, forKey: .slot)
        cells = try values.decode([Int].self, forKey: .cells)
        guard !id.isEmpty, id.count <= 50, cells.count == Self.empty.count,
            cells.allSatisfy({ (Self.clear...0xFFFFFF).contains($0) }), cells.contains(where: { $0 != Self.clear })
        else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a piece"))
        }
    }

    // MARK: Colours

    /// Main and second colour.
    public static let tints: [(main: Int, second: Int)] = [
        (0xD8434E, 0xB22F3C), (0xE8853A, 0xC4661F), (0xF4CF58, 0xD9A832), (0x63A557, 0x46833C),
        (0x3D78B8, 0x6FA3DC), (0x9B6FC4, 0x7A4FA3), (0xF48FB1, 0xD9658F), (0x2F2B33, 0x4A4650),
    ]

    /// Only our own pieces can be tinted, painted ones have exactly the colours they were painted with.
    public var canBeTinted: Bool { Self.mainColors[id] != nil }

    /// RGB colour.
    public var defaultTint: Int? { Self.mainColors[id]?[0] }

    /// - Parameter tint: any RGB colour for the main parts, the second colour follows.
    public func tinted(_ tint: Int?) -> Piece {
        guard let tint, (0...0xFFFFFF).contains(tint), tint != defaultTint, let colors = Self.mainColors[id]
        else { return self }
        let second = Self.tints.first { $0.main == tint }?.second ?? Self.shade(tint)
        var result = self
        result.cells = cells.map { cell in
            if cell == colors[0] { return tint }
            return colors.count > 1 && cell == colors[1] ? second : cell
        }
        return result
    }

    /// Darker, or lighter if the colour is already dark.
    private static func shade(_ color: Int) -> Int {
        var hsv = HSV(rgb: color)
        hsv.value = hsv.value > 0.35 ? hsv.value * 0.78 : hsv.value + 0.15
        return hsv.rgb
    }

    // MARK: Painting

    /// All cells between two points, so that fast strokes have no gaps.
    public static func line(from start: (column: Int, row: Int), to end: (column: Int, row: Int)) -> [Int] {
        let steps = max(abs(end.column - start.column), abs(end.row - start.row), 1)
        return (0...steps).compactMap { step in
            let t = Double(step) / Double(steps)
            return index(
                column: start.column + Int((Double(end.column - start.column) * t).rounded()),
                row: start.row + Int((Double(end.row - start.row) * t).rounded()))
        }
    }
}

// MARK: Built-in pieces

extension Piece {
    private static let palette: [Character: Int] = [
        "R": 0xD8434E, "r": 0xB22F3C, "V": 0xFFF8EC, "v": 0xD9D6D0, "Y": 0xF4CF58, "y": 0xD9A832, "K": 0x2F2B33,
        "N": 0x9A6234, "n": 0x744521, "P": 0xF48FB1, "p": 0xD9658F, "B": 0x8FB7F0, "G": 0x63A557, "L": 0x3D78B8,
        "S": 0xF7DC6F, "s": 0xE0B93C,
    ]

    private static let mainColors: [String: [Int]] = [
        "beanie": "Rr", "santa": "Rr", "straw": "R", "rain": "Yy", "bow": "Pp", "shades": "K",
        "scarf": "LB", "bandana": "R", "tie": "Rr", "bell": "G",
    ].mapValues { $0.map { palette[$0]! } }

    /// Art lines: row, first column, colour keys.
    private init(_ id: String, _ name: String, _ slot: Slot, _ art: [(Int, Int, String)]) {
        var cells = Self.empty
        for (row, column, keys) in art {
            for (i, key) in keys.enumerated() where key != "." {
                cells[Self.index(column: column + i, row: row)!] = Self.palette[key]!
            }
        }
        self.init(id: id, name: name, slot: slot, cells: cells)
    }

    static let party = Piece("party", "Partyhut", .head, [
        (-5, 0, "...YY..."), (-4, 0, "...PP..."), (-3, 0, "..BBBB.."), (-2, 0, "..PPPP.."), (-1, 0, ".BBBBBB."),
        (0, 0, ".PPPPPP."),
    ])
    public static let nightcap = Piece("nightcap", "Schlafmütze", .head, [
        (-3, 0, "..LLLL.."), (-2, 0, "LLLLLLL."), (-1, -2, "LLLLLLLLL"), (0, -3, "LL.LLLLLLLL"),
        (1, -3, "VV.VVVVVVVV"), (2, -3, "VV"),
    ])
    static let flowers = builtIn.first { $0.id == "flowers" }!
    static let bow = builtIn.first { $0.id == "bow" }!

    public static let builtIn: [Piece] = [
        Piece("beanie", "Wollmütze", .head, [
            (-4, 0, "...VV..."), (-3, 0, "..RRRR.."), (-2, 0, ".RRRRRR."), (-1, 0, ".RrRrRr."), (0, 0, "RRrRrRrR"),
            (1, 0, "VvVvVvVv"),
        ]),
        Piece("santa", "Zipfelmütze", .head, [
            (-3, 0, "..RRRR.."), (-2, 0, "RRRRRRR."), (-1, -2, "RRrRRRRRR"), (0, -3, "RR.rRRRRRRR"),
            (1, -3, "VV.VvVvVvVv"), (2, -3, "VV"),
        ]),
        Piece("crown", "Krone", .head, [
            (-3, 0, "Y..YY..Y"), (-2, 0, "YY.YY.YY"), (-1, 0, "YYYYYYYY"), (0, 0, "YRYBYRYY"), (1, 0, "yyyyyyyy"),
        ]),
        Piece("frog", "Froschmütze", .head, [
            (-3, 0, ".GG..GG."), (-2, 0, "GVKGGVKG"), (-1, 0, "GGGGGGGG"), (0, 0, "GGGGGGGG"), (1, 0, "GPGGGGPG"),
        ]),
        Piece("straw", "Strohhut", .head, [
            (-3, 0, "..SSSS.."), (-2, 0, ".SSSSSS."), (-1, 0, ".SsSsSs."), (0, 0, ".RRRRRR."), (1, -2, "sSSSSSSSSSSs"),
        ]),
        Piece("flowers", "Blumenkranz", .head, [
            (-2, 0, ".P...B.."), (-1, 0, "PYP.BYB."), (0, 0, "GPGPGBGP"), (1, 0, "G.PYPG.G"), (2, 0, "...P...."),
        ]),
        Piece("rain", "Regenhut", .head, [
            (-2, 0, "..YYYY.."), (-1, 0, ".YYYYYY."), (0, 0, ".YyYYYY."), (1, -2, "YYYYYYYYYYY"), (2, -3, "yyy"),
        ]),
        Piece("acorn", "Eichelhut", .head, [
            (-4, 0, "....n..."), (-3, 0, "...n...."), (-2, 0, "..NNNN.."), (-1, 0, ".NnNnNn."), (0, 0, "NnNnNnNn"),
            (1, 0, "nNNNNNNn"),
        ]),
        Piece("bow", "Schleife", .head, [
            (-2, -1, "PP..PP"), (-1, -1, "PPppPP"), (0, -1, "PPppPP"), (1, -1, "P....P"),
        ]),
        Piece("shades", "Sonnenbrille", .head, [(3, 0, "KKKKKKKK"), (4, 3, "KVKKK"), (5, 3, ".KKK")]),
        Piece("scarf", "Schal", .neck, [
            (6, 0, "LLLBLLBL"), (7, 0, "LLLBLLLB"), (8, 0, ".LL"), (9, 0, ".BB"), (10, 0, ".LL"),
        ]),
        Piece("bandana", "Halstuch", .neck, [(6, 0, "RRRRRRRR"), (7, 2, "RVRRV"), (8, 3, "RRR"), (9, 4, "R")]),
        Piece("tie", "Fliege", .neck, [(6, 2, "R..R"), (7, 2, "RrrR"), (8, 2, "R..R")]),
        Piece("bell", "Glöckchen", .neck, [(6, 0, "GGGGGGGG"), (7, 3, "YY"), (8, 3, "Yy")]),
    ]
}

// MARK: Seasons

public enum Season: Sendable {
    case spring, summer, autumn, winter

    public init(month: Int) {
        switch month {
        case 3...5: self = .spring
        case 6...8: self = .summer
        case 9...11: self = .autumn
        default: self = .winter
        }
    }

    /// Id of the piece ducks wear by themselves, nil if none.
    public static func piece(_ slot: Piece.Slot, for kind: Kind, month: Int) -> String? {
        let isMama = kind == .mama
        switch (Season(month: month), slot) {
        case (.spring, .head): return isMama ? "flowers" : "bow"
        case (.summer, .head): return isMama ? "straw" : "shades"
        case (.autumn, .head): return "acorn"
        case (.winter, .head): return month == 12 ? "santa" : "beanie"
        case (.autumn, .neck): return isMama ? "bandana" : "scarf"
        case (.winter, .neck): return "scarf"
        case (.spring, .neck), (.summer, .neck): return nil
        }
    }
}

/// What one duck wears.
public struct Outfit: Codable, Equatable, Sendable {
    public enum Choice: Codable, Hashable, Sendable {
        /// Changes by itself.
        case season
        case nothing
        case piece(String, tint: Int? = nil)
    }

    public var head = Choice.season
    public var neck = Choice.season

    public init() {}

    public subscript(slot: Piece.Slot) -> Choice {
        get { slot == .head ? head : neck }
        set { if slot == .head { head = newValue } else { neck = newValue } }
    }

    /// Neck first, so that it is drawn below the head.
    public func pieces(for kind: Kind, month: Int, from all: [Piece]) -> [Piece] {
        [Piece.Slot.neck, .head].compactMap { slot -> Piece? in
            switch self[slot] {
            case .nothing:
                return nil
            case .season:
                let id = Season.piece(slot, for: kind, month: month)
                return all.first { $0.id == id }
            case .piece(let id, let tint):
                return all.first { $0.id == id && $0.slot == slot }?.tinted(tint)
            }
        }
    }
}

private struct Entry<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: any Decoder) { value = try? Value(from: decoder) }
}

/// Decodes a list entry by entry, so that one broken entry does not take the others with it.
public func decodeEach<Value: Decodable>(_ data: Data) -> [Value?] {
    (try? JSONDecoder().decode([Entry<Value>].self, from: data))?.map(\.value) ?? []
}
