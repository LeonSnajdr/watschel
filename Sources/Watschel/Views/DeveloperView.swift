import SwiftUI
import WatschelCore

/// For trying everything out without waiting for snow, the night or a birthday. Opens with five clicks on the version in
/// the settings. Nothing of it is saved.
struct DeveloperView: View {
    private enum Tab: String, CaseIterable {
        case snow = "Schnee"
        case time = "Zeit"
        case ducks = "Enten"
        case extras = "Extras"
    }

    private enum Who: String, CaseIterable {
        case mama = "Mama"
        case chicks = "Küken"
        case all = "Alle"

        var chicks: Bool? { self == .all ? nil : self == .chicks }
    }

    @Environment(AppModel.self) private var model
    @Environment(Updater.self) private var updater
    @State private var tab = Tab.snow
    @State private var who = Who.mama

    private static let width: CGFloat = 432

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 10) {
                GlassPicker(selection: $tab, values: Tab.allCases, width: 72, name: \.rawValue) {
                    Text($0.rawValue).fontWeight(.medium)
                }
                GlassButton(title: "Alles zurücksetzen", symbol: "arrow.counterclockwise") {
                    withAnimation(.bouncy(duration: 0.35)) {
                        who = .mama
                        model.endTryout()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            // Every tab is equally high, so that nothing moves.
            pane.frame(width: Self.width, height: 312, alignment: .top)
        }
        .padding(.top, 14)
        .padding(.bottom, 20)
        .padding(.horizontal, 18)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder
    private var pane: some View {
        switch tab {
        case .snow:
            VStack(spacing: 22) {
                grid {
                    tile("Kein Schnee", .snow(0)) { model.setSnow(0) }
                    tile("Wenig", .snow(0.22)) { model.setSnow(0.25) }
                    tile("Mittel", .snow(0.55)) { model.setSnow(0.6) }
                    tile("Viel", .snow(1)) { model.setSnow(1) }
                    tile("Schneeball", .ball) { model.addBall() }
                    tile("Schneemann", .snowman) { model.addSnowman() }
                    tile("Ente wirft", .toss) { model.letADuckThrow() }.disabled(model.chicks == 0)
                    tile("Greifzonen", .grip, isSelected: model.tryout.showsGrips) { model.toggleGrips() }
                }
                HStack {
                    Text("Tempo").fontWeight(.semibold)
                    Spacer()
                    GlassPicker(
                        selection: Binding(get: { model.tryout.pace }, set: { model.setSnowPace($0) }), values: [1, 20, 60],
                        width: 64, name: { "\(Int($0))-fach" }
                    ) { Text("\(Int($0))×").fontWeight(.medium) }
                }
                .padding(.leading, 16)
                .padding(.trailing, 9)
                .frame(height: 58)
                .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 18))
            }
        case .time:
            VStack(spacing: 14) {
                // Time goes on meanwhile.
                TimelineView(.everyMinute) { _ in TimeStrip() }.frame(height: 76)
                grid {
                    ForEach([(1, "Winter"), (4, "Frühling"), (7, "Sommer"), (10, "Herbst")], id: \.0) { month, name in
                        let season = Season(month: month)
                        tile(name, .season(season), isSelected: Season(month: model.month) == season) {
                            model.setMonth(month)
                        }
                    }
                    tile("Kein Fest", .duck(.stand), isSelected: model.occasion == nil) { model.setOccasion(nil) }
                    tile("Geburtstag", .cake, isSelected: model.occasion == .birthday) { model.setOccasion(.birthday) }
                    tile("Jahrestag", .bouquet, isSelected: model.occasion == .anniversary) { model.setOccasion(.anniversary) }
                    tile("Silvester", .fireworks, isSelected: model.occasion == .newYear) { model.setOccasion(.newYear) }
                }
            }
        case .ducks:
            VStack(spacing: 14) {
                GlassPicker(selection: $who, values: Who.allCases, width: 84, height: 58, name: \.rawValue) { who in
                    HStack(alignment: .bottom, spacing: 2) {
                        if who != .mama { head(.chick) }
                        if who == .chicks { head(.chick) } else { head(.mama) }
                    }
                }
                .frame(height: 76)
                grid {
                    act("Streicheln", .pet, .hearts)
                    act("Jubeln", .cheer, .jump)
                    act("Umfallen", .tip, .tipped)
                    act("Schwindlig", .dizzy, .duck(.dizzy))
                    act("Gähnen", .yawn, .duck(.yawn))
                    act("Einschlafen", .sleep, .asleep)
                    act("Aufwecken", .wake, .duck(.sit))
                    act("Erschrecken", .startle, .startled)
                }
            }
        case .extras:
            grid {
                tile("Herzen", .bigHeart) { model.show(.hearts) }
                tile("Konfetti", .confetti) { model.show(.confetti) }
                tile("Feuerwerk", .fireworks) { model.show(.fireworks) }.disabled(!model.showsWeather)
                tile("Schneewolke", .puff) { model.show(.puff) }
                tile("Begrüßung", .family) { model.openWelcome() }
                tile("Update", .update) { updater.preview() }
            }
        }
    }

    private func grid(@ViewBuilder content: () -> some View) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(DeveloperPicture.size.width), spacing: 10), count: 4), spacing: 10) {
            content()
        }
    }

    private func tile(
        _ title: String, _ picture: DeveloperPicture, isSelected: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            PictureTile(
                title: title, isSelected: isSelected, width: DeveloperPicture.size.width,
                height: DeveloperPicture.size.height
            ) { picture }
        }
        .buttonStyle(SoftButtonStyle(shape: nil))
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func act(_ title: String, _ act: Act, _ picture: DeveloperPicture) -> some View {
        tile(title, picture) { model.perform(act, chicks: who.chicks) }
            .disabled(who == .chicks && model.chicks == 0)
    }

    private func head(_ kind: Kind) -> some View {
        Sprite(image: SpriteImages.duck(kind, .stand), pixel: 2)
    }
}

