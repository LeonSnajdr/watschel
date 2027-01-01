import AppKit
import Observation
import ServiceManagement
import WatschelCore

/// Settings plus the loop that connects the duck world to panels and sounds.
@MainActor @Observable
final class AppModel {
    // MARK: Settings

    var mamaName: String { didSet { defaults.set(mamaName, forKey: "mamaName") } }
    var chicks: Int {
        didSet {
            defaults.set(chicks, forKey: "chicks")
            if welcomed { world.setChicks(chicks) }
        }
    }
    var size: Double {
        didSet {
            defaults.set(size, forKey: "size")
            world.scale = size
        }
    }
    var quacks: Bool { didSet { defaults.set(quacks, forKey: "quacks") } }
    var volume: Double { didSet { defaults.set(volume, forKey: "volume") } }
    var onlyQuackOnClick: Bool { didSet { defaults.set(onlyQuackOnClick, forKey: "onlyQuackOnClick") } }
    var sleepAtNight: Bool { didSet { defaults.set(sleepAtNight, forKey: "sleepAtNight") } }
    var hideInFullScreen: Bool {
        didSet {
            defaults.set(hideInFullScreen, forKey: "hideInFullScreen")
            removePanels()
        }
    }
    var hidden = false { didSet { hidden ? stop() : start() } }
    private(set) var welcomed: Bool
    private(set) var loginStatus = SMAppService.mainApp.status
    /// Mirrors the world, which wakes up by itself when there is bread.
    private(set) var sleeping = false

    // MARK: Internals

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var world = World()
    @ObservationIgnored private var panels: [Int: SpritePanel] = [:]
    @ObservationIgnored private let sounds = Sounds()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastTick: TimeInterval = 0
    @ObservationIgnored private var windows: [WindowInfo] = []
    @ObservationIgnored private var lastWindowRead: TimeInterval = 0
    @ObservationIgnored private var lastWindowChange: TimeInterval = 0
    @ObservationIgnored private var wasNight = false

    init() {
        defaults.register(defaults: [
            "mamaName": "Mama", "chicks": 3, "size": 1.0, "quacks": true, "volume": 0.3,
            "onlyQuackOnClick": true, "sleepAtNight": true, "hideInFullScreen": true,
        ])
        mamaName = defaults.string(forKey: "mamaName") ?? "Mama"
        chicks = defaults.integer(forKey: "chicks")
        size = defaults.double(forKey: "size")
        quacks = defaults.bool(forKey: "quacks")
        volume = defaults.double(forKey: "volume")
        onlyQuackOnClick = defaults.bool(forKey: "onlyQuackOnClick")
        sleepAtNight = defaults.bool(forKey: "sleepAtNight")
        hideInFullScreen = defaults.bool(forKey: "hideInFullScreen")
        welcomed = defaults.bool(forKey: "welcomed")
        world.scale = size
    }

    // MARK: Actions

    func finishWelcome() {
        welcomed = true
        defaults.set(true, forKey: "welcomed")
        start()
    }

    func feed(_ id: Int? = nil) { world.feed(id, pieces: id == nil ? 3 : 1) }
    func pet(_ id: Int, quietly: Bool = false) { world.pet(id, quietly: quietly) }
    func nap(_ id: Int) { world.nap(id) }
    func setStays(_ id: Int, _ stays: Bool) { world.setStays(id, stays) }
    func hold(_ id: Int, at feet: CGPoint) { world.hold(id, x: feet.x, y: feet.y) }
    func drop(_ id: Int) { world.drop(id) }

    func call() {
        let screen = NSScreen.screens.firstIndex { $0.frame.contains(NSEvent.mouseLocation) } ?? 0
        world.call(toFloor: -1 - screen)
    }

    func toggleSleep() {
        world.sleeping.toggle()
        sleeping = world.sleeping
    }

