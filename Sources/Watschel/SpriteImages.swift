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

    private struct Key: Hashable {
        let isMama: Bool
        let pose: Pose
    }
    private static var ducks: [Key: CGImage] = [:]

    static func duck(_ kind: Kind, _ pose: Pose) -> CGImage {
        let key = Key(isMama: kind == .mama, pose: pose)
        if let known = ducks[key] { return known }
        let body: [Character: Int] =
            kind == .mama
            ? ["w": 0xFFFAF0, "s": 0xDCCFB8, "o": 0x6B5140]
            : ["w": 0xFFD95A, "s": 0xEEB437, "o": 0x8A5A1E]
        let shared: [Character: Int] = ["b": 0xF58A2C, "d": 0xD66D17, "e": 0x33241C, "c": 0xF9B0A0]
        let result = image(Sprites.pixels(kind, pose), body.merging(shared) { first, _ in first })
        ducks[key] = result
        return result
    }

    private static func image(_ rows: [[Character]], _ colors: [Character: Int]) -> CGImage {
        let width = rows[0].count
        let context = CGContext(
            data: nil, width: width, height: rows.count, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for (y, row) in rows.enumerated() {
            for (x, key) in row.enumerated() {
                guard let color = colors[key] else { continue }
                context.setFillColor(
                    red: CGFloat(color >> 16 & 0xFF) / 255, green: CGFloat(color >> 8 & 0xFF) / 255,
                    blue: CGFloat(color & 0xFF) / 255, alpha: 1)
                context.fill(CGRect(x: x, y: rows.count - 1 - y, width: 1, height: 1))
            }
        }
        return context.makeImage()!
    }
}
