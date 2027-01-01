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
    /// Whether anything falls from the sky, on the desktop and in the wardrobe.
    private(set) var showsWeather = false
    var hidden = false { didSet { hidden ? stop() : start() } }
    private(set) var welcomed: Bool
    private(set) var loginStatus = SMAppService.mainApp.status
    /// Mirrors the world, which wakes up by itself when there is bread.
    private(set) var sleeping = false

    // MARK: Clothes

    nonisolated static let maxChicks = 5
    /// Mama first, then the chicks. Also keeps the clothes of chicks that are not there right now.
    private(set) var outfits: [Outfit] {
        didSet {
            looks = looks.filter { outfits[$0.key.index] == oldValue[$0.key.index] }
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
    static let maxFavoriteColors = 24
    /// For painting.
    private(set) var favoriteColors: [Int] { didSet { defaults.set(favoriteColors, forKey: "favoriteColors") } }
    /// The piece being painted right now.
    var draft: Draft? {
        didSet {
            if draft?.cells != oldValue?.cells { defaults.set(try? JSONEncoder().encode(draft), forKey: "draft") }
        }
    }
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
    @ObservationIgnored private var lastClock: TimeInterval = 0
    @ObservationIgnored private var displayIsOn = true
    /// False while somebody else uses the Mac.
    @ObservationIgnored private var sessionIsActive = true
    @ObservationIgnored private var edges: [Platform] = []
    @ObservationIgnored private var edgeSource: EdgeSource?
    @ObservationIgnored private var windows: [WindowInfo] = []
    /// Screens where nothing of ours is shown right now.
    @ObservationIgnored private var coveredScreens: [CGRect] = []
    @ObservationIgnored private var lastWindowRead: TimeInterval = 0
    @ObservationIgnored private var lastWindowChange: TimeInterval = 0
    @ObservationIgnored private var phase: DayPhase?
    @ObservationIgnored private var looks: [Look: CGImage] = [:]
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []
    @ObservationIgnored private let weatherPanels = WeatherPanels()

    /// Everything the edges depend on.
    private struct EdgeSource: Equatable {
        let windows: [WindowInfo]
        let screens: [CGRect]
        let size: Double
    }

    private struct Look: Hashable {
        let index: Int
        let pose: Pose
    }

    init() {
        defaults.register(defaults: [
            "mamaName": "Mama", "chicks": 3, "size": 1.0, "quacks": true, "volume": 0.3,
            "onlyQuackOnClick": true, "sleepAtNight": true, "hideInFullScreen": true, "weather": 1.0,
            "favoriteColors": [
                0xFFF8EC, 0xB9BEB4, 0x2F2B33, 0x9A6234, 0xF3D3B0, 0xD8434E, 0xE8853A, 0xF4CF58,
                0x46833C, 0x63A557, 0x2F8F8B, 0x3D78B8, 0x8FB7F0, 0x9B6FC4, 0xF48FB1, 0xF9C6D7,
            ],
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
        favoriteColors = Array((defaults.array(forKey: "favoriteColors") as? [Int] ?? []).prefix(Self.maxFavoriteColors))
        let unfinished = defaults.data(forKey: "draft").flatMap { try? JSONDecoder().decode(Draft?.self, from: $0) }
        draft = unfinished?.isValid == true ? unfinished : nil
        let saved: [Outfit?] = Self.load("outfits")
        outfits = (0...Self.maxChicks).map { saved.indices.contains($0) ? saved[$0] ?? Outfit() : Outfit() }
        world.scale = size
        observe()
    }

    private func observe() {
        let workspace = NSWorkspace.shared.notificationCenter
        func on(_ name: Notification.Name, in center: NotificationCenter, _ react: @escaping @MainActor (AppModel) -> Void) {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { if let self { react(self) } }
                })
        }
        on(NSApplication.didChangeScreenParametersNotification, in: .default) { $0.updateWeather() }
        on(.NSProcessInfoPowerStateDidChange, in: .default) { $0.updateWeather() }
        on(NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, in: workspace) { $0.updateWeather() }
        // Ducks that come into view again do not wait for the next slow tick.
        on(NSWindow.didChangeOcclusionStateNotification, in: .default) { $0.hurry() }
        on(NSWorkspace.activeSpaceDidChangeNotification, in: workspace) { $0.hurry() }
        on(NSWorkspace.screensDidSleepNotification, in: workspace) { $0.watch(display: false) }
        on(NSWorkspace.screensDidWakeNotification, in: workspace) { $0.watch(display: true) }
        on(NSWorkspace.sessionDidResignActiveNotification, in: workspace) { $0.watch(session: false) }
        on(NSWorkspace.sessionDidBecomeActiveNotification, in: workspace) { $0.watch(session: true) }
    }

    /// Nothing runs while nobody can see it.
    private func watch(display: Bool? = nil, session: Bool? = nil) {
        displayIsOn = display ?? displayIsOn
        sessionIsActive = session ?? sessionIsActive
        displayIsOn && sessionIsActive ? start() : stop()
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
    func hold(_ id: Int, at feet: CGPoint) {
        world.hold(id, x: feet.x, y: feet.y)
        hurry()
    }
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

    func wear(_ choice: Outfit.Choice, _ slot: Piece.Slot, duck index: Int) {
        // Mixing a colour often ends up at the same one.
        if outfits[index][slot] != choice { outfits[index][slot] = choice }
    }

    /// Adds the colour, or removes it if it is already there.
    func toggleFavorite(_ color: Int) {
        if let known = favoriteColors.firstIndex(of: color) {
            favoriteColors.remove(at: known)
        } else if favoriteColors.count < Self.maxFavoriteColors {
            favoriteColors.append(color)
        }
    }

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
        showsWeather =
            weather > 0 && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            && !ProcessInfo.processInfo.isLowPowerModeEnabled
        guard showsWeather, timer != nil else { return weatherPanels.hide() }
        weatherPanels.show(Season(month: month), amount: weather, overFullScreen: !hideInFullScreen)
    }

    // MARK: Loop

    func start() {
        guard timer == nil, welcomed, !hidden, displayIsOn, sessionIsActive else { return }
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
        setPace(1.0 / 30)
        updateWeather()
    }

    /// 30 times a second while something moves, otherwise only often enough to notice that a window moves, and hardly
    /// ever while all ducks are covered, for example by a full-screen film.
    private func updatePace(_ now: TimeInterval) {
        if !isVisible {
            setPace(1)
        } else {
            setPace(world.isCalm && now - lastWindowChange >= 0.5 ? 1.0 / 10 : 1.0 / 30)
        }
    }

    private var isVisible: Bool { panels.values.contains { $0.occlusionState.contains(.visible) } }

    private func hurry() {
        if timer != nil { setPace(1.0 / 30) }
    }

    private func setPace(_ interval: TimeInterval) {
        guard timer?.timeInterval != interval else { return }
        timer?.invalidate()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = interval / 10
        // .common keeps ducks moving while a menu is open or a duck is dragged.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        removePanels()
        updateWeather()
    }

    private func removePanels() {
        // A carried duck would never hear that the mouse was released.
        for duck in world.ducks { world.drop(duck.id) }
        panels.values.forEach { $0.close() }
        panels = [:]
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastClock >= 1 {
            lastClock = now
            updateNight()
        }
        readWindows(now)

        let source = EdgeSource(windows: windows, screens: NSScreen.screens.map(\.visibleFrame), size: size)
        if source != edgeSource {
            edgeSource = source
            edges = platforms(
                windows: source.windows, screens: source.screens,
                headroom: 66 * size, minWidth: 90 * size, inset: 24 * size)
        }
        for event in world.tick(now - lastTick, platforms: edges) { play(event) }
        lastTick = now
        if sleeping != world.sleeping { sleeping = world.sleeping }
        show()
        updatePace(now)
    }

    /// Reading the window list is the expensive part: 10 times a second, every frame only while a window moves.
    private func readWindows(_ now: TimeInterval) {
        guard now - lastWindowChange < 0.5 || now - lastWindowRead >= 0.09 else { return }
        lastWindowRead = now
        let current = WindowList.current()
        if current.windows != windows { lastWindowChange = now }
        windows = current.windows
        coveredScreens = hideInFullScreen ? current.fullScreens : []
        weatherPanels.hide(on: coveredScreens)
    }

    /// Only acts when night starts or ends, so the sleep button can override it.
    private func updateNight() {
        let current = sleepAtNight ? DayPhase(.now) : nil
        if current != phase { world.sleeping = current?.isNight ?? false }
        phase = current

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
            if onlyQuackOnClick || !isVisible { return }
        }
        sounds.play(event, volume: Float(volume))
    }

    private func show() {
        var unused = Set(panels.keys)
        for bread in world.bread {
            unused.remove(bread.id)
            let panel = panels[bread.id] ?? addPanel(SpritePanel(), id: bread.id)
            let feet = CGPoint(x: bread.body.x, y: bread.body.y)
            if isCovered(feet) { panel.orderOut(nil); continue }
            panel.show(SpriteImages.bread, pixel: SpriteImages.crisp(2 * size), feet: feet)
        }
        for (index, duck) in world.ducks.enumerated() {
            unused.remove(duck.id)
            let panel = panels[duck.id] ?? addPanel(SpritePanel(duck: duck.id, model: self), id: duck.id)
            let feet = CGPoint(x: duck.body.x, y: duck.body.y)
            if isCovered(feet) { panel.orderOut(nil); continue }
            let effect: CGImage? =
                switch duck.pose {
                case .happy: SpriteImages.heart
                case .sleep: SpriteImages.snore
                default: nil
                }
            panel.show(
                look(index, duck.pose), pixel: SpriteImages.crisp((duck.kind == .mama ? 3 : 2.5) * size),
                feet: feet, mirrored: duck.facesLeft, effect: effect)
        }
        for id in unused { panels.removeValue(forKey: id)?.close() }
    }

    private func isCovered(_ feet: CGPoint) -> Bool { coveredScreens.contains { $0.contains(feet) } }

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
