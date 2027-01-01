import SwiftUI

/// One of the round buttons at the top of our menus.
struct RoundAction: Identifiable {
    let title: String
    let symbol: String
    let perform: @MainActor () -> Void
    var id: String { title }
}

/// Menu item that runs a closure.
final class ActionItem: NSMenuItem {
    private let perform: @MainActor () -> Void

    init(_ title: String, isOn: Bool = false, perform: @escaping @MainActor () -> Void) {
        self.perform = perform
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
        state = isOn ? .on : .off
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError() }

    @objc private func run() {
        let perform = perform
        MainActor.assumeIsolated { perform() }
    }
}

extension NSMenu {
    @MainActor
    func addRoundButtons(_ actions: [RoundAction]) {
        let buttons = actions.map { action in
            RoundAction(title: action.title, symbol: action.symbol) { [weak self] in
                self?.cancelTracking()
                // After the menu is gone, otherwise a new window may not get the keyboard.
                DispatchQueue.main.async { action.perform() }
            }
        }
        let item = NSMenuItem()
        let view = NSHostingView(rootView: RoundButtons(actions: buttons))
        view.frame.size = view.fittingSize
        item.view = view
        addItem(item)
    }
}

private struct RoundButtons: View {
    let actions: [RoundAction]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(actions) { action in RoundButton(action: action) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

private struct RoundButton: View {
    let action: RoundAction
    @State private var hovered = false

    var body: some View {
        Button(action: action.perform) {
            VStack(spacing: 5) {
                Image(systemName: action.symbol)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(hovered ? .white : .primary)
                    .frame(width: 42, height: 42)
                    .background(hovered ? AnyShapeStyle(Color.duckGreen) : AnyShapeStyle(.quaternary), in: .circle)
                    .scaleEffect(hovered ? 1.12 : 1)
                Text(action.title).font(.system(size: 11)).lineLimit(1)
            }
            .frame(width: 62)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(.bouncy(duration: 0.3, extraBounce: 0.2), value: hovered)
    }
}

/// The duck in the menu bar.
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let model: AppModel
    private let openSettings: () -> Void
    private let openWelcome: () -> Void

    init(model: AppModel, openSettings: @escaping () -> Void, openWelcome: @escaping () -> Void) {
        self.model = model
        self.openSettings = openSettings
        self.openWelcome = openWelcome
        super.init()
        item.button?.image = SpriteImages.menuBarIcon
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !model.welcomed {
            // In case the welcome window was closed without letting the ducks out.
            menu.addItem(ActionItem("Enten rauslassen") { [openWelcome] in openWelcome() })
        } else if model.hidden {
            menu.addItem(ActionItem("Enten zeigen") { [model] in model.hidden = false })
        } else {
            menu.addRoundButtons([
                RoundAction(title: "Füttern", symbol: "fork.knife") { [model] in model.feed() },
                RoundAction(title: "Rufen", symbol: "megaphone") { [model] in model.call() },
                RoundAction(
                    title: model.sleeping ? "Wecken" : "Schlafen", symbol: model.sleeping ? "sun.max" : "moon"
                ) { [model] in model.toggleSleep() },
                RoundAction(title: "Anziehen", symbol: "tshirt") { [model] in model.openWardrobe() },
            ])
        }
        if model.welcomed, !model.hidden, model.canBuildSnowman {
            menu.addItem(.separator())
            menu.addItem(ActionItem("Schneemann bauen") { [model] in model.buildSnowman() })
        }
        menu.addItem(.separator())
        menu.addItem(ActionItem("Einstellungen …") { [openSettings] in openSettings() })
        menu.addItem(.separator())
        if model.welcomed, !model.hidden {
            menu.addItem(ActionItem("Enten ausblenden") { [model] in model.hidden = true })
        }
        menu.addItem(ActionItem("Watschel beenden") { NSApp.terminate(nil) })
    }
}
