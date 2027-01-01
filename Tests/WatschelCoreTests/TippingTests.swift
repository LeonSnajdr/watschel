import Foundation
import Testing

@testable import WatschelCore

@Suite struct TippingTests {
    private static let steps = stride(from: 0, through: Tipping.length, by: 0.1).map { time in
        let tilt = Tipping.tilt(at: time)
        return Tipping(tilt: tilt, headTilt: tilt, kick: 1, phase: time * 15, tuck: 0)
    }

    /// Every cell painted, in the same order as the colours.
    private static let painted = Piece.Slot.allCases.map { slot in
        Piece(id: slot.rawValue, name: "", slot: slot, cells: Array(0..<Piece.empty.count).map { $0 + 1 })
    }

    @Test(arguments: [Kind.mama, .chick]) func nothingIsCutOff(kind: Kind) {
        for step in Self.steps {
            for piece in Piece.builtIn + [.party, .nightcap] + Self.painted {
                let picture = Sprites.tipped(kind, .stand, step, wearing: [piece])
                #expect(picture.count % 8 == 0 && picture[0].count % 16 == 0)
                #expect(Set(picture.map(\.count)).count == 1)
                // Room all around, except for the ground.
                #expect(picture[0].allSatisfy { $0 == Piece.clear })
                #expect(picture.allSatisfy { $0.first == Piece.clear && $0.last == Piece.clear })
                #expect(picture.last!.contains { $0 != Piece.clear }, "stands on the ground")
            }
        }
    }

    @Test(arguments: [Kind.mama, .chick]) func paintedPiecesStayWhole(kind: Kind) {
        for step in Self.steps {
            for piece in Self.painted {
                let colors = Set(Sprites.tipped(kind, .stand, step, wearing: [piece]).joined())
                // Turning on a grid always swallows some cells.
                #expect(piece.cells.count { colors.contains($0) } > piece.cells.count * 7 / 10)
            }
        }
    }

    @Test(arguments: [Kind.mama, .chick]) func beginsLikeTheNormalPicture(kind: Kind) {
        let normal = Sprites.grid(kind, .stand)
        let first = Sprites.tipped(kind, .stand, Tipping())
        let left = (first[0].count - normal[0].count) / 2
        var different = 0
        for (y, row) in normal.enumerated() {
            for (x, color) in row.enumerated() where first[first.count - normal.count + y][left + x] != color { different += 1 }
        }
        #expect(different <= 12)
    }

    @Test func tiltIsSmooth() {
        var last: CGFloat = 0
        for time in stride(from: 0, through: 3.3, by: 1.0 / 60) {
            let tilt = Tipping.tilt(at: time)
            #expect(abs(tilt - last) < 0.06)
            last = tilt
        }
        #expect(last == 0)
    }
}
