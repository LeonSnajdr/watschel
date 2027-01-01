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
            updateWeather()
        }
    }
    /// 0 is off.
    var weather: Double {
        didSet {
            defaults.set(weather, forKey: "weather")
            updateWeather()
        }
    }
    var hidden = false { didSet { hidden ? stop() : start() } }
    private(set) var welcomed: Bool
    private(set) var loginStatus = SMAppService.mainApp.status
    /// Mirrors the world, which wakes up by itself when there is bread.
    private(set) var sleeping = false

    // MARK: Clothes

    static let maxChicks = 5
    /// Mama first, then the chicks. Also keeps the clothes of chicks that are not there right now.
    private(set) var outfits: [Outfit] {
        didSet {
            looks = [:]
            save(outfits, "outfits")
        }
    }
    private(set) var painted: [Piece] {
        didSet {
            looks = [:]
            save(painted, "painted")
        }
    }
    private(set) var month: Int
    /// The duck and the kind of clothes shown in the wardrobe.
    var dressed = 0
    var slot = Piece.Slot.head
    /// Counts up when something outside the wardrobe wants to be shown in it.
    private(set) var wardrobeRequests = 0
    @ObservationIgnored var openWardrobe: () -> Void = {}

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
    @ObservationIgnored private var looks: [Look: CGImage] = [:]
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []
    @ObservationIgnored private let weatherPanels = WeatherPanels()

    private struct Look: Hashable {
        let index: Int
        let pose: Pose
    }

    init() {
        defaults.register(defaults: [
            "mamaName": "Mama", "chicks": 3, "size": 1.0, "quacks": true, "volume": 0.3,
            "onlyQuackOnClick": true, "sleepAtNight": true, "hideInFullScreen": true, "weather": 1.0,
        ])
        mamaName = defaults.string(forKey: "mamaName") ?? "Mama"
        chicks = min(max(defaults.integer(forKey: "chicks"), 0), Self.maxChicks)
        size = defaults.double(forKey: "size")
        quacks = defaults.bool(forKey: "quacks")
        volume = defaults.double(forKey: "volume")
        onlyQuackOnClick = defaults.bool(forKey: "onlyQuackOnClick")
        sleepAtNight = defaults.bool(forKey: "sleepAtNight")
        hideInFullScreen = defaults.bool(forKey: "hideInFullScreen")
        weather = defaults.double(forKey: "weather")
        welcomed = defaults.bool(forKey: "welcomed")
        month = Self.currentMonth()
        painted = Self.load("painted").compactMap { $0 }
        let saved: [Outfit?] = Self.load("outfits")
        outfits = (0...Self.maxChicks).map { saved.indices.contains($0) ? saved[$0] ?? Outfit() : Outfit() }
        world.scale = size
        for (center, name) in [
            (NotificationCenter.default, NSApplication.didChangeScreenParametersNotification),
            // Reduce Motion
            (NSWorkspace.shared.notificationCenter, NSWorkspace.accessibilityDisplayOptionsDidChangeNotification),
        ] {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.updateWeather() }
                })
        }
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

    // MARK: Clothes

    /// Painted pieces first, newest at the top.
    func pieces(_ slot: Piece.Slot) -> [Piece] { (painted.reversed() + Piece.builtIn).filter { $0.slot == slot } }

    func kind(_ index: Int) -> Kind { index == 0 ? .mama : .chick }

    func wearing(_ index: Int) -> [Piece] {
        outfits[index].pieces(for: kind(index), month: month, from: painted + Piece.builtIn)
    }

    func wear(_ choice: Outfit.Choice, _ slot: Piece.Slot, duck index: Int) { outfits[index][slot] = choice }

    func isPainted(_ id: String) -> Bool { painted.contains { $0.id == id } }

    /// Adds a new piece or replaces the one with the same id.
    func add(_ piece: Piece) {
        if let known = painted.firstIndex(where: { $0.id == piece.id }) {
            painted[known] = piece
        } else {
            painted.append(piece)
        }
    }

    /// Adds a piece from a file under a new id, so that it never replaces one of ours.
    func receive(_ piece: Piece) {
        slot = piece.slot
        wardrobeRequests += 1
        guard !painted.contains(where: { $0.slot == piece.slot && $0.cells == piece.cells }) else { return }
        painted.append(Piece(name: piece.name, slot: piece.slot, cells: piece.cells))
    }

    func delete(_ id: String) {
        painted.removeAll { $0.id == id }
        for index in outfits.indices {
            for slot in Piece.Slot.allCases {
                if case .piece(id, _) = outfits[index][slot] { outfits[index][slot] = .nothing }
            }
        }
    }

    private func save(_ value: some Encodable, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }

    private static func load<Value: Decodable>(_ key: String) -> [Value?] {
        UserDefaults.standard.data(forKey: key).map(decodeEach) ?? []
    }

    /// `open Watschel.app --args -month 7` shows another season.
    private static func currentMonth() -> Int {
        let forced = UserDefaults.standard.integer(forKey: "month")
        return (1...12).contains(forced) ? forced : Calendar.current.component(.month, from: .now)
    }

    /// The same image as long as nothing changes, so panels only redraw when they have to.
    private func look(_ index: Int, _ pose: Pose) -> CGImage {
        let look = Look(index: index, pose: pose)
        if let known = looks[look] { return known }
        let image = SpriteImages.duck(kind(index), pose, wearing: wearing(index))
        looks[look] = image
        return image
    }

    private func updateWeather() {
        guard timer != nil else { return weatherPanels.hide() }
        weatherPanels.show(Season(month: month), amount: weather, overFullScreen: !hideInFullScreen)
    }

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
        updateWeather()
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        removePanels()
        updateWeather()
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

        let now = Self.currentMonth()
        if now != month {
            month = now
            looks = [:]
            updateWeather()
        }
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
        for (index, duck) in world.ducks.enumerated() {
            unused.remove(duck.id)
            let panel = panels[duck.id] ?? addPanel(SpritePanel(duck: duck.id, model: self), id: duck.id)
            let effect: CGImage? =
                switch duck.pose {
                case .happy: SpriteImages.heart
                case .sleep: SpriteImages.snore
                default: nil
                }
            panel.show(
                look(index, duck.pose), pixel: SpriteImages.crisp((duck.kind == .mama ? 3 : 2.5) * size),
                feet: CGPoint(x: duck.body.x, y: duck.body.y), mirrored: duck.facesLeft, effect: effect)
        }
        for id in unused { panels.removeValue(forKey: id)?.close() }
    }

    private func addPanel(_ panel: SpritePanel, id: Int) -> SpritePanel {
        panel.collectionBehavior = .everywhere(overFullScreen: !hideInFullScreen)
        panels[id] = panel
        return panel
    }

    // MARK: For the context menu

    func title(_ id: Int) -> String { id == world.ducks.first?.id ? mamaName : "Küken" }
    func dress(_ id: Int) {
        dressed = world.ducks.firstIndex { $0.id == id } ?? 0
        wardrobeRequests += 1
        openWardrobe()
    }
    func stays(_ id: Int) -> Bool { world.ducks.first { $0.id == id }?.stays ?? false }
}
