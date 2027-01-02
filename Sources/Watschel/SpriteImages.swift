import AppKit
import WatschelCore

@MainActor
enum SpriteImages {
    static let bread = image(Sprites.bread, ["o": 0x8A5A2B, "b": 0xD99A4E, "c": 0xFBE3B5])
    static let heart = image(Sprites.heart, ["h": 0xEC5F78])
    static let gift = image(Sprites.gift, ["r": 0xEC5F78, "p": 0xD9A066])
    static let star = image(Sprites.star, ["y": 0xF4B92E])
    static let exclamation = image(Sprites.exclamation, ["r": 0xE5484D])
    static let dust = image([["d"]], ["d": 0xEDE7DB])
    static let snore = image(Sprites.snore, ["z": 0x8FA3C7])

    static func crisp(_ pixel: CGFloat) -> CGFloat { World.crisp(pixel) }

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

    /// - Parameter snow: layers on top of everything.
    static func duck(_ kind: Kind, _ pose: Pose, wearing pieces: [Piece] = [], snow: Int = 0) -> CGImage {
        let grid = Sprites.grid(kind, pose, wearing: pieces)
        return image(snow > 0 ? Sprites.snowy(grid, kind, layers: snow) : grid)
    }

    static func tipped(_ kind: Kind, _ pose: Pose, _ tipping: Tipping, wearing pieces: [Piece]) -> CGImage {
        image(Sprites.tipped(kind, pose, tipping, wearing: pieces))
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

    private static let party: [Character: Int] = [
        "p": 0xF48FB1, "b": 0x5AA9E6, "y": 0xF4CF58, "g": 0x63A557, "r": 0xE8853A,
    ]
    static let confettiColors = party.values.sorted()

    private static let cakeColors: [Character: Int] = [
        "k": 0xE8853A, "K": 0xF4CF58, "v": 0xFFF8EC, "p": 0xF48FB1, "n": 0x9A6234, "w": 0xD9DEE8,
    ]
    static let cakes = [false, true].map { image(Sprites.cake(isLit: $0), cakeColors) }
    static let bouquet = image(
        Sprites.bouquet, ["p": 0xF48FB1, "r": 0xD8434E, "y": 0xF4CF58, "g": 0x63A557, "v": 0xFFF8EC])

    static func treat(_ treat: Treat) -> CGImage {
        treat.occasion == .anniversary ? bouquet : cakes[treat.isLit ? 1 : 0]
    }

    private static let snowColors: [Character: Int] = [
        "o": 0x9DB3CC, "s": 0xDCE8F4, "w": 0xFFFFFF, "k": 0x2F2B33, "c": 0xF58A2C, "b": 0x744521, "r": 0xD8434E,
        "R": 0xB8323B, "v": 0xFFF8EC,
    ]
    private static var balls: [BallLook: CGImage] = [:]

    static func ball(_ look: BallLook) -> CGImage {
        if let known = balls[look] { return known }
        if balls.count >= 200 { balls = [:] }
        let ball = image(Sprites.ball(look), snowColors)
        balls[look] = ball
        return ball
    }

    private static var rings: [BallLook: CGImage] = [:]

    /// With a line around it, for the one below the mouse. None at the bottom, so it does not move.
    static func ringed(_ look: BallLook) -> CGImage {
        if let known = rings[look] { return known }
        if rings.count >= 100 { rings = [:] }
        let ball = Sprites.ball(look)
        let empty = [Character](repeating: ".", count: ball[0].count + 2)
        let rows = [empty] + ball.map { ["."] + $0 + ["."] }
        let ring = rows.indices.map { y in
            rows[y].indices.map { x -> Character in
                guard rows[y][x] == "." else { return rows[y][x] }
                let isBeside = [(0, 1), (0, -1), (1, 0), (-1, 0)].contains { dx, dy in
                    rows.indices.contains(y + dy) && rows[y].indices.contains(x + dx) && rows[y + dy][x + dx] != "."
                }
                return isBeside ? "h" : "."
            }
        }
        let image = image(ring, snowColors.merging(["h": 0x3B82D8]) { first, _ in first })
        rings[look] = image
        return image
    }

    private static var outlines: [BallLook: CGImage] = [:]

    /// Only its outline, to show where it would go. There are as many as sizes.
    static func outline(_ look: BallLook) -> CGImage {
        if let known = outlines[look] { return known }
        let outline = image(Sprites.ball(look), ["o": 0x5A93DB])
        outlines[look] = outline
        return outline
    }

    private static var garlands: [Int: CGImage] = [:]

    static func garland(_ count: Int) -> CGImage {
        if let known = garlands[count] { return known }
        let garland = image(Sprites.garland(count), party.merging(["w": 0x9A6234]) { first, _ in first })
        garlands = [count: garland]
        return garland
    }

    /// Snow on an edge: two pixels wide and one pixel high per step.
    /// - Parameter depth: steps below the edge, for snow behind a window. Otherwise it hangs over as it should.
    static func snow(_ strip: SnowStrip, depth: Int? = nil) -> CGImage {
        let top = strip.steps.max() ?? 0
        return image(
            (-(depth ?? SnowStrip.maxOverhang)..<max(top, 1)).reversed().map { y in
                zip(strip.steps, strip.overhang).flatMap { step, overhang -> [Int] in
                    // Thin snow reaches less far down, otherwise it would look like towers.
                    let overhang = depth.map { min($0 + 1, step * 3 / 2 + 1) } ?? overhang
                    let color = step == 0 || y >= step || y < -overhang ? Piece.clear : y == -overhang && depth == nil ? 0xD3E1F0 : 0xFFFFFF
                    return [color, color]
                }
            })
    }

    static let flakes = [image(Sprites.flake, ["v": 0xFFFFFF]), image(Sprites.snow, ["v": 0xFFFFFF])]

    static func particles(_ sky: Sky.Fall) -> [CGImage] {
        switch sky {
        case .season(let season): particles(season)
        case .occasion(.anniversary): [image(Sprites.heart, ["h": 0xEC5F78]), image(Sprites.heart, ["h": 0xF9A7B8])]
        case .occasion: confettiColors.map { image(Sprites.confetti, ["p": $0]) }
        }
    }

    private static func particles(_ season: Season) -> [CGImage] {
        switch season {
        case .winter: flakes
        case .spring: [image(Sprites.petal, ["p": 0xF7B3C8, "d": 0xEC8FAC])]
        case .autumn:
            [image(Sprites.leaf, ["l": 0xD9692B, "d": 0x9C4518]), image(Sprites.leaf, ["l": 0xE0A62F, "d": 0xA87416])]
        case .summer: []
        }
    }

    static let butterflies = [0x7C8FF0, 0xF0A04B].map { color in
        Sprites.butterfly.map { image($0, ["b": color, "k": 0x2F2B33]) }
    }

    static func image(_ rows: [[Character]], _ colors: [Character: Int]) -> CGImage {
        image(rows.map { $0.map { colors[$0] ?? Piece.clear } })
    }

    private static func image(_ grid: [[Int]]) -> CGImage {
        let width = grid[0].count
        let context = CGContext(
            data: nil, width: width, height: grid.count, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        // Straight into memory, because wide strips of snow are drawn often.
        let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
        for (y, row) in grid.enumerated() {
            for (x, color) in row.enumerated() where color != Piece.clear {
                let pixel = pixels + y * context.bytesPerRow + x * 4
                pixel[0] = UInt8(color >> 16 & 0xFF)
                pixel[1] = UInt8(color >> 8 & 0xFF)
                pixel[2] = UInt8(color & 0xFF)
                pixel[3] = 255
            }
        }
        return context.makeImage()!
    }
}
