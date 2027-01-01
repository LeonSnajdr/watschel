import ServiceManagement
import SwiftUI
import WatschelCore

struct SettingsView: View {
    private enum Tab: String, CaseIterable {
        case general = "Allgemein"
        case ducks = "Enten"
        case sounds = "Töne"
        case updates = "Updates"
    }

    @Environment(AppModel.self) private var model
    @Environment(Updater.self) private var updater
    @State private var tab = Tab.ducks
    @Namespace private var glass

    var body: some View {
        @Bindable var model = model
        @Bindable var updater = updater
        VStack(spacing: 0) {
            HeaderScene(
                season: Season(month: model.month), chicks: model.chicks, wearing: model.wearing, size: model.size,
                sleeping: model.sleeping, hidden: model.hidden, height: 170)
            GlassPicker(
                selection: $tab, values: Tab.allCases, width: 94, id: "tabs", namespace: glass, name: \.rawValue
            ) { Text($0.rawValue).fontWeight(.medium) }
            .padding(.vertical, 14)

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
                    Row(title: "Schnee, Blüten und Blätter") {
                        Picker("Schnee, Blüten und Blätter", selection: $model.weather) {
                            Text("Aus").tag(0.0)
                            Text("Wenig").tag(1.0)
                            Text("Viel").tag(3.0)
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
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
            // As high as the longest tab, so that the window keeps its size.
            .frame(height: 226, alignment: .top)
        }
        .frame(width: 470)
        .onAppear { model.refreshLoginStatus() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshLoginStatus()
        }
    }
}
