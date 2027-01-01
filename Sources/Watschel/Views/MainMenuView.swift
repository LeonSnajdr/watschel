import SwiftUI

struct MainMenuView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            HeaderScene(chicks: model.chicks, size: model.size, sleeping: model.sleeping, hidden: model.hidden)
            if model.welcomed { actions } else { letOut }

            Card {
                Row(title: "Küken") { ChickStepper(count: $model.chicks) }
                ToggleRow(title: "Quaken", isOn: $model.quacks)
                ToggleRow(title: "Enten ausblenden", isOn: $model.hidden)
            }
            .padding(.horizontal, 16)

            HStack {
                Button("Einstellungen …") {
                    openWindow(id: "settings")
                    bringToFront("settings")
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

    private var actions: some View {
        PillBar {
            Button { model.feed() } label: {
                Label {
                    Text("Füttern")
                } icon: {
                    Image(decorative: SpriteImages.bread, scale: 1)
                        .interpolation(.none).resizable().frame(width: 16, height: 16)
                }
            }
            .buttonStyle(PillButtonStyle())
            Button("Rufen", systemImage: "speaker.wave.2") { model.call() }
                .buttonStyle(PillButtonStyle())
            Button("Schlafen", systemImage: "moon") { model.toggleSleep() }
                .buttonStyle(PillButtonStyle(selected: model.sleeping))
                .accessibilityAddTraits(model.sleeping ? .isSelected : [])
        }
        .disabled(model.hidden)
    }

    /// In case the welcome window was closed without letting the ducks out.
    private var letOut: some View {
        Button("Enten rauslassen") {
            model.finishWelcome()
            dismissWindow(id: "welcome")
        }
        .buttonStyle(PrimaryButtonStyle())
        .padding(16)
    }
}