    func setStartsAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Login item: \(error)")
        }
        refreshLoginStatus()
    }

    /// It can also be changed in System Settings.
    func refreshLoginStatus() { loginStatus = SMAppService.mainApp.status }

    // MARK: Loop

    func start() {
        guard timer == nil, welcomed, !hidden else { return }
        if world.ducks.isEmpty {
            world.setChicks(chicks)
            // Let them fall in from the top of the main screen.
            let area = NSScreen.screens.first?.visibleFrame ?? .zero
            for (i, duck) in world.ducks.enumerated() {
                world.hold(duck.id, x: area.midX - CGFloat(i) * 40, y: area.maxY - 80)
                world.drop(duck.id)
            }
        }
        lastTick = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        // .common keeps ducks moving while a menu is open or a duck is dragged.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        removePanels()
    }

    private func removePanels() {
        panels.values.forEach { $0.close() }
        panels = [:]
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        updateNight()
        readWindows(now)

        let edges = platforms(
            windows: windows, screens: NSScreen.screens.map(\.visibleFrame),
            headroom: 66 * size, minWidth: 90 * size, inset: 24 * size)
        for event in world.tick(now - lastTick, platforms: edges) { play(event) }
        lastTick = now
        if sleeping != world.sleeping { sleeping = world.sleeping }
        show()
    }

    /// Reading the window list is the expensive part: 10 times a second, every frame only while a window moves.
    private func readWindows(_ now: TimeInterval) {
        guard now - lastWindowChange < 0.5 || now - lastWindowRead >= 0.1 else { return }
        lastWindowRead = now
        let current = readWindowList()
        if current != windows { lastWindowChange = now }
        windows = current
    }

    /// Only acts when night starts or ends, so the sleep button can override it.
    private func updateNight() {
        let hour = Calendar.current.component(.hour, from: .now)
        let isNight = sleepAtNight && (hour >= 22 || hour < 7)
        if isNight != wasNight { world.sleeping = isNight }
        wasNight = isNight
    }

    private func play(_ event: Event) {
        guard quacks else { return }
        if case .chatter = event {
            // Ducks nobody can see, for example behind a full-screen film, keep quiet.
            let visible = panels.values.contains { $0.occlusionState.contains(.visible) }
            if onlyQuackOnClick || !visible { return }
        }
        sounds.play(event, volume: Float(volume))
    }

    private func show() {
        var unused = Set(panels.keys)
        for bread in world.bread {
            unused.remove(bread.id)
            let panel = panels[bread.id] ?? addPanel(SpritePanel(), id: bread.id)
            panel.show(SpriteImages.bread, pixel: SpriteImages.crisp(2 * size), feet: CGPoint(x: bread.body.x, y: bread.body.y))
        }
        for duck in world.ducks {
            unused.remove(duck.id)
            let panel = panels[duck.id] ?? addPanel(SpritePanel(duck: duck.id, model: self), id: duck.id)
            let effect: CGImage? =
                switch duck.pose {
                case .happy: SpriteImages.heart
                case .sleep: SpriteImages.snore
                default: nil
                }
            panel.show(
                SpriteImages.duck(duck.kind, duck.pose), pixel: SpriteImages.crisp((duck.kind == .mama ? 3 : 2.5) * size),
                feet: CGPoint(x: duck.body.x, y: duck.body.y), mirrored: duck.facesLeft, effect: effect)
        }
        for id in unused { panels.removeValue(forKey: id)?.close() }
    }

    private func addPanel(_ panel: SpritePanel, id: Int) -> SpritePanel {
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        if !hideInFullScreen { panel.collectionBehavior.insert(.fullScreenAuxiliary) }
        panels[id] = panel
        return panel
    }

    // MARK: For the context menu

    func title(_ id: Int) -> String { id == world.ducks.first?.id ? mamaName : "Küken" }
    func stays(_ id: Int) -> Bool { world.ducks.first { $0.id == id }?.stays ?? false }
}
