import SwiftUI

struct UpdateView: View {
    @Environment(Updater.self) private var updater

    var body: some View {
        VStack(spacing: 0) {
            HeaderScene(chicks: 0, gift: true, height: 140, bottom: 20)
            VStack(alignment: .leading, spacing: 20) {
                switch updater.phase {
                case .offer:
                    text("Watschel \(updater.newVersion) ist da", updater.notes)
                    VStack(spacing: 6) {
                        Button("Jetzt aktualisieren") { updater.install() }
                            .buttonStyle(PrimaryButtonStyle())
                            .keyboardShortcut(.defaultAction)
                        Button("Später") { updater.closeWindow() }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 30)
                    }
                case .working(let step, let progress):
                    text("Watschel \(updater.newVersion)", step)
                    ProgressView(value: progress).progressViewStyle(.linear).tint(.duckGreen)
                case .failed(let message):
                    text("Hat nicht geklappt", message)
                    Button("Schließen") { updater.closeWindow() }
                        .buttonStyle(PrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(24)
        }
        .frame(width: 340)
        .fillsTitleBar()
    }

    private func text(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.title2.bold())
            Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
