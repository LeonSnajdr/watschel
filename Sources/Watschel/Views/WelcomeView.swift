import SwiftUI

struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    let close: () -> Void
    @State private var startAtLogin = true

    var body: some View {
        VStack(spacing: 0) {
            HeaderScene(chicks: 2, height: 140, bottom: 20)
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Deine Enten sind da").font(.title2.bold())
                    Text("Sie sitzen auf deinen Fenstern und lassen sich streicheln, tragen und füttern. Alles Weitere steckt in der kleinen Ente oben in der Menüleiste.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ToggleRow(title: "Beim Anmelden starten", isOn: $startAtLogin)
                Button("Enten rauslassen") {
                    // Only looked at again.
                    if model.welcomed { return close() }
                    if startAtLogin { model.setStartsAtLogin(true) }
                    model.finishWelcome()
                    close()
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
            .padding(24)
        }
        .frame(width: 340)
    }
}
