import SwiftUI
import WatschelCore

extension Color {
    static let duckGreen = Color(red: 0.25, green: 0.56, blue: 0.33)
}

/// A menu bar app is never active by itself, so its windows would open behind others.
@MainActor
func bringToFront(_ id: String) {
    Task {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first { $0.identifier?.rawValue.hasPrefix(id) == true }?.orderFrontRegardless()
    }
}

extension View {
    /// Draws the header behind the title bar without making the window taller.
    func fillsTitleBar() -> some View { modifier(FillsTitleBar()) }
}

private struct FillsTitleBar: ViewModifier {
    @State private var titleBar: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .padding(.top, -titleBar)
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: {
                // Only ever grow: while the window resizes, the inset is briefly reported as 0.
                titleBar = max(titleBar, $0)
            }
    }
}

/// Meadow with the duck family, on top of every window.
struct HeaderScene: View {
    @Environment(\.colorScheme) private var colorScheme
    var chicks: Int
    var size = 1.0
    var sleeping = false
    var hidden = false
    var gift = false
    var height: CGFloat = 150
    /// Space below the ducks, for example for the pill bar.
    var bottom: CGFloat = 52

    var body: some View {
        let dark = colorScheme == .dark
        ZStack(alignment: .bottom) {
            dark ? Color(red: 0.2, green: 0.24, blue: 0.38) : Color(red: 0.75, green: 0.88, blue: 0.93)
            Circle().fill(Color(red: 1, green: 0.95, blue: 0.77)).frame(width: 30)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.top, 22).padding(.trailing, 40)
            Hill(crest: 0.45).fill(dark ? Color(red: 0.21, green: 0.34, blue: 0.3) : Color(red: 0.64, green: 0.77, blue: 0.55))
                .frame(height: bottom + 36)
            Hill(crest: 0.12).fill(dark ? Color(red: 0.16, green: 0.27, blue: 0.24) : Color(red: 0.5, green: 0.67, blue: 0.45))
                .frame(height: bottom + 12)
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(0..<chicks, id: \.self) { _ in sprite(.chick, pixel: 2) }
                sprite(.mama, pixel: 2.5)
                if gift {
                    Image(decorative: SpriteImages.gift, scale: 1)
                        .interpolation(.none).resizable().frame(width: 30, height: 27)
                }
            }
            .padding(.bottom, bottom)
            .opacity(hidden ? 0 : 1)
        }
        .frame(height: height)
        .clipped()
        .accessibilityHidden(true)
    }

    private func sprite(_ kind: Kind, pixel: CGFloat) -> some View {
        let image = SpriteImages.duck(kind, sleeping ? .sleep : .stand)
        let scale = SpriteImages.crisp(pixel * size)
        return Image(decorative: image, scale: 1)
            .interpolation(.none)
            .resizable()
            .frame(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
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

/// Floating bar that overlaps the bottom of the header.
struct PillBar<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 2) { content }
            .padding(5)
            .background(Color(nsColor: .controlBackgroundColor), in: .capsule)
            .shadow(color: .black.opacity(0.2), radius: 9, y: 4)
            .padding(.top, -26)
            .padding(.bottom, 14)
    }
}

struct PillButtonStyle: ButtonStyle {
    var selected = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.medium)
            .foregroundStyle(selected ? .white : .secondary)
            .padding(.horizontal, 11)
            .frame(minWidth: 42, minHeight: 38)
            .background(
                selected ? Color.duckGreen : Color.primary.opacity(configuration.isPressed ? 0.1 : 0), in: .capsule)
            .contentShape(.capsule)
    }
}

/// Rounded list of settings.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    if row.id != rows.first?.id { Divider() }
                    row.frame(minHeight: 44)
                }
            }
        }
        .padding(.horizontal, 14)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 18))
    }
}

/// Label on the left, control on the right.
struct Row<Control: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var control: Control

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            control
        }
    }
}

struct ToggleRow: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        Row(title: title, detail: detail) {
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).tint(.duckGreen)
        }
    }
}

struct ChickStepper: View {
    @Binding var count: Int

    var body: some View {
        HStack(spacing: 4) {
            button("minus", "Weniger Küken", -1)
            Text("\(count)").fontWeight(.semibold).monospacedDigit().frame(width: 20)
            button("plus", "Mehr Küken", 1)
        }
    }

    private func button(_ symbol: String, _ label: String, _ change: Int) -> some View {
        Button(label, systemImage: symbol) { count += change }
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .disabled(!(0...5).contains(count + change))
    }
}

/// The one big button of a window.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.medium)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(Color.duckGreen.opacity(configuration.isPressed ? 0.8 : 1), in: .capsule)
            .contentShape(.capsule)
    }
}
