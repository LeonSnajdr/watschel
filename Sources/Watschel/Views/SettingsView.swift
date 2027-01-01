import ServiceManagement
import SwiftUI

struct SettingsView: View {
    private enum Tab: String, CaseIterable {
        case general = "Allgemein"
        case ducks = "Enten"
        case sounds = "Töne"
        case updates = "Updates"

        var symbol: String {
            switch self {
            case .general: "slider.horizontal.3"
            case .ducks: "bird"
            case .sounds: "speaker.wave.2"
            case .updates: "arrow.triangle.2.circlepath"
            }
        }
    }

    @Environment(AppModel.self) private var model
    @Environment(Updater.self) private var updater
    @State private var tab = Tab.ducks

    var body: some View {
        @Bindable var model = model
        @Bindable var updater = updater
        VStack(spacing: 0) {
            HeaderScene(chicks: model.chicks, size: model.size, sleeping: model.sleeping, hidden: model.hidden, height: 184)
            PillBar {
                ForEach(Tab.allCases, id: \.self) { item in
                    Button {
                        tab = item
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: item.symbol)
                            if item == tab { Text(item.rawValue) }
                        }
                    }
                    .buttonStyle(PillButtonStyle(selected: item == tab))
                    .help(item.rawValue)
                    .accessibilityLabel(item.rawValue)
                    .accessibilityAddTraits(item == tab ? .isSelected : [])
                }
            }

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
                    ToggleRow(title: "Nachts schlafen", detail: "Von 22 bis 7 Uhr", isOn: $model.sleepAtNight)
                case .ducks:
                    Row(title: "Name der Mama") {
                        TextField("Name der Mama", text: $model.mamaName).labelsHidden().frame(width: 130)
                    }
                    Row(title: "Küken") { ChickStepper(count: $model.chicks) }
                    Row(title: "Größe") {
                        Slider(value: $model.size, in: 0.7...1.6).frame(width: 150).tint(.duckGreen)
                            .accessibilityLabel("Größe")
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
                    ToggleRow(title: "Automatisch suchen", detail: "Einmal am Tag", isOn: $updater.checksAutomatically)
                    ToggleRow(title: "Automatisch installieren", isOn: $updater.installsAutomatically)
                        .disabled(!updater.checksAutomatically)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 22)
        }
        .frame(width: 470)
        .fillsTitleBar()
        .onAppear { model.refreshLoginStatus() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshLoginStatus()
        }
    }
}
