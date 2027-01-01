import AppKit
import WatschelCore

@MainActor
enum SpriteImages {
    static let bread = image(Sprites.bread, ["o": 0x8A5A2B, "b": 0xD99A4E, "c": 0xFBE3B5])
    static let heart = image(Sprites.heart, ["h": 0xEC5F78])
    static let gift = image(Sprites.gift, ["r": 0xEC5F78, "p": 0xD9A066])
    static let snore = image(Sprites.snore, ["z": 0x8FA3C7])

    /// Half points are whole pixels on Retina displays, so all sprite pixels get the same size.
    static func crisp(_ pixel: CGFloat) -> CGFloat { (pixel * 2).rounded() / 2 }

    /// Silhouette with an eye, tinted by the menu bar.
    static let menuBarIcon: NSImage = {
        let rows = Sprites.pixels(.mama, .sit)
        let colors = Dictionary(uniqueKeysWithValues: "wsobdc".map { ($0, 0x000000) })
        let silhouette = image(rows, colors)
        let icon = NSImage(size: NSSize(width: 20, height: 15), flipped: false) { rect in
            let context = NSGraphicsContext.current?.cgContext
            context?.interpolationQuality = .none
            context?.draw(silhouette, in: rect)
            return true
        }
        icon.isTemplate = true
        icon.accessibilityDescription = "Watschel"
        return icon
    }()

    static func duck(_ kind: Kind, _ pose: Pose, wearing pieces: [Piece] = []) -> CGImage {
        image(Sprites.grid(kind, pose, wearing: pieces))
    }

    private struct Portrait: Hashable {
        let kind: Kind
        let pieces: [Piece]
        let firstRow: Int
    }

    /// Mixing a colour draws all tiles again and again, but only one of them changes.
    private static var portraits: [Portrait: CGImage] = [:]

    /// Head of a standing duck with room for the clothes, for tiles and buttons.
    static func portrait(_ kind: Kind, wearing pieces: [Piece], from firstRow: Int) -> CGImage {
        let key = Portrait(kind: kind, pieces: pieces, firstRow: firstRow)
        if let known = portraits[key] { return known }
        if portraits.count >= 200 { portraits = [:] }
        let portrait = drawPortrait(kind, wearing: pieces, from: firstRow)
        portraits[key] = portrait
        return portrait
    }

    private static func drawPortrait(_ kind: Kind, wearing pieces: [Piece], from firstRow: Int) -> CGImage {
        let size = 17
        let grid = Sprites.grid(kind, .stand, wearing: pieces)
        let standing = Sprites.grid(kind, .stand)
        let top = grid.count - standing.count + firstRow
        let left = (grid[0].count - standing[0].count) / 2 + Sprites.headColumn(kind) - 4
        return image(
            (top..<top + size).map { y in
                (left..<left + size).map { x in
                    grid.indices.contains(y) && grid[y].indices.contains(x) ? grid[y][x] : Piece.clear
                }
            })
    }

    /// Only the clothes, for dragging.
    static func clothes(_ piece: Piece) -> CGImage {
        let width = Piece.columns.count
        return image((0..<Piece.rows.count).map { row in Array(piece.cells[row * width..<(row + 1) * width]) })
    }

    static func particles(_ season: Season) -> [CGImage] {
        switch season {
        case .winter: [image(Sprites.flake, ["v": 0xFFFFFF]), image(Sprites.snow, ["v": 0xFFFFFF])]
        case .spring: [image(Sprites.petal, ["p": 0xF7B3C8, "d": 0xEC8FAC])]
        case .autumn:
            [image(Sprites.leaf, ["l": 0xD9692B, "d": 0x9C4518]), image(Sprites.leaf, ["l": 0xE0A62F, "d": 0xA87416])]
        case .summer: []
        }
    }

    static let butterflies = [0x7C8FF0, 0xF0A04B].map { color in
        Sprites.butterfly.map { image($0, ["b": color, "k": 0x2F2B33]) }
    }

    private static func image(_ rows: [[Character]], _ colors: [Character: Int]) -> CGImage {
        image(rows.map { $0.map { colors[$0] ?? Piece.clear } })
    }

    private static func image(_ grid: [[Int]]) -> CGImage {
        let width = grid[0].count
        let context = CGContext(
            data: nil, width: width, height: grid.count, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for (y, row) in grid.enumerated() {
            for (x, color) in row.enumerated() where color != Piece.clear {
                context.setFillColor(
                    red: CGFloat(color >> 16 & 0xFF) / 255, green: CGFloat(color >> 8 & 0xFF) / 255,
                    blue: CGFloat(color & 0xFF) / 255, alpha: 1)
                context.fill(CGRect(x: x, y: grid.count - 1 - y, width: 1, height: 1))
            }
        }
        return context.makeImage()!
    }
}