/// The whole day as a sky, with sun or moon where it is now.
private struct TimeStrip: View {
    @Environment(AppModel.self) private var model
    private static let step = 30
    private static let edge: CGFloat = 24

    private static let day = Gradient(stops: [
        (0, 0x1C223E), (0.22, 0x3B4270), (0.29, 0xE8A58C), (0.36, 0xA9CFE8), (0.55, 0x7CB6E0), (0.74, 0xA9CFE8),
        (0.82, 0xE99A7C), (0.89, 0x4A4678), (1, 0x1C223E),
    ].map { (place: Double, color: Int) in .init(color: Color(rgb: color), location: place) })

    var body: some View {
        // Also looks again when the time was changed.
        let _ = model.tryout
        let time = Calendar.current.dateComponents([.hour, .minute], from: Clock.now)
        let minutes = (time.hour ?? 0) * 60 + (time.minute ?? 0)
        let isNight = minutes < 6 * 60 + 30 || minutes >= 20 * 60
        let text = String(format: "%d:%02d", minutes / 60, minutes % 60)
        VStack(spacing: 4) {
            HStack {
                Text("Uhrzeit").fontWeight(.semibold)
                Spacer()
                Text(text).foregroundStyle(.secondary).monospacedDigit()
            }
            .frame(height: 18)
            GeometryReader { area in
                let width = area.size.width
                ZStack(alignment: .leading) {
                    LinearGradient(gradient: Self.day, startPoint: .leading, endPoint: .trailing)
                    Canvas { context, size in
                        for i in 0..<30 {
                            let place = i % 3 == 0 ? 0.89 + Double(i * 53 % 100) * 0.0011 : Double(i * 37 % 100) * 0.0021
                            let side: CGFloat = i % 3 == 0 ? 3 : 2
                            let star = CGRect(
                                x: (place * size.width).rounded(), y: CGFloat(5 + i * i * 7 % 43), width: side, height: side)
                            context.fill(Path(star), with: .color(.white.opacity(0.75)))
                        }
                    }
                    Sprite(image: isNight ? DeveloperPicture.moon : DeveloperPicture.sun, pixel: 4)
                        .frame(width: 2 * Self.edge)
                        .offset(x: (width - 2 * Self.edge) * CGFloat(minutes) / (24 * 60))
                }
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { value in
                        let share = (value.location.x - Self.edge) / (width - 2 * Self.edge)
                        set(Int((share * 24 * 60 / CGFloat(Self.step)).rounded()) * Self.step)
                    })
            }
            .frame(height: 54)
            .clipShape(.rect(cornerRadius: 18))
        }
        .accessibilityElement()
        .accessibilityLabel("Uhrzeit")
        .accessibilityValue(text)
        .accessibilityAdjustableAction { set((minutes / Self.step + ($0 == .increment ? 1 : -1)) * Self.step) }
    }

    private func set(_ minutes: Int) { model.setTime(min(max(minutes, 0), 24 * 60 - Self.step)) }
}
