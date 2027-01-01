import SwiftUI

struct MainMenuView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            HeaderScene(chicks: model.chicks, size: model.size, sleeping: model.sleeping)
            PillBar {
                Button("Füttern", systemImage: "fork.knife") { model.feed() }
                    .buttonStyle(PillButtonStyle())
                Button("Rufen", systemImage: "speaker.wave.2") { model.call() }
                    .buttonStyle(PillButtonStyle())
                Button("Schlafen", systemImage: "moon") { model.toggleSleep() }
                    .buttonStyle(PillButtonStyle(selected: model.sleeping))
                    .accessibilityAddTraits(model.sleeping ? .isSelected : [])
            }
            .disabled(model.hidden || !model.welcomed)

            Card {
                Row(title: "Küken") { ChickStepper(count: $model.chicks) }
                ToggleRow(title: "Quaken", isOn: $model.quacks)
                ToggleRow(title: "Enten ausblenden", isOn: $model.hidden)
            }
            .padding(.horizontal, 16)

            HStack {
                Button("Einstellungen …") {
                    openWindow(id: "settings")
                    NSApp.activate()
                    dismiss()
                }
                Spacer()
                Button("Beenden") { NSApp.terminate(nil) }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 30)
            .padding(.vertical, 14)
        }
        .frame(width: 330)
    }
}
