import Accessibility
import SwiftUI
import WatschelCore

/// Any colour: saturation and brightness in the field, hue in the bar below, or a pixel from anywhere on the screen.
struct ColorField<Trailing: View>: View {
    @Binding private var color: Int
    private let trailing: Trailing
    /// Kept here, because grey and black have no hue.
    @State private var hsv: HSV

    /// - Parameter trailing: shown at the end of the hue bar.
    init(color: Binding<Int>, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        _color = color
        self.trailing = trailing()
        _hsv = State(initialValue: HSV(rgb: color.wrappedValue))
    }

    private var pure: Color { Color(hue: hsv.hue, saturation: 1, brightness: 1) }

    var body: some View {
        VStack(spacing: 14) {
            area(knob: 20, fill: Color(rgb: hsv.rgb), at: UnitPoint(x: hsv.saturation, y: 1 - hsv.value)) {
                hsv.saturation = $0.x
                hsv.value = 1 - $0.y
            } background: {
                RoundedRectangle(cornerRadius: 16)
                    .fill(LinearGradient(colors: [.white, pure], startPoint: .leading, endPoint: .trailing))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom))
                    }
            }
            .accessibilityLabel("Helligkeit und Sättigung")
            HStack(spacing: 12) {
                GlassButton(
                    title: "Farbe vom Bildschirm aufnehmen", symbol: "eyedropper", action: pickFromScreen)
                area(knob: 24, inset: 12, fill: pure, at: UnitPoint(x: hsv.hue, y: 0.5)) {
                    // The right end would be the same red as the left one.
                    hsv.hue = min($0.x, 0.999)
                } background: {
                    Capsule().fill(LinearGradient(colors: Color.rainbow(), startPoint: .leading, endPoint: .trailing))
                        .padding(.vertical, 3)
                }
                .frame(height: 24)
                .accessibilityLabel("Farbton")
                trailing
            }
        }
        .onChange(of: color) {
            guard hsv.rgb != color else { return }
            var new = HSV(rgb: color)
            if new.saturation == 0 { new.hue = hsv.hue }
            hsv = new
        }
    }

    private func pickFromScreen() {
        let color = $color
        NSColorSampler().show { picked in
            guard let picked = picked?.usingColorSpace(.sRGB) else { return }
            let parts = [picked.redComponent, picked.greenComponent, picked.blueComponent]
            let rgb = parts.reduce(0) { $0 << 8 | Int((min(max($1, 0), 1) * 255).rounded()) }
            MainActor.assumeIsolated { color.wrappedValue = rgb }
        }
    }

    /// - Parameter inset: keeps the knob inside at the left and right end.
    private func area(
        knob: CGFloat, inset: CGFloat = 0, fill: Color, at place: UnitPoint, move: @escaping (UnitPoint) -> Void,
        @ViewBuilder background: () -> some View
    ) -> some View {
        let background = background()
        return GeometryReader { geometry in
            let size = geometry.size
            let width = size.width - 2 * inset
            background
                .overlay {
                    Circle().fill(fill)
                        .strokeBorder(.white, lineWidth: 3)
                        .frame(width: knob, height: knob)
                        .shadow(color: .black.opacity(0.4), radius: 2.5, y: 1)
                        .position(x: inset + place.x * width, y: place.y * size.height)
                }
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged {
                            move(
                                UnitPoint(
                                    x: min(max(($0.location.x - inset) / width, 0), 1),
                                    y: min(max($0.location.y / size.height, 0), 1)))
                            color = hsv.rgb
                        })
        }
    }
}

/// One colour to choose.
struct Swatch: View {
    let color: Int
    let size: CGFloat
    let isSelected: Bool
    let action: () -> Void

    private static var names: [Int: String] = [:]

    /// The system knows a name for every colour, but takes its time.
    private var name: String {
        if let known = Self.names[color] { return known }
        let name = AXNameFromColor(NSColor(Color(rgb: color)).cgColor)
        Self.names[color] = name
        return name
    }

    var body: some View {
        SwatchButton(name: name, fill: Color(rgb: color), size: size, isSelected: isSelected, action: action)
    }
}

/// Opens a field to mix any colour.
struct MixedSwatch: View {
    @Binding var color: Int
    let size: CGFloat
    let isSelected: Bool
    @State private var isOpen = false

    var body: some View {
        SwatchButton(
            name: "Eigene Farbe", fill: AngularGradient(colors: Color.rainbow(saturation: 0.75), center: .center),
            size: size, isSelected: isSelected
        ) { isOpen = true }
        .popover(isPresented: $isOpen, arrowEdge: .top) {
            ColorField(color: $color).frame(width: 240, height: 190).padding(14)
        }
    }
}

private struct SwatchButton<Fill: ShapeStyle>: View {
    let name: String
    let fill: Fill
    let size: CGFloat
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle().fill(fill)
                .strokeBorder(.primary.opacity(0.15), lineWidth: 1)
                .frame(width: size, height: size)
                .overlay { Circle().strokeBorder(.primary, lineWidth: isSelected ? 2 : 0).padding(-4) }
        }
        .buttonStyle(BouncyButtonStyle(growth: 1.2))
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension Color {
    fileprivate static func rainbow(saturation: Double = 1) -> [Color] {
        (0...6).map { Color(hue: Double($0) / 6, saturation: saturation, brightness: 1) }
    }
}
