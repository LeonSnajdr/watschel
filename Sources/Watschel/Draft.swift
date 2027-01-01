import WatschelCore

/// A piece while it is painted. Everything but the undo steps survives quitting the app.
struct Draft: Codable {
    /// Stays the same, whatever happens in other windows.
    let duck: Int
    let slot: Piece.Slot
    let id: String?
    /// As typed.
    var name: String { didSet { name = Piece.shortened(name) } }
    private let originalName: String
    private let original: [Int]
    var cells: [Int]
    private(set) var history: [[Int]] = []
    /// What was undone, the next one last.
    private(set) var future: [[Int]] = []
    var color = 0xD8434E
    var erases = false

    private enum CodingKeys: CodingKey { case duck, slot, id, name, originalName, original, cells, color }

    /// - Parameter piece: nil for a new one.
    init(_ piece: Piece? = nil, duck: Int, slot: Piece.Slot) {
        self.duck = duck
        self.slot = slot
        id = piece?.id
        name = piece?.name ?? ""
        originalName = name
        original = piece?.cells ?? Piece.empty
        cells = original
    }

    /// Version 1.0 saved no name for new pieces.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        duck = try values.decode(Int.self, forKey: .duck)
        slot = try values.decode(Piece.Slot.self, forKey: .slot)
        id = try values.decodeIfPresent(String.self, forKey: .id)
        let name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
        self.name = name
        originalName = try values.decodeIfPresent(String.self, forKey: .originalName) ?? name
        original = try values.decode([Int].self, forKey: .original)
        cells = try values.decode([Int].self, forKey: .cells)
        color = try values.decode(Int.self, forKey: .color)
    }

    /// For drafts that come from the disk.
    var isValid: Bool { cells.count == Piece.empty.count && (0...AppModel.maxChicks).contains(duck) }
    var isEmpty: Bool { cells == Piece.empty }
    var isChanged: Bool { cells != original || name != originalName }
    /// Every piece needs a name.
    var hasName: Bool { !name.allSatisfy(\.isWhitespace) }

    /// Call it after a change, with the cells before.
    mutating func remember(_ before: [Int]) {
        history.append(before)
        future = []
    }

    mutating func undo() {
        guard let last = history.popLast() else { return }
        future.append(cells)
        cells = last
    }

    mutating func redo() {
        guard let next = future.popLast() else { return }
        history.append(cells)
        cells = next
    }
}
