import SwiftUI
import WatschelCore

/// Sky and hills in the colours of the season.
struct Scenery: View {
    let season: Season
    /// Height of the hills in front.
    var hills: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let colors = colorScheme == .dark ? dark : light
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [rgb(colors.0), rgb(colors.1)], startPoint: .top, endPoint: .bottom)
            Hill(crest: 0.45).fill(rgb(colors.2)).frame(height: hills + 36)
            Hill(crest: 0.12).fill(rgb(colors.3)).frame(height: hills + 12)
        }
        .overlay(alignment: .topTrailing) {
            Circle().fill(rgb(season == .winter ? 0xFBF7E6 : 0xFFF3C4)).frame(width: 32)
                .padding(.top, 24).padding(.trailing, 36)
        }
        .accessibilityHidden(true)
    }

    private var light: (Int, Int, Int, Int) {
        switch season {
        case .spring: (0xBFE3F2, 0xF9E6EA, 0xB5D79A, 0x8CC07A)
        case .summer: (0x7CC5EC, 0xFDEEC2, 0xA5C96C, 0x7FB256)
        case .autumn: (0xB9CDD8, 0xF6DDB8, 0xD5A75A, 0xB98243)
        case .winter: (0x9FB9D3, 0xE9EEF5, 0xE3EBF3, 0xFBFDFF)
        }
    }

    private var dark: (Int, Int, Int, Int) {
        switch season {
        case .spring, .summer: (0x18223F, 0x3C4D78, 0x35574D, 0x294540)
        case .autumn: (0x18223F, 0x3C4D78, 0x6B5233, 0x54402A)
        case .winter: (0x18223F, 0x3C4D78, 0x5D7098, 0x8496B8)
        }
    }

    private func rgb(_ value: Int) -> Color { Color(rgb: value) }
}

extension Color {
    init(rgb: Int) {
        self.init(
            red: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255)
    }
}

private struct Hill: Shape {
    /// How much higher the crest is than the sides, 0 to 1.
    var crest: CGFloat

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 0, y: rect.height * crest))
            path.addQuadCurve(
                to: CGPoint(x: rect.width, y: rect.height * crest),
                control: CGPoint(x: rect.width * 0.4, y: -rect.height * crest))
            path.addLine(to: CGPoint(x: rect.width, y: rect.height))
            path.addLine(to: CGPoint(x: 0, y: rect.height))
        }
    }
}

/// Pixel art at a whole number of screen pixels.
struct Sprite: View {
    let image: CGImage
    let pixel: CGFloat

    var body: some View {
        Image(decorative: image, scale: 1)
            .interpolation(.none)
            .resizable()
            .frame(width: CGFloat(image.width) * pixel, height: CGFloat(image.height) * pixel)
    }
}

/// The duck family in its landscape, on top of every window.
struct HeaderScene: View {
    var season = Season(month: Calendar.gregorian.component(.month, from: Clock.now))
    var chicks: Int
    /// Clothes of mama (0) and the chicks.
    var wearing: (Int) -> [Piece] = { _ in [] }
    var size = 1.0
    var sleeping = false
    var hidden = false
    var gift = false
    var height: CGFloat = 150
    /// Space below the ducks.
    var bottom: CGFloat = 20

    var body: some View {
        Scenery(season: season, hills: bottom)
            .overlay(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<chicks, id: \.self) { sprite(.chick, $0 + 1, pixel: 2) }
                    sprite(.mama, 0, pixel: 2.5)
                    if gift { Sprite(image: SpriteImages.gift, pixel: 3) }
                }
                .padding(.bottom, bottom)
                .opacity(hidden ? 0 : 1)
            }
            .frame(height: height)
            .clipped()
            .accessibilityHidden(true)
    }

    private func sprite(_ kind: Kind, _ index: Int, pixel: CGFloat) -> some View {
        Sprite(
            image: SpriteImages.duck(kind, sleeping ? .sleep : .stand, wearing: wearing(index)),
            // Larger ones have no room here.
            pixel: SpriteImages.crisp(pixel * min(size, 1.6)))
    }
}
