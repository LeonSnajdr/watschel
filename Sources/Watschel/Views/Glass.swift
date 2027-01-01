import SwiftUI

/// Every glass bar and button is equally high.
enum GlassSize {
    static let height: CGFloat = 40
    /// Space around the buttons inside a bar.
    static let padding: CGFloat = 3
    static let inner = height - 2 * padding
}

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
        _ id: String? = nil, in namespace: Namespace.ID? = nil, tint: Color? = nil
    ) -> some View {
        if #available(macOS 26, *) {
            let shape = glassEffect(.regular.tint(tint), in: .capsule)
            if let id, let namespace { shape.glassEffectID(id, in: namespace) } else { shape }
        } else {
            background(tint ?? Color(nsColor: .controlBackgroundColor), in: .capsule)
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
        }
    }
}

/// Gets a little darker (or lighter in dark mode) under the mouse and gives way when pressed.
struct SoftButtonStyle: ButtonStyle {
    /// Nil if the label itself shows where the mouse is and whether it can be clicked.
    var shape: AnyShape? = AnyShape(.capsule)

    func makeBody(configuration: Configuration) -> some View { Soft(configuration: configuration, shape: shape) }

    private struct Soft: View {
        let configuration: Configuration
        let shape: AnyShape?
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            label
                .scaleEffect(configuration.isPressed ? 0.94 : 1)
                .animation(.bouncy(duration: 0.2), value: configuration.isPressed)
        }

        @ViewBuilder
        private var label: some View {
            if let shape {
                configuration.label
                    .contentShape(.rect)
                    .highlightsHover(in: shape)
                    .opacity(isEnabled ? 1 : 0.35)
            } else {
                configuration.label
            }
        }
    }
}

private struct HoverHighlight: ViewModifier {
    let shape: AnyShape
    @State private var hovered = false
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .overlay { shape.fill(.primary.opacity(hovered && isEnabled ? 0.1 : 0)).allowsHitTesting(false) }
            .onHover { hovered = $0 }
            // Disabled views do not notice that the mouse leaves.
            .onChange(of: isEnabled) { hovered = false }
            .animation(.easeOut(duration: 0.15), value: hovered)
    }
}

extension View {
    func highlightsHover(in shape: AnyShape) -> some View { modifier(HoverHighlight(shape: shape)) }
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
        // Glass in a group ignores the opacity around it, so it is dimmed here.
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                if labelled { Text(title).fontWeight(.semibold) }
            }
            .foregroundStyle(tint == nil ? foreground.opacity(isEnabled ? 1 : 0.3) : .white)
            .padding(.horizontal, labelled ? 14 : 0)
            .frame(minWidth: GlassSize.height)
            .frame(height: GlassSize.height)
            .contentShape(.capsule)
            // Glass in a group covers everything drawn outside of it.
            .highlightsHover(in: AnyShape(.capsule))
            .glass(id, in: namespace, tint: isEnabled ? tint : tint?.opacity(0.5))
        }
        .buttonStyle(SoftButtonStyle(shape: nil))
        .help(title)
        .accessibilityLabel(title)
    }
}

/// Glass bar where exactly one thing is selected. Segments have a fixed width, so nothing moves when switching.
struct GlassPicker<Value: Hashable, Label: View>: View {
    @Binding var selection: Value
    let values: [Value]
    let width: CGFloat
    var height = GlassSize.height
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
                        .frame(width: width, height: height - 2 * GlassSize.padding)
                        .background {
                            if value == selection {
                                Capsule().fill(.primary.opacity(0.13))
                                    .matchedGeometryEffect(id: "selection", in: highlight)
                            }
                        }
                }
                .buttonStyle(SoftButtonStyle())
                .help(name(value))
                .accessibilityLabel(name(value))
                .accessibilityAddTraits(value == selection ? .isSelected : [])
            }
        }
        .padding(GlassSize.padding)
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
            .buttonStyle(SoftButtonStyle())
            .help(title)
            .accessibilityLabel(title)
    }

    static func label(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 14, weight: .medium)).frame(width: GlassSize.inner, height: GlassSize.inner)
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
                    .padding(.horizontal, 12)
                    .frame(height: GlassSize.inner)
                    .background(Color(rgb: 0xD93848), in: .capsule)
            }
            .buttonStyle(SoftButtonStyle())
            SymbolButton(title: "Doch nicht", symbol: "xmark") { answer(false) }.keyboardShortcut(.cancelAction)
        }
        .fixedSize()
        .padding(GlassSize.padding)
        .glass(id, in: namespace)
    }
}
