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
    /// Asks before a piece is deleted or a painting is thrown away.
    @State private var asks = false
    /// Counts up whenever a duck gets something to wear.
    @State private var joy = 0
    @State private var happy = false
    /// Resets itself, also when the drag is interrupted.
    @GestureState private var drag: Drag?
    /// Where the ducks are, to drop clothes on them.
    @State private var places: [Int: CGRect] = [:]
    /// The painted piece that gets a name right now.
    @State private var naming: String?
    @State private var typedName = ""
    @FocusState private var isNaming: Bool
    @Namespace private var glass

    private static let cardWidth: CGFloat = 320
    private static let spring = Animation.bouncy(duration: 0.45)

    private var draft: Draft? { model.draft }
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
                toolbar.frame(height: GlassSize.height).padding(.top, 14).padding(.bottom, 12)
                ZStack {
                    if let draft {
                        Palette(draft: binding(draft)).transition(.opacity)
                    } else {
                        gallery.transition(.opacity)
                    }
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
        .onChange(of: draft == nil) { asks = false }
        .onChange(of: draft?.cells) { asks = false }
        // Clicks elsewhere do not take the keyboard away from a text field.
        .onChange(of: chosen?.id) { if chosen?.id != naming { endNaming() } }
        .onChange(of: isNaming) { if !isNaming { endNaming() } }
        .onChange(of: model.wardrobeRequests) {
            // Anything already painted stays.
            if draft?.isChanged == false { model.draft = nil }
        }
        .onChange(of: duck) { asks = false }
        .onChange(of: slot) { asks = false }
        .onChange(of: choice) { asks = false }
    }

    // MARK: Left

    private var card: some View {
        let season = Season(month: model.month)
        return Scenery(season: season, hills: 130)
            .overlay {
                if model.showsWeather { WeatherScene(season: season).id(model.month).allowsHitTesting(false) }
            }
            .overlay { if let draft { easel(draft).transition(.opacity) } else { mannequin.transition(.opacity) } }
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
                .buttonStyle(SoftButtonStyle())
                .scaleEffect(isTarget ? 1.2 : 1)
                .animation(.bouncy(duration: 0.25), value: isTarget)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("wardrobe")) } action: { places[index] = $0 }
                .help(name(index))
                .accessibilityLabel(name(index))
                .accessibilityAddTraits(index == duck ? .isSelected : [])
            }
        }
        .padding(4)
        .glass()
    }

    private func name(_ index: Int) -> String { index == 0 ? model.mamaName : "Küken \(index)" }

    // MARK: Top right

    /// Buttons at the same place have the same id, so they turn into each other.
    private var toolbar: some View {
        GlassGroup {
            HStack(spacing: 8) {
                if let draft {
                    GlassPicker(
                        selection: Binding(get: { draft.erases }, set: { model.draft?.erases = $0 }),
                        values: [false, true], width: 46, id: "left", namespace: glass,
                        name: { $0 ? "Radieren" : "Malen" }
                    ) { Image(systemName: $0 ? "eraser" : "paintbrush.pointed").font(.system(size: 15, weight: .medium)) }
                    HStack(spacing: 2) {
                        SymbolButton(title: "Rückgängig", symbol: "arrow.uturn.backward") { model.draft?.undo() }
                            .disabled(draft.history.isEmpty)
                            .keyboardShortcut("z")
                        SymbolButton(title: "Wiederherstellen", symbol: "arrow.uturn.forward") { model.draft?.redo() }
                            .disabled(draft.future.isEmpty)
                            .keyboardShortcut("z", modifiers: [.command, .shift])
                    }
                    .padding(GlassSize.padding)
                    .glass("undo", in: glass)
                    Spacer(minLength: 0)
                    if asks {
                        confirmation("Verwerfen") { model.draft = nil }
                    } else {
                        GlassButton(title: "Abbrechen", symbol: "xmark", id: "middle", namespace: glass) {
                            withAnimation(Self.spring) {
                                if draft.isChanged { asks = true } else { model.draft = nil }
                            }
                        }
                        .keyboardShortcut(.cancelAction)
                    }
                    GlassButton(title: "Fertig", symbol: "checkmark", id: "main", namespace: glass, tint: .duckGreen) {
                        finish(draft)
                    }
                    .disabled(draft.isEmpty)
                    // Return answers no question.
                    .keyboardShortcut(asks ? nil : .defaultAction)
                } else {
                    GlassPicker(
                        selection: Binding(get: { model.slot }, set: { model.slot = $0 }),
                        values: Piece.Slot.allCases, width: 58, id: "left", namespace: glass,
                        name: { $0 == .head ? "Kopf" : "Hals" }
                    ) { Text($0 == .head ? "Kopf" : "Hals").fontWeight(.medium) }
                    Spacer(minLength: 0)
                    if let chosen, model.isPainted(chosen.id) {
                        if asks { confirmation("Löschen") { model.delete(chosen.id) } } else { ownPieceButtons(chosen) }
                    }
                    GlassButton(title: "Neu", symbol: "plus", id: "main", namespace: glass, tint: .duckGreen, labelled: true) {
                        endNaming()
                        withAnimation(Self.spring) { model.draft = Draft(duck: duck, slot: slot) }
                    }
                }
            }
            .animation(Self.spring, value: asks)
        }
    }

    private func confirmation(_ title: String, perform: @escaping () -> Void) -> some View {
        Confirmation(title: title, id: "middle", namespace: glass) { confirmed in
            withAnimation(Self.spring) {
                asks = false
                if confirmed { perform() }
            }
        }
    }

    private func ownPieceButtons(_ piece: Piece) -> some View {
        HStack(spacing: 2) {
            SymbolButton(title: "Bearbeiten", symbol: "paintbrush.pointed") {
                endNaming()
                withAnimation(Self.spring) { model.draft = Draft(piece, duck: duck, slot: slot) }
            }
            ShareLink(item: SharedPiece(piece), preview: SharePreview(piece.name)) {
                SymbolButton.label("square.and.arrow.up")
            }
                .buttonStyle(SoftButtonStyle())
                .help("Verschenken")
                .accessibilityLabel("Verschenken")
            SymbolButton(title: "Löschen", symbol: "trash") { asks = true }
        }
        .padding(GlassSize.padding)
        .glass("middle", in: glass)
    }

    // MARK: Gallery

    private var gallery: some View {
        ScrollViewReader { scroller in
            tiles.onChange(of: naming, initial: true) { if let naming { scroller.scrollTo(naming) } }
        }
    }

    private var tiles: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(86), spacing: 9), count: 4), spacing: 10) {
                tile(.season, "Jahreszeit")
                tile(.nothing, "Nichts")
                ForEach(model.pieces(slot)) { piece in
                    // Keeps its colour while it is worn.
                    tile(piece.id == chosen?.id ? choice : .piece(piece.id), piece.name)
                }
            }
            .padding(.top, 6)
            // The last row can always be scrolled above the colours.
            .padding(.bottom, 72)
        }
        .scrollIndicators(.never)
        .overlay(alignment: .bottom) {
            tints.padding(.bottom, 16).animation(Self.spring, value: chosen?.canBeTinted)
        }
    }

    private func tile(_ choice: Outfit.Choice, _ title: String) -> some View {
        VStack(spacing: 4) {
            picture(choice, title)
            if case .piece(let id, _) = choice, model.isPainted(id) {
                ownTitle(id, title, isSelected: choice == self.choice)
            } else {
                label(title, isSelected: choice == self.choice).accessibilityHidden(true)
            }
        }
    }

    private func label(_ title: String, isSelected: Bool) -> some View {
        Text(title)
            .font(.system(size: 11.5))
            .foregroundStyle(isSelected ? .primary : .secondary)
            .lineLimit(1)
            .frame(width: 86, height: 16)
    }

    /// A click on the name changes it, like in the Finder.
    @ViewBuilder
    private func ownTitle(_ id: String, _ title: String, isSelected: Bool) -> some View {
        if naming == id {
            TextField("Name", text: $typedName)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5))
                .multilineTextAlignment(.center)
                .focused($isNaming)
                .onSubmit { endNaming() }
                .onExitCommand { naming = nil }
                .padding(.horizontal, 3)
                .frame(width: 86, height: 16)
                .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 4))
                .overlay { RoundedRectangle(cornerRadius: 4).stroke(Color.duckGreen, lineWidth: 1.5) }
                .onAppear { isNaming = true }
        } else {
            Button { startNaming(id, title) } label: { label(title, isSelected: isSelected) }
                .buttonStyle(SoftButtonStyle(shape: AnyShape(.rect(cornerRadius: 4))))
                .help("Umbenennen")
                .accessibilityLabel("\(title) umbenennen")
        }
    }

    private func startNaming(_ id: String, _ name: String) {
        endNaming()
        typedName = name
        naming = id
    }

    private func endNaming() {
        if let naming { model.rename(naming, typedName) }
        naming = nil
    }

    private func picture(_ choice: Outfit.Choice, _ title: String) -> some View {
        let selected = choice == self.choice
        return Button { wear(choice, duck) } label: {
            portrait(choice)
                .frame(width: 86, height: 86)
                .background(.quaternary.opacity(0.6))
                .clipShape(.rect(cornerRadius: 18))
                .overlay {
                    RoundedRectangle(cornerRadius: 18).strokeBorder(Color.duckGreen, lineWidth: selected ? 3 : 0)
                }
        }
        .buttonStyle(SoftButtonStyle(shape: AnyShape(.rect(cornerRadius: 18))))
        .simultaneousGesture(
            DragGesture(minimumDistance: 6, coordinateSpace: .named("wardrobe"))
                .updating($drag) { value, drag, _ in drag = Drag(choice: choice, place: value.location) }
                .onEnded { value in
                    let small = (0...model.chicks).first { places[$0]?.contains(value.location) == true }
                    guard let target = small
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

    /// Colours of the chosen piece, floating above the tiles.
    @ViewBuilder
    private var tints: some View {
        if let chosen, chosen.canBeTinted, case .piece(_, let tint) = choice {
            let color = Binding(
                get: { tint ?? chosen.defaultTint ?? 0 },
                set: { model.wear(.piece(chosen.id, tint: $0), slot, duck: duck) })
            HStack(spacing: 9) {
                ForEach(Piece.tints, id: \.main) { tint in
                    Swatch(color: tint.main, size: 22, isSelected: tint.main == color.wrappedValue) {
                        color.wrappedValue = tint.main
                    }
                }
                MixedSwatch(
                    color: color, size: 22, isSelected: !Piece.tints.contains { $0.main == color.wrappedValue })
            }
            .padding(.horizontal, 14)
            .frame(height: GlassSize.height)
            .glass()
            .transition(.scale(scale: 0.8).combined(with: .opacity))
        }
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

    private func easel(_ draft: Draft) -> some View {
        Easel(
            duck: SpriteImages.duck(model.kind(draft.duck), .stand), kind: model.kind(draft.duck), draft: binding(draft))
    }

    /// Keeps showing the last state while the painting fades out.
    private func binding(_ draft: Draft) -> Binding<Draft> {
        Binding(get: { model.draft ?? draft }, set: { if model.draft != nil { model.draft = $0 } })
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
            model.draft = nil
        }
        wear(.piece(piece.id), duck)
        if draft.id == nil { startNaming(piece.id, piece.name) }
    }
}
