import SwiftUI
import WatschelCore

/// Dress the ducks and paint new clothes. Both share one window of the same size: the duck on the left, buttons at the
/// top right and the rest below never change their place.
struct WardrobeView: View {
    private struct Drag {
        let choice: Outfit.Choice
        var place: CGPoint
    }

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var draft: Draft?
    @State private var asksToDelete = false
    /// Counts up whenever a duck gets something to wear.
    @State private var joy = 0
    @State private var happy = false
    /// Resets itself, also when the drag is interrupted.
    @GestureState private var drag: Drag?
    @State private var asksToDiscard = false
    /// Where the ducks are, to drop clothes on them.
    @State private var places: [Int: CGRect] = [:]
    @Namespace private var glass

    private static let cardWidth: CGFloat = 320
    private static let spring = Animation.bouncy(duration: 0.45)

    /// Chicks can disappear while the window is open.
    private var duck: Int { draft?.duck ?? min(model.dressed, model.chicks) }
    private var slot: Piece.Slot { draft?.slot ?? model.slot }
    private var choice: Outfit.Choice { model.outfits[duck][slot] }
    private var chosen: Piece? {
        guard case .piece(let id, _) = choice else { return nil }
        return model.pieces(slot).first { $0.id == id }
    }

    var body: some View {
        HStack(spacing: 0) {
            card.padding(8)
            VStack(spacing: 0) {
                toolbar.frame(height: 40).padding(.top, 14).padding(.bottom, 12)
                ZStack {
                    if draft == nil { gallery.transition(.opacity) } else { palette.transition(.opacity) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.leading, 8)
            .padding(.trailing, 16)
        }
        .frame(width: 740, height: 520)
        .background(Color(nsColor: .windowBackgroundColor))
        .coordinateSpace(.named("wardrobe"))
        .overlay { dragged }
        .task(id: joy) {
            guard joy > 0 else { return }
            happy = true
            try? await Task.sleep(for: .seconds(1.4))
            if !Task.isCancelled { happy = false }
        }
        .onChange(of: draft == nil) {
            asksToDelete = false
            asksToDiscard = false
        }
        .onChange(of: draft?.cells) { asksToDiscard = false }
        .onChange(of: model.wardrobeRequests) {
            // Anything already painted stays.
            if draft?.history.isEmpty == true { draft = nil }
        }
        .onChange(of: duck) { asksToDelete = false }
        .onChange(of: slot) { asksToDelete = false }
        .onChange(of: choice) { asksToDelete = false }
    }

    // MARK: Left

    private var card: some View {
        let season = Season(month: model.month)
        return Scenery(season: season, hills: 130)
            .overlay {
                if !reduceMotion, model.weather > 0 { WeatherScene(season: season).id(model.month).allowsHitTesting(false) }
            }
            .overlay { if draft != nil { easel.transition(.opacity) } else { mannequin.transition(.opacity) } }
            .frame(width: Self.cardWidth)
            .clipShape(.rect(cornerRadius: 16))
    }

    private var mannequin: some View {
        let kind = model.kind(duck)
        let image = SpriteImages.duck(kind, happy ? .happy : .stand, wearing: model.wearing(duck))
        return ZStack(alignment: .bottom) {
            Color.clear
            Ellipse().fill(.black.opacity(0.1)).frame(width: kind == .mama ? 210 : 170, height: 18).padding(.bottom, 98)
            Sprite(image: image, pixel: kind == .mama ? 11 : 14)
                .overlay(alignment: .topTrailing) {
                    Sprite(image: SpriteImages.heart, pixel: 6).offset(y: -36)
                        .opacity(happy ? 1 : 0)
                        .animation(.easeOut(duration: 0.2), value: happy)
                }
                .padding(.bottom, 106)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("wardrobe")) } action: { places[-1] = $0 }
                .onTapGesture { joy += 1 }
                .accessibilityLabel(name(duck))
            family.padding(.bottom, 12)
        }
    }

