import AppKit
import WatschelCore

/// Draws the snow on windows, and lets the mouse take some of it.
@MainActor
final class SnowLayer {
    @MainActor
    private struct Strip {
        let panel = SpritePanel()
        let grip: GripPanel
        /// The window it lies on.
        var id = 0
        var look = SnowStrip.none
        var image = SpriteImages.snow(.none)
    }

    private struct Drawn: Equatable {
        let version: Int
        let edges: [Platform]
        let heap: [Int]
        let showsGrip: Bool
    }

    private var strips: [Strip] = []
    private var drawn: Drawn?
    private var falling: [NSPanel?] = []
    /// The mouse button went down there. Its panel only hears that it goes up again as long as it is not closed.
    private var pressed: [GripPanel] = []
    private unowned let model: AppModel

    init(model: AppModel) { self.model = model }

    /// - Parameters:
    ///   - edges: what can be seen of the windows.
    ///   - showsGrip: where the mouse can pick something up, for trying things out.
    func show(_ world: World, edges: [Platform], showsGrip: Bool) {
        closePressed()
        let now = Drawn(version: world.snow.version, edges: edges, heap: world.heapLook, showsGrip: showsGrip)
        guard drawn != now else { return }
        drawn = now

        var used = 0
        for edge in edges {
            let strip = world.snowStrip(edge)
            guard strip.steps.contains(where: { $0 > 0 }) else { continue }
            if used == strips.count { strips.append(addStrip()) }
            strips[used].id = edge.id
            if !strips[used].look.looksLike(strip) {
                strips[used].look = strip
                strips[used].image = SpriteImages.snow(strip)
            }
            let width = CGFloat(strip.steps.count) * Snow.column
            strips[used].panel.show(
                strips[used].image, pixel: Snow.step, feet: CGPoint(x: strip.x + width / 2, y: edge.y - CGFloat(SnowStrip.maxOverhang) * Snow.step))
            strips[used].grip.show(strip.grip, at: CGPoint(x: strip.x, y: edge.y), isVisible: showsGrip)
            used += 1
        }
        while strips.count > used { close(strips.removeLast()) }
    }

    func hide() {
        closePressed()
        strips.forEach(close)
        strips = []
        drawn = nil
    }

    /// The window is gone.
    func fall(from id: Int) {
        for strip in strips where strip.id == id && strip.panel.isVisible {
            falling.append(
                BurstPanel.crumble(strip.image, pixel: Snow.step, at: strip.panel.frame, overFullScreen: !model.hideInFullScreen))
            strip.panel.orderOut(nil)
            strip.grip.orderOut(nil)
        }
        drawn = nil
        falling.removeAll { $0 == nil || $0?.isVisible == false }
    }

    /// It was only another space.
    func stopFalling() {
        falling.forEach { $0?.orderOut(nil) }
        falling = []
    }

    private func addStrip() -> Strip {
        let strip = Strip(grip: GripPanel(model: model))
        // In front of the feet of the ducks.
        strip.panel.level = NSWindow.Level(NSWindow.Level.floating.rawValue + 1)
        strip.panel.collectionBehavior = .everywhere(overFullScreen: !model.hideInFullScreen)
        return strip
    }

    private func close(_ strip: Strip) {
        strip.panel.close()
        guard strip.grip.isPressed else { return strip.grip.close() }
        strip.grip.orderOut(nil)
        pressed.append(strip.grip)
    }

    private func closePressed() {
        pressed.removeAll { grip in
            guard !grip.isPressed || !model.holdsBall else { return false }
            grip.close()
            return true
        }
    }
}

/// Takes clicks on snow. Starts a bit above the edge, where windows are moved and resized, and lets them through where
/// there is no snow. That only works with a layer for every piece, not with a single picture.
private final class GripPanel: NSPanel {
    private static let bottom = 2 * Snow.step
    private let view: GrabView
    private var steps: [Int] = []
    private var color: CGColor?
    var isPressed: Bool { view.isPressed }

    init(model: AppModel) {
        view = GrabView("Schnee", model: model)
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        makeTransparent()
        // Ducks come first.
        level = NSWindow.Level(NSWindow.Level.floating.rawValue - 2)
        collectionBehavior = .everywhere(overFullScreen: !model.hideInFullScreen)
        view.layer = CALayer()
        view.wantsLayer = true
        contentView = view
    }

    /// - Parameter place: the left end on the edge.
    func show(_ steps: [Int], at place: CGPoint, isVisible showsGrip: Bool) {
        let height = CGFloat(steps.max() ?? 0) * Snow.step - Self.bottom
        guard height > 0 else { return orderOut(nil) }
        let frame = CGRect(
            x: place.x, y: place.y + Self.bottom, width: CGFloat(steps.count) * Snow.column, height: height)
        if frame != self.frame { setFrame(frame, display: true) }
        let color = CGColor.grip(isVisible: showsGrip)
        if steps != self.steps || color != self.color {
            self.steps = steps
            self.color = color
            cover(steps, color)
        }
        if !isVisible { orderFrontRegardless() }
    }

    private func cover(_ steps: [Int], _ color: CGColor) {
        guard let root = view.layer else { return }
        var pieces: [(first: Int, count: Int, step: Int)] = []
        for (i, step) in steps.enumerated() where step > 2 {
            if let last = pieces.last, last.first + last.count == i, last.step == step {
                pieces[pieces.count - 1].count += 1
            } else {
                pieces.append((i, 1, step))
            }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        while (root.sublayers?.count ?? 0) > pieces.count { root.sublayers?.last?.removeFromSuperlayer() }
        while (root.sublayers?.count ?? 0) < pieces.count {
            root.addSublayer(CALayer())
        }
        for (piece, layer) in zip(pieces, root.sublayers ?? []) {
            layer.backgroundColor = color
            layer.frame = CGRect(
                x: CGFloat(piece.first) * Snow.column, y: 0, width: CGFloat(piece.count) * Snow.column,
                height: CGFloat(piece.step) * Snow.step - Self.bottom)
        }
        CATransaction.commit()
    }
}

extension CGColor {
    /// Cannot be seen, but is enough for macOS to notice clicks.
    static func grip(isVisible: Bool) -> CGColor {
        isVisible ? CGColor(red: 0.21, green: 0.72, blue: 0.42, alpha: 0.35) : CGColor(gray: 1, alpha: 0.01)
    }
}

/// Something that can be picked up: a ball, or snow on a window that becomes one.
final class GrabView: NSView {
    private let ball: Int?
    private unowned let model: AppModel
    private(set) var isPressed = false

    /// - Parameters:
    ///   - label: what it is, for VoiceOver.
    ///   - ball: nil for snow.
    init(_ label: String, ball: Int? = nil, model: AppModel) {
        self.ball = ball
        self.model = model
        super.init(frame: .zero)
        guard ball != nil else { return }
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        // AppKit opens the context menu for control-click.
        if ball != nil, event.modifierFlags.contains(.control) { return super.mouseDown(with: event) }
        isPressed = true
        model.grab(ball, event.timestamp)
    }
    override func mouseDragged(with event: NSEvent) { model.drag(event.timestamp) }
    override func mouseUp(with event: NSEvent) {
        isPressed = false
        model.letGo(event.timestamp)
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        guard let ball else { return nil }
        let menu = NSMenu()
        let meant = model.ball(near: ball)
        menu.addItem(ActionItem("Wegräumen") { [model] in model.tidy(meant) })
        return menu
    }
    override func accessibilityPerformPress() -> Bool {
        if let ball { model.clickBall(ball) }
        return ball != nil
    }
}
