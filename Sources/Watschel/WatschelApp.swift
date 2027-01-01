import SwiftUI
import WatschelCore

@main
struct WatschelApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    // All windows are opened from AppKit menus, which SwiftUI scenes do not support. An app needs at least one scene.
    var body: some Scene {
        Settings { EmptyView() }
            .commands { CommandGroup(replacing: .appSettings) {} }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private let updater = Updater()
    private var statusMenu: StatusMenu?
    private var windows: [String: NSWindow] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.openWardrobe = { [weak self] in self?.showWardrobe() }
        model.openWelcome = { [weak self] in self?.showWelcome() }
        model.openDeveloper = { [weak self] in self?.showDeveloper() }
        statusMenu = StatusMenu(
            model: model, openSettings: { [weak self] in self?.showSettings() },
            openWelcome: { [weak self] in self?.showWelcome() })
        model.start()
        updater.start()
        if !model.welcomed { showWelcome() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Opening the app again is the way in if the menu bar icon does not fit next to the notch.
    /// The ducks are windows too, so the flag does not help.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !windows.values.contains(where: \.isVisible) { model.welcomed ? showSettings() : showWelcome() }
        return false
    }

    /// Clothes somebody shared.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            do {
                model.receive(try SharedPiece(contentsOf: url).piece)
                showWardrobe()
            } catch {
                let alert = NSAlert()
                alert.messageText = "„\(url.lastPathComponent)“ passt den Enten nicht"
                alert.informativeText = "In der Datei ist keine Entenkleidung."
                NSApp.activate(ignoringOtherApps: true)
                alert.runModal()
            }
        }
    }

    private func showWelcome() {
        show("Willkommen") { WelcomeView { [weak self] in self?.windows["Willkommen"]?.close() }.environment(self.model) }
    }

    private func showSettings() {
        show("Einstellungen") { SettingsView().environment(self.model).environment(self.updater) }
    }

    private func showWardrobe() {
        show("Kleiderschrank") { WardrobeView().environment(self.model) }
    }

    private func showDeveloper() {
        show("Entwickler") { DeveloperView().environment(self.model).environment(self.updater) }
    }

    private func show(_ title: String, @ViewBuilder content: () -> some View) {
        let window = windows[title] ?? .card(title, content: content())
        // An empty toolbar moves the window buttons into our inset card and makes the corners rounder.
        if ["Kleiderschrank", "Entwickler"].contains(title), window.toolbar == nil { window.toolbar = NSToolbar() }
        windows[title] = window
        // A menu bar app is never active by itself, so its windows would open behind others.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }
}

extension NSWindow {
    /// The look of all our windows: no title, content up to the top edge.
    static func card(_ title: String, content: some View) -> NSWindow {
        let controller = NSHostingController(rootView: content)
        controller.safeAreaRegions = []
        let window = NSWindow(contentViewController: controller)
        window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        window.title = title
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.setContentSize(controller.view.fittingSize)
        window.center()
        return window
    }
}