    private var family: some View {
        HStack(spacing: 1) {
            ForEach(0...model.chicks, id: \.self) { index in
                let isTarget = drag.map { places[index]?.contains($0.place) == true } == true
                Button { model.dressed = index } label: {
                    Sprite(
                        image: SpriteImages.portrait(model.kind(index), wearing: model.wearing(index), from: -5), pixel: 2.5
                    )
                    .frame(width: 42, height: 42)
                    .clipShape(.circle)
                    .background(.primary.opacity(index == duck ? 0.16 : 0), in: .circle)
                }
                .buttonStyle(BouncyButtonStyle(growth: 1.15))
                .scaleEffect(isTarget ? 1.2 : 1)
                .animation(.bouncy(duration: 0.25), value: isTarget)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("wardrobe")) } action: { places[index] = $0 }
                .help(name(index))
                .accessibilityLabel(name(index))
                .accessibilityAddTraits(index == duck ? .isSelected : [])
            }
        }
        .padding(4)
        .glass("family", in: glass)
    }

    private func name(_ index: Int) -> String { index == 0 ? model.mamaName : "Küken \(index)" }

    // MARK: Top right

    /// Buttons at the same place have the same id, so they turn into each other.
    private var toolbar: some View {
        GlassGroup {
            HStack(spacing: 8) {
                if let draft {
                    GlassPicker(
                        selection: Binding(get: { draft.erases }, set: { self.draft?.erases = $0 }),
                        values: [false, true], width: 62, id: "left", namespace: glass,
                        name: { $0 ? "Radieren" : "Malen" }
                    ) { Image(systemName: $0 ? "eraser" : "paintbrush.pointed").font(.system(size: 15, weight: .medium)) }
                    GlassButton(title: "Rückgängig", symbol: "arrow.uturn.backward", id: "undo", namespace: glass) {
                        self.draft?.undo()
                    }
                    .disabled(draft.history.isEmpty)
                    .keyboardShortcut("z")
                    Spacer()
                    GlassButton(title: "Abbrechen", symbol: "xmark", id: "middle", namespace: glass) {
                        if draft.history.isEmpty {
                            withAnimation(Self.spring) { self.draft = nil }
                        } else {
                            asksToDiscard.toggle()
                        }
                    }
                    .keyboardShortcut(.cancelAction)
                    GlassButton(title: "Fertig", symbol: "checkmark", id: "main", namespace: glass, tint: .duckGreen) {
                        finish(draft)
                    }
                    .disabled(draft.isEmpty)
                    .keyboardShortcut(.defaultAction)
                } else {
                    GlassPicker(
                        selection: Binding(get: { model.slot }, set: { model.slot = $0 }), values: Piece.Slot.allCases, width: 62, id: "left", namespace: glass,
                        name: { $0 == .head ? "Kopf" : "Hals" }
                    ) { Text($0 == .head ? "Kopf" : "Hals").fontWeight(.medium) }
                    Spacer()
                    if let chosen, model.isPainted(chosen.id) { ownPieceButtons(chosen) }
                    GlassButton(title: "Neu", symbol: "plus", id: "main", namespace: glass, tint: .duckGreen, labelled: true) {
                        withAnimation(Self.spring) { draft = Draft(duck: duck, slot: slot) }
                    }
                }
            }
        }
    }

    private func ownPieceButtons(_ piece: Piece) -> some View {
        HStack(spacing: 2) {
            symbolButton("Bearbeiten", "paintbrush.pointed") { withAnimation(Self.spring) { draft = Draft(piece, duck: duck) } }
            ShareLink(item: SharedPiece(piece), preview: SharePreview(piece.name)) { symbol("square.and.arrow.up") }
                .buttonStyle(BouncyButtonStyle())
                .help("Verschenken")
                .accessibilityLabel("Verschenken")
            symbolButton("Löschen", "trash") { asksToDelete = true }
        }
        .padding(3)
        .glass("middle", in: glass)
    }

    private func symbolButton(_ title: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { symbol(name) }
            .buttonStyle(BouncyButtonStyle())
            .help(title)
            .accessibilityLabel(title)
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 14, weight: .medium)).frame(width: 34, height: 34)
    }

    // MARK: Gallery

    private var gallery: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(86), spacing: 9), count: 4), spacing: 10) {
                    tile(.season, "Jahreszeit")
                    tile(.nothing, "Nichts")
                    ForEach(model.pieces(slot)) { piece in
                        // Keeps its colour while it is worn.
                        tile(piece.id == chosen?.id ? choice : .piece(piece.id), piece.name)
                    }
                }
                .padding(.vertical, 6)
            }
            .scrollIndicators(.never)
            // Always there, so that the grid keeps its height.
            Color.clear.frame(height: 66).overlay { bottomBar }
        }
    }

    private func tile(_ choice: Outfit.Choice, _ title: String) -> some View {
        let selected = choice == self.choice
        return Button { wear(choice, duck) } label: {
            VStack(spacing: 4) {
                portrait(choice)
                    .frame(width: 86, height: 86)
                    .background(.quaternary.opacity(0.6))
                    .clipShape(.rect(cornerRadius: 18))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18).strokeBorder(Color.duckGreen, lineWidth: selected ? 3 : 0)
                    }
                Text(title)
                    .font(.system(size: 11.5))
                    .foregroundStyle(selected ? .primary : .secondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(BouncyButtonStyle(growth: 1.05))
        .simultaneousGesture(
            DragGesture(minimumDistance: 6, coordinateSpace: .named("wardrobe"))
                .updating($drag) { value, drag, _ in drag = Drag(choice: choice, place: value.location) }
                .onEnded { value in
                    guard let target = places.first(where: { $0.key >= 0 && $0.key <= model.chicks && $0.value.contains(value.location) })?.key
                        ?? (places[-1]?.contains(value.location) == true ? duck : nil)
                    else { return }
                    model.dressed = target
                    wear(choice, target)
                })
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func pieces(_ choice: Outfit.Choice) -> [Piece] {
        var outfit = Outfit()
        outfit.head = .nothing
        outfit.neck = .nothing
        outfit[slot] = choice
        return outfit.pieces(for: model.kind(duck), month: model.month, from: model.pieces(slot))
    }

    private func portrait(_ choice: Outfit.Choice) -> some View {
        let pieces = pieces(choice)
        // Painted neck pieces can reach up to the top of the head.
        let isTall = pieces.contains { $0.cells.prefix(Piece.columns.count * 3).contains { $0 != Piece.clear } }
        return Sprite(
            image: SpriteImages.portrait(
                model.kind(duck), wearing: pieces, from: slot == .head || isTall ? -6 : -2), pixel: 5)
    }

    /// Colours of the chosen piece, or the question before deleting it.
    @ViewBuilder
    private var bottomBar: some View {
        if asksToDelete, let chosen {
            question("Wirklich löschen?", keep: "Behalten", drop: "Löschen", isAsked: $asksToDelete) {
                model.delete(chosen.id)
            }
        } else if let chosen, chosen.canBeTinted, case .piece(_, let tint) = choice {
            HStack(spacing: 10) {
                ForEach(Piece.tints.indices, id: \.self) { index in
                    Button {
                        model.wear(.piece(chosen.id, tint: index), slot, duck: duck)
                    } label: {
                        swatch(Piece.tints[index].main, size: 25, selected: (tint ?? chosen.defaultTint) == index)
                    }
                    .buttonStyle(BouncyButtonStyle(growth: 1.2))
                    .help(Piece.tints[index].name)
                    .accessibilityLabel(Piece.tints[index].name)
                    .accessibilityAddTraits((tint ?? chosen.defaultTint) == index ? .isSelected : [])
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .glass("bottom", in: glass)
        }
    }

    private func question(
        _ text: String, keep: String, drop: String, isAsked: Binding<Bool>, perform: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 8) {
            Text(text).padding(.leading, 12)
            Button(keep) { isAsked.wrappedValue = false }
            Button(drop, role: .destructive) {
                isAsked.wrappedValue = false
                perform()
            }
            .tint(.red)
        }
        .buttonStyle(.borderedProminent)
        .tint(.secondary)
        .buttonBorderShape(.capsule)
        .padding(6)
        .glass("bottom", in: glass)
    }

    private func swatch(_ color: Int, size: CGFloat, selected: Bool) -> some View {
        Circle().fill(Color(rgb: color))
            .strokeBorder(.primary.opacity(0.15), lineWidth: 1)
            .frame(width: size, height: size)
            .overlay { Circle().strokeBorder(.primary, lineWidth: selected ? 2.5 : 0).padding(-5) }
    }

    private func wear(_ choice: Outfit.Choice, _ index: Int) {
        model.wear(choice, slot, duck: index)
        if choice != .nothing { joy += 1 }
    }

    /// The piece under the mouse while it is dragged.
    @ViewBuilder
    private var dragged: some View {
        if let drag {
            Group {
                if let piece = pieces(drag.choice).first {
                    // The middle of the clothes below the mouse, not the middle of the paint area.
                    Sprite(image: SpriteImages.clothes(piece), pixel: 6).offset(y: slot == .head ? 12 : -24)
                } else {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 34)).foregroundStyle(.secondary)
                }
            }
                .shadow(color: .black.opacity(0.35), radius: 6, y: 5)
                .position(drag.place)
                .allowsHitTesting(false)
        }
    }

    // MARK: Painting

    private static let colors: [(String, Int)] = [
        ("Weiß", 0xFFF8EC), ("Grau", 0xB9BEB4), ("Schwarz", 0x2F2B33), ("Braun", 0x9A6234), ("Rot", 0xD8434E),
        ("Orange", 0xE8853A), ("Gelb", 0xF4CF58), ("Grün", 0x63A557), ("Blau", 0x3D78B8), ("Hellblau", 0x8FB7F0),
        ("Lila", 0x9B6FC4), ("Rosa", 0xF48FB1),
    ]

    private var palette: some View {
        Grid(horizontalSpacing: 44, verticalSpacing: 30) {
            ForEach(0..<4) { row in
                GridRow {
                    ForEach(0..<3) { column in
                        let (name, color) = Self.colors[row * 3 + column]
                        let selected = draft?.color == color && draft?.erases == false
                        Button {
                            draft?.color = color
                            draft?.erases = false
                        } label: {
                            swatch(color, size: 64, selected: selected)
                        }
                        .buttonStyle(BouncyButtonStyle())
                        .help(name)
                        .accessibilityLabel(name)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) {
            if asksToDiscard {
                question("Bild verwerfen?", keep: "Weitermalen", drop: "Verwerfen", isAsked: $asksToDiscard) {
                    withAnimation(Self.spring) { draft = nil }
                }
                .padding(.bottom, 8)
            }
        }
    }

    private var easel: some View {
        Easel(duck: SpriteImages.duck(model.kind(duck), .stand), kind: model.kind(duck), draft: $draft)
    }

    private func finish(_ draft: Draft) {
        let piece = Piece(
            id: draft.id ?? UUID().uuidString, name: draft.name ?? "Selbst gemalt", slot: draft.slot, cells: draft.cells)
        // Other windows may have asked for another duck or removed this one meanwhile.
        let duck = min(draft.duck, model.chicks)
        model.dressed = duck
        model.slot = draft.slot
        withAnimation(Self.spring) {
            model.add(piece)
            self.draft = nil
        }
        wear(.piece(piece.id), duck)
    }
}

/// A piece while it is painted.
struct Draft {
    /// Stays the same, whatever happens in other windows.
    let duck: Int
    let slot: Piece.Slot
    var id: String?
    var name: String?
    var cells = Piece.empty
    var history: [[Int]] = []
    var color = 0xD8434E
    var erases = false

    init(duck: Int, slot: Piece.Slot) {
        self.duck = duck
        self.slot = slot
    }

    init(_ piece: Piece, duck: Int) {
        self.init(duck: duck, slot: piece.slot)
        id = piece.id
        name = piece.name
        cells = piece.cells
    }

    var isEmpty: Bool { cells == Piece.empty }

    mutating func undo() {
        if let last = history.popLast() { cells = last }
    }
}

/// Large duck to paint on.
private struct Easel: View {
    let duck: CGImage
    let kind: Kind
    @Binding var draft: Draft?
    /// Last cell of the current stroke.
    @State private var last: (column: Int, row: Int)?
    /// Where the current stroke started.
    @State private var start: CGPoint?
    @State private var strokeIsSaved = false

    private let cell: CGFloat = 21
    /// Top left corner of the head.
    private let origin = CGPoint(x: 76, y: 185)

    var body: some View {
        Canvas { context, _ in
            let cells = draft?.cells ?? Piece.empty
            let size = CGSize(width: CGFloat(duck.width) * cell, height: CGFloat(duck.height) * cell)
            context.draw(
                Image(decorative: duck, scale: 1).interpolation(.none),
                in: CGRect(
                    origin: CGPoint(x: origin.x - CGFloat(Sprites.headColumn(kind)) * cell, y: origin.y), size: size))
            for (i, color) in cells.enumerated() where color != Piece.clear {
                context.fill(Path(corner(i).square(cell)), with: .color(Color(rgb: color)))
            }
            for i in cells.indices {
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
                        strokeIsSaved = false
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
        guard var draft else { return }
        let here = (column: Int(((point.x - origin.x) / cell).rounded(.down)), row: Int(((point.y - origin.y) / cell).rounded(.down)))
        let stroke = Piece.line(from: last ?? here, to: here)
        last = here
        let before = draft.cells
        for i in stroke { draft.cells[i] = draft.erases ? Piece.clear : draft.color }
        guard draft.cells != before else { return }
        // One undo step per stroke, and only if it changes something.
        if !strokeIsSaved { draft.history.append(before) }
        strokeIsSaved = true
        self.draft = draft
    }
}

extension CGPoint {
    fileprivate func square(_ size: CGFloat) -> CGRect { CGRect(origin: self, size: CGSize(width: size, height: size)) }
}
