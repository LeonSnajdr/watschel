import SwiftUI

extension Color {
    static let duckGreen = Color(red: 0.19, green: 0.5, blue: 0.28)
}

/// Lets glass shapes inside melt into each other (macOS 26 and newer).
struct GlassGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: 6) { content }
        } else {
            content
        }
    }
}

extension View {
    /// Liquid Glass, or a plain floating shape on older systems.
    /// - Parameter id: shapes with the same id turn into each other when one replaces the other.
    @ViewBuilder
    func glass(
        _ id: String? = nil, in namespace: Namespace.ID? = nil, tint: Color? = nil, interactive: Bool = false
    ) -> some View {
        if #available(macOS 26, *) {
            let shape = glassEffect(.regular.tint(tint).interactive(interactive), in: .capsule)
            if let id, let namespace { shape.glassEffectID(id, in: namespace) } else { shape }
        } else {
            background(tint ?? Color(nsColor: .controlBackgroundColor), in: .capsule)
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
        }
    }
}

/// Grows under the mouse. Only the drawing is scaled, so nothing around it moves.
struct BouncyButtonStyle: ButtonStyle {
    var growth = 1.1

    func makeBody(configuration: Configuration) -> some View { Bouncy(configuration: configuration, growth: growth) }

    private struct Bouncy: View {
        let configuration: Configuration
        let growth: Double
        @State private var hovered = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .contentShape(.rect)
                .opacity(isEnabled ? 1 : 0.35)
                .scaleEffect(configuration.isPressed ? 0.94 : hovered && isEnabled ? growth : 1)
                .onHover { hovered = $0 }
                .animation(.bouncy(duration: 0.3, extraBounce: 0.2), value: hovered)
                .animation(.bouncy(duration: 0.2), value: configuration.isPressed)
        }
    }
}

/// Round glass button with a symbol.
struct GlassButton: View {
    let title: String
    let symbol: String
    var id: String?
    var namespace: Namespace.ID?
    var tint: Color?
    var foreground = Color.primary
    /// Shows the title next to the symbol.
    var labelled = false
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        // Glass in a group ignores the opacity of the button style, so it is dimmed here.
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                if labelled { Text(title).fontWeight(.semibold) }
            }
            .foregroundStyle(tint == nil ? foreground.opacity(isEnabled ? 1 : 0.3) : .white)
            .padding(.horizontal, labelled ? 14 : 0)
            .frame(minWidth: 40, minHeight: 40)
            .glass(id, in: namespace, tint: isEnabled ? tint : tint?.opacity(0.5), interactive: isEnabled)
        }
        .buttonStyle(BouncyButtonStyle())
        .help(title)
        .accessibilityLabel(title)
    }
}

/// Glass bar where exactly one thing is selected. Segments have a fixed width, so nothing moves when switching.
struct GlassPicker<Value: Hashable, Label: View>: View {
    @Binding var selection: Value
    let values: [Value]
    let width: CGFloat
    var id: String?
    var namespace: Namespace.ID?
    let name: (Value) -> String
    @ViewBuilder let label: (Value) -> Label
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 2) {
            ForEach(values, id: \.self) { value in
                Button {
                    withAnimation(.bouncy(duration: 0.35)) { selection = value }
                } label: {
                    label(value)
                        .frame(width: width, height: 34)
                        .background {
                            if value == selection {
                                Capsule().fill(.primary.opacity(0.13))
                                    .matchedGeometryEffect(id: "selection", in: highlight)
                            }
                        }
                }
                .buttonStyle(BouncyButtonStyle(growth: 1.05))
                .help(name(value))
                .accessibilityLabel(name(value))
                .accessibilityAddTraits(value == selection ? .isSelected : [])
            }
        }
        .padding(3)
        .glass(id, in: namespace)
    }
}

/// Symbol inside a glass bar.
struct SymbolButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { Self.label(symbol) }
            .buttonStyle(BouncyButtonStyle())
            .help(title)
            .accessibilityLabel(title)
    }

    static func label(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 14, weight: .medium)).frame(width: 34, height: 34)
    }
}

/// Takes the place of the button that asked. The cross is where the mouse already is, so a double click does no harm.
struct Confirmation: View {
    let title: String
    var id: String?
    var namespace: Namespace.ID?
    let answer: (Bool) -> Void

    var body: some View {
        HStack(spacing: 2) {
            Button { answer(true) } label: {
                Text(title).fontWeight(.semibold).foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Color(rgb: 0xD93848), in: .capsule)
            }
            .buttonStyle(BouncyButtonStyle(growth: 1.05))
            SymbolButton(title: "Doch nicht", symbol: "xmark") { answer(false) }.keyboardShortcut(.cancelAction)
        }
        .fixedSize()
        .padding(3)
        .glass(id, in: namespace)
    }
}
