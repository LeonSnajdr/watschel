import Foundation
import Testing

@testable import WatschelCore

private func piece(_ id: String) -> Piece { Piece.builtIn.first { $0.id == id }! }

@Suite struct ClothesTests {
    @Test func builtInPiecesAreUnique() {
        #expect(Set(Piece.builtIn.map(\.id)).count == Piece.builtIn.count)
        #expect(Piece.builtIn.allSatisfy { $0.cells.contains { $0 != Piece.clear } })
    }

    @Test func seasonalPiecesExistForEveryMonth() {
        for month in 1...12 {
            for slot in Piece.Slot.allCases {
                for kind in [Kind.mama, .chick] {
                    guard let id = Season.piece(slot, for: kind, month: month) else { continue }
                    #expect(Piece.builtIn.contains { $0.id == id && $0.slot == slot })
                }
            }
        }
        #expect(Season.piece(.head, for: .mama, month: 12) == "santa")
        #expect(Season.piece(.head, for: .mama, month: 1) == "beanie")
    }

    @Test func nakedDuckKeepsItsSize() {
        #expect(Sprites.grid(.mama, .stand).count == 17)
        #expect(Sprites.grid(.mama, .stand).allSatisfy { $0.count == 20 })
        #expect(Sprites.grid(.chick, .stand).allSatisfy { $0.count == 12 })
    }

    @Test func hatGrowsUpwards() {
        let grid = Sprites.grid(.mama, .stand, wearing: [piece("beanie")])
        #expect(grid.count == 21)
        #expect(grid[0][9 + 3] == 0xFFF8EC)
        #expect(Array(grid[6...]) == Array(Sprites.grid(.mama, .stand)[2...]))
    }

    @Test func wideHatKeepsFeetCentred() {
        let naked = Sprites.grid(.chick, .stand)
        let grid = Sprites.grid(.chick, .stand, wearing: [piece("santa")])
        #expect(grid.allSatisfy { $0.count == 14 })
        #expect(Array(grid.last!.dropFirst().dropLast()) == naked.last!)
    }

    @Test func everyPieceFitsEveryPose() {
        for kind in [Kind.mama, .chick] {
            for pose in [Pose.stand, .step, .sit, .sleep, .happy, .flap] {
                for piece in Piece.builtIn + [Piece(name: "", slot: .neck, cells: Piece.empty.map { _ in 0 })] {
                    let grid = Sprites.grid(kind, pose, wearing: [piece])
                    #expect(grid.allSatisfy { $0.count == grid[0].count })
                }
            }
        }
    }

    @Test func tintChangesOnlyMainColours() {
        let beanie = piece("beanie")
        let blue = beanie.tinted(0x3D78B8)
        #expect(blue.cells.contains(0x3D78B8))
        #expect(!blue.cells.contains(0xD8434E))
        #expect(blue.cells.filter { $0 == 0xFFF8EC } == beanie.cells.filter { $0 == 0xFFF8EC })
        #expect(beanie.defaultTint == 0xD8434E)
        #expect(beanie.tinted(-5) == beanie)
        #expect(!piece("crown").canBeTinted)

        // Any colour works and stays different from its shade.
        for color in [0x000000, 0xFFFFFF, 0x12AB90] {
            let own = beanie.tinted(color)
            #expect(own.cells.contains(color))
            #expect(Set(own.cells).count == Set(beanie.cells).count)
        }
    }

    @Test func colorsSurviveConversion() {
        for color in Piece.tints.map(\.main) + [0x000000, 0xFFFFFF, 0x808080, 0xFF0001, 0x00FF7F, 0x0102FF] {
            #expect(HSV(rgb: color).rgb == color)
        }
    }

    @Test func outfitFindsPieces() {
        var outfit = Outfit()
        #expect(outfit.pieces(for: .mama, month: 1, from: Piece.builtIn).map(\.id) == ["scarf", "beanie"])
        #expect(outfit.pieces(for: .mama, month: 7, from: Piece.builtIn).map(\.id) == ["straw"])
        outfit[.neck] = .nothing
        outfit[.head] = .piece("deleted")
        #expect(outfit.pieces(for: .mama, month: 1, from: Piece.builtIn).isEmpty)
    }

    @Test func outfitSurvivesSaving() throws {
        var outfit = Outfit()
        outfit[.head] = .piece("rain", tint: 0x12AB90)
        #expect(try JSONDecoder().decode(Outfit.self, from: JSONEncoder().encode(outfit)) == outfit)
    }

    @Test func sharedFileIsChecked() throws {
        let good = Piece(name: "Hut", slot: .head, cells: piece("rain").cells)
        #expect(try JSONDecoder().decode(Piece.self, from: JSONEncoder().encode(good)) == good)

        func fails(_ cells: [Int]) -> Bool {
            let json = #"{"id":"a","name":"b","slot":"head","cells":\#(cells)}"#
            return (try? JSONDecoder().decode(Piece.self, from: Data(json.utf8))) == nil
        }
        #expect(fails([1, 2, 3]))
        #expect(fails(Piece.empty))
        #expect(fails([0x1000000] + Piece.empty.dropFirst()))
        #expect(fails([-2] + Piece.empty.dropFirst()))
    }

    @Test func fastStrokeHasNoGaps() {
        let line = Piece.line(from: (-3, 0), to: (10, 4))
        #expect(Set(line).count == 14)
        #expect(Piece.line(from: (2, 2), to: (2, 2)).allSatisfy { $0 == Piece.index(column: 2, row: 2) })
        // Outside the paint area nothing happens.
        #expect(Piece.line(from: (20, 20), to: (21, 20)).isEmpty)
    }

    @Test func brokenEntryKeepsTheOthers() throws {
        let piece = try String(decoding: JSONEncoder().encode(Piece.builtIn[0]), as: UTF8.self)
        let loaded: [Piece?] = decodeEach(Data("[\(piece), {\"id\": \"x\"}, \(piece)]".utf8))
        #expect(loaded == [Piece.builtIn[0], nil, Piece.builtIn[0]])
    }
}
