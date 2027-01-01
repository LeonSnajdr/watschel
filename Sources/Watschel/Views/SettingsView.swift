import ServiceManagement
import SwiftUI
import WatschelCore

struct SettingsView: View {
    private enum Tab: String, CaseIterable {
        case general = "Allgemein"
        case ducks = "Enten"
        case days = "Feste"
        case sounds = "Töne"
        case updates = "Updates"
    }

    @Environment(AppModel.self) private var model
    @Environment(Updater.self) private var updater
    @State private var tab = Tab.ducks

    var body: some View {
        @Bindable var model = model
        @Bindable var updater = updater
        VStack(spacing: 0) {
            HeaderScene(
                season: Season(month: model.month), chicks: model.chicks,
                wearing: { model.wearing($0, hat: model.occasion?.hat(for: model.kind($0))) }, size: model.size,
                sleeping: model.sleeping, hidden: model.hidden, height: 170)
            GlassPicker(
                selection: $tab, values: Tab.allCases, width: 78, name: \.rawValue
            ) { Text($0.rawValue).fontWeight(.medium) }
            .padding(.vertical, 14)

            ScrollView {
                Card {
                    switch tab {
                    case .general:
                        ToggleRow(
                            title: "Beim Anmelden starten",
                            detail: model.loginStatus == .requiresApproval
                                ? "Erst in den Systemeinstellungen unter „Anmeldeobjekte“ erlauben" : nil,
                            isOn: Binding(get: { model.loginStatus == .enabled }, set: { model.setStartsAtLogin($0) }))
                        ToggleRow(
                            title: "Bei Vollbild ausblenden", detail: "Filme und Spiele bleiben entenfrei",
                            isOn: $model.hideInFullScreen)
                        Row(title: "Schnee, Blüten und Blätter", detail: "Auch Konfetti und Feuerwerk an Festen") {
                            Picker("Schnee, Blüten und Blätter", selection: $model.weather) {
                                Text("Aus").tag(0.0)
                                Text("Wenig").tag(1.0)
                                Text("Viel").tag(3.0)
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                        ToggleRow(
                            title: "Schnee bleibt liegen", detail: "Im Winter, Enten bauen auch Schneemänner",
                            isOn: $model.snowSettles
                        )
                        .disabled(model.weather == 0)
                    case .ducks:
                        Row(title: "Name der Mama") {
                            TextField("Name der Mama", text: $model.mamaName).labelsHidden().frame(width: 130)
                        }
                        Row(title: "Küken") { ChickStepper(count: $model.chicks) }
                        Row(title: "Größe") {
                            Slider(value: $model.size, in: AppModel.sizes).frame(width: 150).tint(.duckGreen)
                                .accessibilityLabel("Größe")
                        }
                        ToggleRow(title: "Nachts schlafen", detail: "Von 22 bis 7 Uhr", isOn: $model.sleepAtNight)
                        ToggleRow(
                            title: "Abends kuscheln", detail: "Gähnen ab halb zehn, nachts Schlafmützen",
                            isOn: $model.cuddlesAtNight
                        )
                        .disabled(!model.sleepAtNight)
                    case .days:
                        ToggleRow(
                            title: "Besondere Tage feiern", detail: "Auch Silvester", isOn: $model.celebrates.animation())
                        if model.celebrates {
                            ForEach(model.specialDays) { day in
                                SpecialDayRow(day: binding(day)) {
                                    withAnimation { model.specialDays.removeAll { $0.id == day.id } }
                                }
                            }
                            AddRow(title: "Tag hinzufügen") {
                                withAnimation { model.specialDays.append(.today(.birthday)) }
                            }
                        }
                    case .sounds:
                        ToggleRow(title: "Quaken", isOn: $model.quacks)
                        Row(title: "Lautstärke") {
                            Slider(value: $model.volume, in: 0...1).frame(width: 150).tint(.duckGreen)
                                .accessibilityLabel("Lautstärke")
                        }
                        ToggleRow(
                            title: "Nur beim Anklicken", detail: "Sonst quaken sie ab und zu von selbst",
                            isOn: $model.onlyQuackOnClick)
                    case .updates:
                        Row(title: "Watschel \(updater.version)", detail: updater.status) {
                            Button("Jetzt suchen") { updater.check() }.buttonBorderShape(.capsule)
                        }
                        .overlay(alignment: .leading) {
                            // Nobody has to know.
                            Color.clear.frame(width: 130).contentShape(.rect)
                                .onTapGesture(count: 5) { model.openDeveloper() }
                                .accessibilityHidden(true)
                        }
                        ToggleRow(title: "Automatisch suchen", detail: "Einmal am Tag", isOn: $updater.checksAutomatically)
                        ToggleRow(title: "Automatisch installieren", isOn: $updater.installsAutomatically)
                            .disabled(!updater.checksAutomatically)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
            // As high as the longest fixed tab, so that the window keeps its size.
            .frame(height: 244)
        }
        .frame(width: 470)
        .onAppear { model.refreshLoginStatus() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshLoginStatus()
        }
    }

    /// Stays valid while a removed row fades out.
    private func binding(_ day: SpecialDay) -> Binding<SpecialDay> {
        Binding(
            get: { model.specialDays.first { $0.id == day.id } ?? day },
            set: { new in
                if let i = model.specialDays.firstIndex(where: { $0.id == day.id }) { model.specialDays[i] = new }
            })
    }
}
