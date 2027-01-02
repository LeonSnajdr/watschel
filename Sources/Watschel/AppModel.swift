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
    nonisolated static let sizes = 0.5...2.0
    var size: Double {
        didSet {
            defaults.set(size, forKey: "size")
            world.scale = size
        }
    }
    var quacks: Bool { didSet { defaults.set(quacks, forKey: "quacks") } }
    var volume: Double { didSet { defaults.set(volume, forKey: "volume") } }
    var onlyQuackOnClick: Bool { didSet { defaults.set(onlyQuackOnClick, forKey: "onlyQuackOnClick") } }
    var sleepAtNight: Bool { didSet { defaults.set(sleepAtNight, forKey: "sleepAtNight"); updateCalendar() } }
    /// Yawning and sitting close to mama before the night, nightcaps while it lasts.
    var cuddlesAtNight: Bool { didSet { defaults.set(cuddlesAtNight, forKey: "cuddlesAtNight"); updateCalendar() } }
    var celebrates: Bool { didSet { defaults.set(celebrates, forKey: "celebrates"); updateCalendar() } }
    var specialDays: [SpecialDay] { didSet { save(specialDays, "specialDays"); updateCalendar() } }
    /// Snow stays on windows.
    var snowSettles: Bool { didSet { defaults.set(snowSettles, forKey: "snowSettles") } }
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
    /// Mirrors the world, where ducks also fall asleep and wake up by themselves.
    private(set) var sleeping = false

    // MARK: Clothes

    nonisolated static let maxChicks = 5
    /// Mama first, then the chicks. Also keeps the clothes of chicks that are not there right now.
    private(set) var outfits: [Outfit] {
        didSet {
            tipped = [:]
            looks = looks.filter { outfits[$0.key.index] == oldValue[$0.key.index] }
            save(outfits, "outfits")
        }
    }
    private(set) var painted: [Piece] {
        didSet {
            tipped = [:]
            looks = [:]
            save(painted, "painted")
        }
    }
    private(set) var month: Int
    private(set) var occasion: Occasion?
    static let maxFavoriteColors = 24
    /// For painting.
    private(set) var favoriteColors: [Int] { didSet { defaults.set(favoriteColors, forKey: "favoriteColors") } }
    /// The piece being painted right now.
    var draft: Draft? {
        didSet {
            if draft?.cells != oldValue?.cells || draft?.name != oldValue?.name { defaults.set(try? JSONEncoder().encode(draft), forKey: "draft") }
        }
    }
    /// The duck and the kind of clothes shown in the wardrobe.
    var dressed = 0
    var slot = Piece.Slot.head
    /// Counts up when something outside the wardrobe wants to be shown in it.
    private(set) var wardrobeRequests = 0
    @ObservationIgnored var openWardrobe: () -> Void = {}
    /// For trying things out, until the app quits.
    private(set) var tryout = Tryout()
    @ObservationIgnored var openDeveloper: () -> Void = {}
    @ObservationIgnored var openWelcome: () -> Void = {}

    // MARK: Internals

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var world = World()
    @ObservationIgnored private var panels: [Int: SpritePanel] = [:]
    @ObservationIgnored private let sounds = Sounds()
    @ObservationIgnored private lazy var ticker = Ticker { [weak self] in self?.tick() }
    @ObservationIgnored private var lastTick: TimeInterval = 0
    @ObservationIgnored private var lastClock: TimeInterval = 0
    @ObservationIgnored private var mouse = CGPoint.zero
    /// When the mouse last moved on a duck.
    @ObservationIgnored private var lastStroke: TimeInterval = 0
    /// When the mouse button was last down.
    @ObservationIgnored private var lastPress: TimeInterval = 0
    /// The last picture of every duck on its back, which may sleep there.
    @ObservationIgnored private var tipped: [Int: (tipping: Tipping, look: Look, image: CGImage)] = [:]
    /// When the mouse last moved over snow.
    @ObservationIgnored private var lastSnowTouch: TimeInterval = 0
    /// When a bit of snow last flew up.
    @ObservationIgnored private var lastPuff: TimeInterval = 0
    /// When a flake last was seen landing.
    @ObservationIgnored private var lastFlake: TimeInterval = 0
    @ObservationIgnored private var displayIsOn = true
    /// False while somebody else uses the Mac.
    @ObservationIgnored private var sessionIsActive = true
    @ObservationIgnored private var edges: [Platform] = []
    @ObservationIgnored private var edgeSource: EdgeSource?
    @ObservationIgnored private var windows: [WindowInfo] = []
    @ObservationIgnored private var screens: [ScreenInfo] = AppModel.readScreens()
    /// Screens where nothing of ours is shown right now.
    @ObservationIgnored private var coveredScreens: [CGRect] = []
    @ObservationIgnored private var lastWindowRead: TimeInterval = 0
    @ObservationIgnored private var lastWindowChange: TimeInterval = 0
    /// Until then windows are looked at for every picture, because one may move or close.
    @ObservationIgnored private var watchesUntil: TimeInterval = 0
    @ObservationIgnored private var hasDragged = false
    @ObservationIgnored private var foresight = Foresight()
    /// Windows that just closed. Their snow fell down, unless they are only on another space.
    @ObservationIgnored private var closed: [Int: TimeInterval] = [:]
    @ObservationIgnored private var lastSpaceChange: TimeInterval = 0
    @ObservationIgnored private var mouseMonitors: [Any] = []
    @ObservationIgnored private var lastScreenRead: TimeInterval = 0
    @ObservationIgnored private var looks: [Look: CGImage] = [:]
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []
    @ObservationIgnored private let weatherPanels = WeatherPanels()
    @ObservationIgnored private lazy var snow = SnowLayer(model: self)
    /// Where the mouse was lately while it holds a ball.
    @ObservationIgnored private var trail: [(time: TimeInterval, place: CGPoint)] = []
    @ObservationIgnored private var fireworks: Sky.Fireworks?

    /// Ids of panels that do not belong to anything in the world. Those start at 1.
    private static let garlandID = 0
    private static let seatID = -1

    /// Everything the edges depend on.
    private struct EdgeSource: Equatable {
        let windows: [WindowInfo]
        let screens: [ScreenInfo]
        let size: Double
    }

    private struct Look: Hashable {
        let index: Int
        let pose: Pose
        let snow: Int
        /// Worn instead of the chosen one.
        let hat: Piece?
    }

    init() {
        defaults.register(defaults: [
            "mamaName": "Mama", "chicks": 3, "size": 1.0, "quacks": true, "volume": 0.3,
            "onlyQuackOnClick": true, "sleepAtNight": true, "hideInFullScreen": true, "weather": 1.0,
            "cuddlesAtNight": true, "celebrates": true, "snowSettles": true,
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
        cuddlesAtNight = defaults.bool(forKey: "cuddlesAtNight")
        celebrates = defaults.bool(forKey: "celebrates")
        snowSettles = defaults.bool(forKey: "snowSettles")
        let days: [SpecialDay?] = Self.load("specialDays")
        specialDays = days.compactMap { $0 }.filter(\.isValid)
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
        updateCalendar()
    }

    private func observe() {
        let workspace = NSWorkspace.shared.notificationCenter
        func on(_ name: Notification.Name, in center: NotificationCenter, _ react: @escaping @MainActor (AppModel) -> Void) {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { if let self { react(self) } }
                })
        }
        on(NSApplication.didChangeScreenParametersNotification, in: .default) {
            $0.screens = Self.readScreens()
            $0.updateWeather()
            // The display it was in step with may be gone.
            guard $0.ticker.interval != nil else { return }
            $0.ticker.stop()
            $0.ticker.run(every: 1.0 / 30)
        }
        on(.NSProcessInfoPowerStateDidChange, in: .default) { $0.updateWeather() }
        on(NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, in: workspace) { $0.updateWeather() }
        // Ducks that come into view again do not wait for the next slow tick.
        on(NSWindow.didChangeOcclusionStateNotification, in: .default) { $0.hurry() }
        on(NSWorkspace.activeSpaceDidChangeNotification, in: workspace) {
            $0.letGoOfEverything()
            $0.lastSpaceChange = ProcessInfo.processInfo.systemUptime
            $0.closed = [:]
            BurstPanel.stopCrumbling()
            $0.hurry()
        }
        // The Dock gets wider or narrower.
        on(NSWorkspace.didLaunchApplicationNotification, in: workspace) { $0.lastScreenRead = 0 }
        on(NSWorkspace.didTerminateApplicationNotification, in: workspace) { $0.lastScreenRead = 0 }
        on(NSWorkspace.screensDidSleepNotification, in: workspace) { $0.watch(display: false) }
        on(NSWorkspace.screensDidWakeNotification, in: workspace) { $0.watch(display: true) }
        on(NSWorkspace.sessionDidResignActiveNotification, in: workspace) { $0.watch(session: false) }
        on(NSWorkspace.sessionDidBecomeActiveNotification, in: workspace) { $0.watch(session: true) }
    }

    private func watchMouse() {
        // Windows move and close with the mouse. Nothing but that it was used is noticed, so no permission is needed.
        let buttons: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        mouseMonitors = [
            NSEvent.addGlobalMonitorForEvents(matching: buttons) { [weak self] event in
                MainActor.assumeIsolated { self?.mouseWasUsed(event.type) }
            },
            NSEvent.addLocalMonitorForEvents(matching: buttons) { [weak self] event in
                MainActor.assumeIsolated { self?.mouseWasUsed(event.type) }
                return event
            },
        ].compactMap { $0 }
    }

    private func mouseWasUsed(_ type: NSEvent.EventType) {
        if type == .leftMouseDragged {
            // Once is enough: if a window moves now, that keeps it going.
            guard !hasDragged else { return }
        }
        hasDragged = type == .leftMouseDragged
        guard ticker.interval != nil, isVisible else { return }
        watchesUntil = ProcessInfo.processInfo.systemUptime + 0.4
        if let interval = ticker.interval, interval > 1.0 / 60 { ticker.run(every: 1.0 / 60) }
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
    func pet(_ id: Int) {
        world.pet(id)
        hurry()
    }
    func press(_ id: Int) -> Bool {
        lastPress = ProcessInfo.processInfo.systemUptime
        defer { hurry() }
        return world.press(id)
    }
    func release(_ id: Int) { world.release(id) }
    func cancelPress() { for duck in world.ducks { world.cancelPress(duck.id) } }
    func nap(_ id: Int) { world.nap(id) }
    func feet(_ id: Int) -> CGPoint? { world.ducks.first { $0.id == id }.map(feet) }
    /// Above the ground while it hops on the spot.
    private func feet(_ duck: Duck) -> CGPoint {
        CGPoint(x: duck.body.x, y: duck.body.y + duck.feel.lift * duck.pixel * size)
    }
    func setStays(_ id: Int, _ stays: Bool) { world.setStays(id, stays) }
    var hasSnow: Bool { world.hasSnow }
    func tidy(_ ball: Int) {
        world.tidy(ball)
        hurry()
    }
    /// The one closest to the mouse, because several can be in reach.
    func ball(near ball: Int) -> Int { world.ball(at: NSEvent.mouseLocation) ?? ball }
    var canBuildSnowman: Bool { world.canBuildSnowman }
    func buildSnowman() {
        world.buildSnowman()
        hurry()
    }
    var holdsBall: Bool { world.holdsBall }
    func canThrow(_ id: Int) -> Bool { world.canThrow(id) }

    /// - Parameter ball: nil takes snow from the window below the mouse.
    func grab(_ ball: Int?, _ time: TimeInterval) {
        let place = NSEvent.mouseLocation
        lastPress = ProcessInfo.processInfo.systemUptime
        guard world.grab(ball.map { world.ball(at: place) ?? $0 }, at: place) else { return }
        trail = [(time, place)]
        hurry()
    }
    func drag(_ time: TimeInterval) {
        guard world.holdsBall else { return }
        let place = NSEvent.mouseLocation
        // Only the last moment counts for throwing.
        trail = trail.filter { time - $0.time < 0.09 } + [(time, place)]
        world.drag(to: place)
        hurry()
    }
    func letGo(_ time: TimeInterval) {
        var speed = CGPoint.zero
        // Who waits before letting go does not throw.
        if let first = trail.first, let last = trail.last, time - last.time < 0.08, last.time - first.time > 0.01 {
            let seconds = last.time - first.time
            speed = CGPoint(x: (last.place.x - first.place.x) / seconds, y: (last.place.y - first.place.y) / seconds)
        }
        world.letGo(speed: speed)
        trail = []
        hurry()
    }
    func clickBall(_ id: Int) {
        world.clickBall(id)
        hurry()
    }

    func throwSnowball(_ id: Int? = nil) {
        world.throwSnowball(id)
        hurry()
    }
    func hold(_ id: Int, at feet: CGPoint) {
        world.hold(id, x: feet.x, y: feet.y)
        hurry()
    }
    func drop(_ id: Int) { world.drop(id) }

    func call() {
        let screen = NSScreen.screens.firstIndex { $0.frame.contains(NSEvent.mouseLocation) } ?? 0
        world.call(toFloor: Platform.floor(screen))
    }

    func toggleSleep() {
        world.sleeping ? world.wake() : world.sleep()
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

    /// With another hat for a special moment.
    func wearing(_ index: Int, hat: Piece?) -> [Piece] {
        let pieces = wearing(index)
        guard let hat else { return pieces }
        return pieces.filter { $0.slot != .head } + [hat]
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
        return (1...12).contains(forced) ? forced : Calendar.gregorian.component(.month, from: Clock.now)
    }

    /// The same image as long as nothing changes, so panels only redraw when they have to.
    private func look(_ index: Int, _ duck: Duck) -> CGImage {
        let isInBed = duck.wearsNightcap && world.isNight && cuddlesAtNight
        let look = Look(
            index: index, pose: duck.pose, snow: duck.snowOnHead, hat: isInBed ? .nightcap : occasion?.hat(for: duck.kind))
        // Hardly ever the same twice, unless it sleeps.
        if let tipping = duck.tipping {
            if let last = tipped[index], last.tipping == tipping, last.look == look { return last.image }
            let image = SpriteImages.tipped(duck.kind, look.pose, tipping, wearing: wearing(index, hat: look.hat))
            tipped[index] = (tipping, look, image)
            return image
        }
        tipped[index] = nil
        if let known = looks[look] { return known }
        let image = SpriteImages.duck(duck.kind, look.pose, wearing: wearing(index, hat: look.hat), snow: look.snow)
        if looks.count >= 300 { looks = [:] }
        looks[look] = image
        return image
    }

    private func updateWeather() {
        world.reducesMotion =
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        showsWeather =
            weather > 0 && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            && !ProcessInfo.processInfo.isLowPowerModeEnabled
        guard showsWeather, ticker.interval != nil else { return weatherPanels.hide() }
        let fall = occasion.map(Sky.Fall.occasion) ?? .season(Season(month: month))
        weatherPanels.show(Sky(fall: fall, fireworks: fireworks), amount: weather, overFullScreen: !hideInFullScreen)
    }

    // MARK: Loop

    func start() {
        guard ticker.interval == nil, welcomed, !hidden, displayIsOn, sessionIsActive else { return }
        if world.ducks.isEmpty {
            world.setChicks(chicks)
            // Let them fall in from the top of the main screen.
            let area = NSScreen.screens.first?.visibleFrame ?? .zero
            for (i, duck) in world.ducks.enumerated() {
                world.put(duck.id, at: CGPoint(x: area.midX - CGFloat(i) * 40, y: area.maxY - 80))
            }
        }
        lastTick = ProcessInfo.processInfo.systemUptime
        ticker.run(every: 1.0 / 30)
        watchMouse()
        updateWeather()
    }

    /// As often as the display can while a window moves, 60 times a second while a duck is touched or swings, 30 while
    /// something moves, otherwise only often enough to notice that a window moves, and hardly ever while everything is
    /// covered, for example by a full-screen film.
    private func updatePace(_ now: TimeInterval) {
        if !isVisible {
            ticker.run(every: 1)
        } else if now - lastWindowChange < 0.3 {
            ticker.run(every: 1.0 / 120)
        } else if now < watchesUntil || world.isLively || now - lastStroke < 0.5
            || !world.heapLook.isEmpty && now - lastSnowTouch < 0.5
        {
            ticker.run(every: 1.0 / 60)
        } else {
            ticker.run(every: world.isCalm && now - max(lastWindowChange, lastSnowTouch) >= 0.5 ? 1.0 / 10 : 1.0 / 30)
        }
    }

    private var isVisible: Bool { ducksAreVisible || snow.isVisible }
    private var ducksAreVisible: Bool { panels.values.contains { $0.occlusionState.contains(.visible) } }

    func hurry() {
        if let interval = ticker.interval, interval > 1.0 / 30 { ticker.run(every: 1.0 / 30) }
    }

    private func stop() {
        ticker.stop()
        mouseMonitors.forEach(NSEvent.removeMonitor)
        mouseMonitors = []
        removePanels()
        updateWeather()
    }

    private func removePanels() {
        letGoOfEverything()
        panels.values.forEach { $0.close() }
        panels = [:]
        snow.hide()
    }

    /// For when nobody would hear that the mouse was released.
    private func letGoOfEverything() {
        for duck in world.ducks { world.drop(duck.id) }
        cancelPress()
        world.letGo()
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        // Usually the event comes first, and only that one knows how fast something was thrown.
        if NSEvent.pressedMouseButtons & 1 == 1 { lastPress = now }
        if now - lastPress > 0.3 { letGoOfEverything() }
        if now - lastClock >= 1 {
            lastClock = now
            updateCalendar()
            // Dock settings can also change without anybody telling.
            if now - lastScreenRead > 20 || screens.map(\.area) != NSScreen.screens.map(\.visibleFrame) {
                lastScreenRead = now
                screens = Self.readScreens()
            }
        }
        readWindows(now)

        let isPulled = NSEvent.pressedMouseButtons & 1 == 1
        let windows = foresight.look(windows, at: now, isPulled: isPulled, ahead: ticker.ahead)
        for id in foresight.warped.keys where world.hasSnow {
            snow.fall(from: id)
            world.forgetSnow(id)
        }
        let source = EdgeSource(windows: windows, screens: screens, size: size)
        if source != edgeSource {
            edgeSource = source
            edges = platforms(
                windows: source.windows, screens: source.screens,
                headroom: 66 * size, minWidth: 90 * size, inset: inset)
        }
        followMouse(now)
        updateSnow()
        world.grounds = world.hasSnow ? windows + openFloors : []
        world.hiddenAreas = coveredScreens
        for event in world.tick(now - lastTick, platforms: edges) { react(to: event) }
        if world.hasSnow {
            snow.show(
                world, edges: edges.filter { !isCovered(CGPoint(x: $0.minX, y: $0.y)) }, slack: foresight.slack,
                showsGrip: tryout.showsGrips)
        } else {
            snow.hide()
        }
        lastTick = now
        if sleeping != world.sleeping { sleeping = world.sleeping }
        show()
        updatePace(now)
    }

    private func updateSnow() {
        // Also without falling flakes, otherwise saving energy would take everything away.
        world.hasSnow = tryout.hasSnow || snowSettles && weather > 0 && Season(month: month) == .winter
        world.snowRate = (tryout.hasSnow ? max(weather, 1) : weather) * tryout.pace
    }

    /// Only the position is read, so no permission is needed.
    private func followMouse(_ now: TimeInterval) {
        let place = NSEvent.mouseLocation
        let way = place.x - mouse.x
        let hasMoved = place != mouse
        mouse = place
        guard NSEvent.pressedMouseButtons == 0, !isCovered(place) else { return world.hover(nil, now - lastTick) }
        // Ducks come first.
        let duck = world.duck(at: place)
        world.hover(duck == nil ? place : nil, now - lastTick)
        // The snow only follows the mouse if somebody looks often enough.
        if hasMoved, duck == nil, world.isNearSnow(place) { lastSnowTouch = now }
        guard way != 0, let duck else { return }
        lastStroke = now
        world.stroke(duck, by: way, in: min(now - lastTick, 0.1))
    }

    private var inset: CGFloat { World.inset(size) }

    /// The floor is the top of the Dock, which is narrower than the screen. Snow beside it would float, so it only lies
    /// there if the Dock is hidden.
    private var openFloors: [WindowInfo] {
        NSScreen.screens.enumerated()
            .filter { $1.visibleFrame.minY == $1.frame.minY }
            .map { index, screen in
                let area = screen.visibleFrame
                return WindowInfo(id: Platform.floor(index), frame: CGRect(x: area.minX, y: area.minY - 1, width: area.width, height: 1))
            }
    }

    private static func readScreens() -> [ScreenInfo] {
        let tiles = dockTiles()
        return NSScreen.screens.map { screen in
            let height = screen.visibleFrame.minY - screen.frame.minY
            guard height > 0 else { return ScreenInfo(area: screen.visibleFrame) }
            let width = min(dockWidth(tiles: tiles, height: height), screen.frame.width)
            return ScreenInfo(
                area: screen.visibleFrame,
                dock: CGRect(x: screen.frame.midX - width / 2, y: screen.frame.minY, width: width, height: height))
        }
    }

    /// What is always there, and what runs besides.
    private static func dockTiles() -> Int {
        func read(_ key: String) -> Any? { CFPreferencesCopyAppValue(key as CFString, "com.apple.dock" as CFString) }
        func apps(_ key: String) -> [String] {
            (read(key) as? [[String: Any]] ?? []).compactMap { ($0["tile-data"] as? [String: Any])?["bundle-identifier"] as? String }
        }
        let kept = read("persistent-apps") as? [Any] ?? []
        let keptApps = apps("persistent-apps")
        let folders = read("persistent-others") as? [Any] ?? []
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
            .compactMap(\.bundleIdentifier)
        let recent = read("show-recents") as? Bool ?? true ? apps("recent-apps") : []
        let others = Set(running + recent).subtracting(keptApps).subtracting(["com.apple.finder"])
        // Finder and the bin.
        return 2 + kept.count + folders.count + others.count
    }

    /// Reading the window list is the expensive part: 10 times a second, more often only while a window may move.
    private func readWindows(_ now: TimeInterval) {
        guard now - lastWindowRead >= (now < watchesUntil || now - lastWindowChange < 0.3 ? 0 : 0.09) else { return }
        lastWindowRead = now
        let current = WindowList.current()
        if current.windows != windows {
            lastWindowChange = now
            snowFalls(from: Set(windows.map(\.id)).subtracting(current.windows.map(\.id)), now)
        }
        for (id, time) in closed where now - time > 1 {
            closed[id] = nil
            if !current.windows.contains(where: { $0.id == id }) { world.forgetSnow(id) }
        }
        windows = current.windows
        coveredScreens = hideInFullScreen ? current.fullScreens : []
        weatherPanels.hide(on: coveredScreens)
    }

    /// Snow does not stay in the air when its window closes. On another space it stays where it is.
    private func snowFalls(from gone: Set<Int>, _ now: TimeInterval) {
        guard world.hasSnow, now - lastSpaceChange > 1 else { return }
        for id in gone {
            closed[id] = now
            snow.fall(from: id)
        }
    }

    private func updateCalendar() {
        let time = Clock.now
        let reason = tryout.occasion ?? (celebrates ? Occasion(at: time, days: specialDays) : nil)
        // Nobody goes to bed before midnight on New Year's Eve.
        let current = sleepAtNight ? DayPhase(time, isLate: reason == .newYear) : nil
        world.isNight = current?.isNight == true
        let mood = Mood(at: time, isNight: current?.isNight == true)
        world.mood = sleepAtNight && cuddlesAtNight && reason != .newYear ? mood : .awake

        // A rocket now and then in the evening, many around midnight.
        let hour = Calendar.current.component(.hour, from: time)
        let minute = Calendar.current.component(.minute, from: time)
        let isMidnight = hour == 23 && minute >= 55 || hour == 0 && minute < 20
        let rockets: Sky.Fireworks? = reason != .newYear || (1..<18).contains(hour) ? nil : isMidnight ? .many : .few
        let now = tryout.month ?? Self.currentMonth()
        guard now != month || reason != occasion || rockets != fireworks else { return }
        month = now
        occasion = reason
        fireworks = rockets
        world.occasion = reason
        tipped = [:]
        looks = [:]
        updateWeather()
    }

    private func react(to event: Event) {
        switch event {
        case .puff(let place, let amount):
            // Small ones come in crowds.
            let now = ProcessInfo.processInfo.systemUptime
            guard !isCovered(place), amount > 5 || now - lastPuff > 0.15 else { return }
            if amount <= 5 { lastPuff = now }
            BurstPanel.snow(at: place, amount: amount, overFullScreen: !hideInFullScreen)
        case .flake(let place):
            let now = ProcessInfo.processInfo.systemUptime
            guard isVisible, !isCovered(place), now - lastFlake > 0.15 else { return }
            lastFlake = now
            weatherPanels.land(at: place)
        case .confetti(let place):
            guard !isCovered(place) else { return }
            BurstPanel.confetti(occasion ?? .birthday, at: place, overFullScreen: !hideInFullScreen)
        case .heart(let place): rise(SpriteImages.heart, at: place, speed: 9)
        case .bigHeart(let place):
            rise(SpriteImages.heart, pixel: 4.5, at: place, speed: 2.4)
            guard !isCovered(place) else { return }
            BurstPanel.hearts(at: place, pixel: 1.4 * size, overFullScreen: !hideInFullScreen)
        case .dust(let place):
            guard !isCovered(place) else { return }
            BurstPanel.dust(at: place, pixel: 2 * size, overFullScreen: !hideInFullScreen)
        case .startled(let place): rise(SpriteImages.exclamation, pixel: 2.4, at: place, speed: 3)
        case .snore(let place): if !ProcessInfo.processInfo.isLowPowerModeEnabled { rise(SpriteImages.snore, at: place, speed: 5) }
        case .quack, .chatter, .munch: play(event)
        }
    }

    private func rise(_ image: CGImage, pixel: CGFloat = 1.6, at place: CGPoint, speed: CGFloat) {
        guard isVisible, !isCovered(place) else { return }
        RisingPanel.show(image, pixel: pixel * size, at: place, speed: speed * 3 * size, overFullScreen: !hideInFullScreen)
    }

    private func play(_ event: Event) {
        guard quacks else { return }
        if case .chatter = event {
            // Ducks nobody can see, for example behind a full-screen film, keep quiet.
            if onlyQuackOnClick || !ducksAreVisible { return }
        }
        sounds.play(event, volume: Float(volume))
    }

    private func show() {
        var unused = Set(panels.keys)
        /// - Parameter pixel: size of a sprite pixel for ducks of normal size.
        func show(
            _ id: Int, _ image: CGImage, pixel: CGFloat = 3, at feet: CGPoint, mirrored: Bool = false,
            shape: SpritePanel.Shape? = nil, view: () -> NSView? = { nil }
        ) {
            unused.remove(id)
            let panel = panels[id] ?? addPanel(SpritePanel(view()), id: id)
            if isCovered(feet) { return panel.orderOut(nil) }
            panel.show(image, pixel: SpriteImages.crisp(pixel * size), feet: feet, mirrored: mirrored, shape: shape)
        }

        let breathes = !world.reducesMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
        for bread in world.bread { show(bread.id, SpriteImages.bread, pixel: 2, at: bread.body.feet) }
        for (index, duck) in world.ducks.enumerated() {
            let shape = SpritePanel.Shape(
                squash: duck.feel.squash + (breathes ? duck.breath : 0), lean: duck.feel.lean, swing: duck.feel.swing,
                stars: duck.stars, head: Sprites.headOffset(duck.kind))
            show(
                duck.id, look(index, duck), pixel: duck.pixel, at: feet(duck), mirrored: duck.facesLeft, shape: shape
            ) { DuckView(duck: duck.id, model: self) }
        }
        if let treat = world.treat {
            show(treat.id, SpriteImages.treat(treat), at: treat.body.feet) {
                ClickView(treat.occasion == .anniversary ? "Blumenstrauß" : "Torte, Kerze auspusten") { [weak self] in
                    self?.world.celebrate()
                    self?.hurry()
                }
            }
            showGarland(beside: treat) { show(Self.garlandID, $0, at: $1) }
            // Behind the ducks.
            panels[Self.garlandID]?.level = NSWindow.Level(NSWindow.Level.floating.rawValue - 1)
        }
        if let snowman = world.snowman {
            for ball in snowman.balls {
                let feet = CGPoint(x: snowman.body.x + ball.offset, y: snowman.body.y + ball.lift)
                let radius = CGFloat(ball.radius)
                let look = BallLook(radius: radius, turn: ball.offset / (radius * 3 * size))
                show(ball.id, SpriteImages.ball(look), at: feet)
            }
        }
        for ball in world.balls {
            let look = world.look(ball)
            let image = ball.id == world.hoveredBall ? SpriteImages.ringed(look) : SpriteImages.ball(look)
            let shape = SpritePanel.Shape(
                squash: ball.squash, reach: RolledBall.room, showsReach: tryout.showsGrips)
            show(ball.id, image, at: world.feet(ball), shape: shape) {
                GrabView("Schneekugel", ball: ball.id, model: self)
            }
            // Ducks come first, and the one in the hand is in front of everything.
            let level = NSWindow.Level(NSWindow.Level.floating.rawValue + (world.isHeld(ball) ? 1 : -1))
            if panels[ball.id]?.level != level { panels[ball.id]?.level = level }
        }
        if let seat = world.seat {
            show(Self.seatID, SpriteImages.outline(seat.look), at: seat.place)
            panels[Self.seatID]?.alphaValue = 0.7
        }
        for ball in world.snowballs { show(ball.id, SpriteImages.ball(BallLook(radius: 1)), at: ball.place) }
        for id in unused { panels.removeValue(forKey: id)?.close() }
    }

    /// Stands on the window of the cake, so that it covers no tabs or titles.
    private func showGarland(beside treat: Treat, show: (CGImage, CGPoint) -> Void) {
        guard treat.occasion != .anniversary,
            let edge = edges.first(where: { $0.id == treat.body.platformID && $0.contains(treat.body.x) }), edge.id > 0
        else { return }
        let pixel = SpriteImages.crisp(3 * size)
        let count = Int((edge.width - 2 * pixel) / (7 * pixel))
        guard count > 0 else { return }
        show(SpriteImages.garland(count), CGPoint(x: (edge.minX + edge.maxX) / 2, y: edge.y))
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

// MARK: - Trying things out

/// What the developer window pretends. The real settings stay as they are.
struct Tryout {
    var month: Int?
    /// The inner nil is an ordinary day.
    var occasion: Occasion??
    /// Snow in every season.
    var hasSnow = false
    var pace: CGFloat = 1
    var showsGrips = false
    /// The clock cannot be observed.
    var timeChanges = 0
}

extension AppModel {
    func setSnow(_ share: CGFloat) {
        letItSnow()
        world.fillSnow(share)
        hurry()
    }

    func setSnowPace(_ pace: CGFloat) {
        tryout.pace = pace
        if pace > 1 { letItSnow() }
    }

    func addBall() {
        letItSnow()
        world.addBall()
        hurry()
    }

    func addSnowman() {
        letItSnow()
        world.addSnowman()
        hurry()
    }

    func letADuckThrow() {
        letItSnow()
        throwSnowball()
    }

    private func letItSnow() {
        tryout.hasSnow = true
        updateSnow()
        world.grounds = windows + openFloors
    }

    func toggleGrips() { tryout.showsGrips.toggle() }

    func setMonth(_ month: Int) {
        tryout.month = month
        tryout.hasSnow = false
        updateCalendar()
    }

    func setOccasion(_ occasion: Occasion?) {
        tryout.occasion = .some(occasion)
        // Only then there are many rockets.
        if occasion == .newYear { Clock.turn(to: 23 * 60 + 55) }
        updateCalendar()
        switch occasion {
        case .birthday: show(.confetti)
        case .anniversary: show(.hearts)
        case .newYear: show(.fireworks)
        case nil: break
        }
    }

    /// - Parameter minutes: since midnight.
    func setTime(_ minutes: Int) {
        Clock.turn(to: minutes)
        tryout.timeChanges += 1
        updateCalendar()
        hurry()
    }

    func perform(_ act: Act, chicks: Bool?) {
        world.perform(act, chicks: chicks)
        hurry()
    }

    enum Effect { case hearts, confetti, fireworks, puff }

    func show(_ effect: Effect) {
        guard let mama = world.ducks.first else { return }
        let place = CGPoint(x: mama.body.x, y: mama.body.y + 60 * size)
        switch effect {
        case .hearts: react(to: .bigHeart(place))
        case .confetti: react(to: .confetti(place))
        case .puff: react(to: .puff(place, amount: 30))
        case .fireworks: weatherPanels.launchRockets()
        }
    }

    func endTryout() {
        tryout = Tryout()
        Clock.reset()
        // Takes everything away that was made of it.
        world.hasSnow = false
        snow.hide()
        updateSnow()
        updateCalendar()
        if !world.isNight { world.wake() }
        hurry()
    }
}
