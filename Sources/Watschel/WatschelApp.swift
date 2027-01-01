import SwiftUI

@main
struct WatschelApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra {
            MainMenuView().environment(delegate.model)
        } label: {
            Image(nsImage: SpriteImages.menuBarIcon)
        }
        .menuBarExtraStyle(.window)

        Window("Einstellungen", id: "settings") {
            SettingsView().environment(delegate.model).environment(delegate.updater)
        }
        .cardWindow()
        .defaultLaunchBehavior(.suppressed)

        Window("Willkommen", id: "welcome") {
            WelcomeView().environment(delegate.model)
        }
        .cardWindow()
        .defaultLaunchBehavior(delegate.model.welcomed ? .suppressed : .presented)
    }
}

extension Scene {
    fileprivate func cardWindow() -> some Scene {
        windowStyle(.hiddenTitleBar)
            .windowResizability(.contentSize)
            .restorationBehavior(.disabled)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    let updater = Updater()

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
        updater.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
