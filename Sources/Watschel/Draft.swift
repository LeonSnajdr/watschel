import WatschelCore

/// A piece while it is painted. Everything but the undo steps survives quitting the app.
struct Draft: Codable {
    /// Stays the same, whatever happens in other windows.
    let duck: Int
    let slot: Piece.Slot
    let id: String?
    let name: String?
    private let original: [Int]
    var cells: [Int]
    var history: [[Int]] = []
    var color = 0xD8434E
    var erases = false

    private enum CodingKeys: CodingKey { case duck, slot, id, name, original, cells, color }

    /// - Parameter piece: nil for a new one.
    init(_ piece: Piece? = nil, duck: Int, slot: Piece.Slot) {
        self.duck = duck
        self.slot = slot
        id = piece?.id
        name = piece?.name
        original = piece?.cells ?? Piece.empty
        cells = original
    }

    /// For drafts that come from the disk.
    var isValid: Bool { cells.count == Piece.empty.count && (0...AppModel.maxChicks).contains(duck) }
    var isEmpty: Bool { cells == Piece.empty }
    var isChanged: Bool { cells != original }

    mutating func undo() {
        if let last = history.popLast() { cells = last }
    }
}
