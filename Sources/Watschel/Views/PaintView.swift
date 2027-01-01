import SwiftUI
import WatschelCore

/// Favourite colours, and below them any other colour.
struct Palette: View {
    @Binding var draft: Draft
    @Environment(AppModel.self) private var model

    private static let spring = Animation.bouncy(duration: 0.35)

    private var color: Binding<Int> {
        Binding(
            get: { draft.color },
            set: {
                draft.color = $0
                draft.erases = false
            })
    }

    private var isFavorite: Bool { model.favoriteColors.contains(color.wrappedValue) }
    private var isFull: Bool { model.favoriteColors.count >= AppModel.maxFavoriteColors }

    var body: some View {
        VStack(spacing: 20) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 8), spacing: 14) {
                // Always as many places, so that nothing below moves.
                ForEach(0..<AppModel.maxFavoriteColors, id: \.self) { place($0) }
            }
            ColorField(color: color) {
                GlassButton(
                    title: isFavorite ? "Farbe entfernen" : "Farbe merken", symbol: isFavorite ? "minus" : "plus",
                    foreground: isFavorite ? .red : .primary
                ) { toggleFavorite(color.wrappedValue) }
                .disabled(isFull && !isFavorite)
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 20)
    }

    private func place(_ index: Int) -> some View {
        ZStack {
            if model.favoriteColors.indices.contains(index) {
                let favorite = model.favoriteColors[index]
                Swatch(color: favorite, size: 28, isSelected: favorite == color.wrappedValue && !draft.erases) {
                    color.wrappedValue = favorite
                }
                .contextMenu { Button("Farbe entfernen") { toggleFavorite(favorite) } }
                .transition(.scale)
            } else {
                emptyPlace
            }
        }
        .frame(width: 28, height: 28)
    }

    private var emptyPlace: some View {
        Button { toggleFavorite(color.wrappedValue) } label: {
            Circle().strokeBorder(.primary.opacity(0.2), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                .frame(width: 28, height: 28)
        }
        .buttonStyle(SoftButtonStyle())
        .allowsHitTesting(!isFavorite)
        .help("Farbe merken")
        .accessibilityHidden(true)
    }

    private func toggleFavorite(_ color: Int) {
        withAnimation(Self.spring) { model.toggleFavorite(color) }
    }
}

/// Large duck to paint on.
struct Easel: View {
    let duck: CGImage
    let kind: Kind
    @Binding var draft: Draft
    /// Called when a stroke starts.
    let began: () -> Void
    /// Last cell of the current stroke.
    @State private var last: (column: Int, row: Int)?
    /// Where the current stroke started.
    @State private var start: CGPoint?
    /// Number of undo steps once the current stroke is one of them.
    @State private var savedSteps: Int?

    private let cell: CGFloat = 21
    /// Top left corner of the head.
    private let origin = CGPoint(x: 76, y: 185)

    var body: some View {
        Canvas { context, _ in
            let size = CGSize(width: CGFloat(duck.width) * cell, height: CGFloat(duck.height) * cell)
            context.draw(
                Image(decorative: duck, scale: 1).interpolation(.none),
                in: CGRect(
                    origin: CGPoint(x: origin.x - CGFloat(Sprites.headColumn(kind)) * cell, y: origin.y), size: size))
            for (i, color) in draft.cells.enumerated() where color != Piece.clear {
                context.fill(Path(corner(i).square(cell)), with: .color(Color(rgb: color)))
            }
            for i in draft.cells.indices {
                context.fill(Path(corner(i).square(2).offsetBy(dx: -1, dy: -1)), with: .color(.primary.opacity(0.3)))
            }
        }
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged {
                    // An interrupted stroke never ends, so a new one is recognised by its start.
                    if start != $0.startLocation {
                        last = nil
                        savedSteps = nil
                        began()
                    }
                    start = $0.startLocation
                    paint(at: $0.location)
                }
                .onEnded { _ in
                    last = nil
                    start = nil
                })
        .accessibilityLabel("Malfläche")
    }

    private func corner(_ index: Int) -> CGPoint {
        CGPoint(
            x: origin.x + CGFloat(index % Piece.columns.count + Piece.columns.lowerBound) * cell,
            y: origin.y + CGFloat(index / Piece.columns.count + Piece.rows.lowerBound) * cell)
    }

    private func paint(at point: CGPoint) {
        var draft = draft
        let here = (column: Int(((point.x - origin.x) / cell).rounded(.down)), row: Int(((point.y - origin.y) / cell).rounded(.down)))
        let stroke = Piece.line(from: last ?? here, to: here)
        last = here
        let before = draft.cells
        for i in stroke { draft.cells[i] = draft.erases ? Piece.clear : draft.color }
        guard draft.cells != before else { return }
        // One undo step per stroke, and only if it changes something. Undoing in the middle starts another one.
        if savedSteps != draft.history.count { draft.remember(before) }
        savedSteps = draft.history.count
        self.draft = draft
    }
}

extension CGPoint {
    fileprivate func square(_ size: CGFloat) -> CGRect { CGRect(origin: self, size: CGSize(width: size, height: size)) }
}
