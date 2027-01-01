import AppKit
import WatschelCore

/// Draws the snow on windows, and lets the mouse take some of it.
@MainActor
final class SnowLayer {
    @MainActor
    private struct Strip {
        let panel = SpritePanel()
        let grip: GripPanel
        var steps: [Int] = []
        var image = SpriteImages.snow([0])
    }

    private struct Drawn: Equatable {
        let version: Int
        let edges: [Platform]
        /// The column below the mouse, on its edge.
        let bump: CGPoint?
    }

    private var strips: [Strip] = []
    private var drawn: Drawn?
    /// The mouse button went down there. Its panel only hears that it goes up again as long as it is not closed.
    private var pressed: [GripPanel] = []
    private unowned let model: AppModel

    init(model: AppModel) { self.model = model }

    /// - Parameters:
    ///   - edges: what can be seen of the windows, `inset` shorter at both ends.
    ///   - mouse: where the snow rises a little to meet it.
    func show(_ snow: Snow, edges: [Platform], inset: CGFloat, mouse: CGPoint?) {
        closePressed()
        let bump = mouse.flatMap { mouse in
            edges.first { abs(mouse.y - $0.y) < 20 && mouse.x > $0.minX - inset && mouse.x < $0.maxX + inset }
                .map { CGPoint(x: (mouse.x / Snow.column).rounded() * Snow.column, y: $0.y) }
        }
        let now = Drawn(version: snow.version, edges: edges, bump: bump)
        guard drawn != now else { return }
        drawn = now

        var used = 0
        for edge in edges {
            var (x, steps) = snow.profile(edge.id, from: edge.minX - inset, to: edge.maxX + inset)
            guard steps.contains(where: { $0 > 0 }) else { continue }
            if let bump, bump.y == edge.y {
                // Only what can be picked up.
                for i in steps.indices where steps[i] > 2 {
                    let distance = abs(x + (CGFloat(i) + 0.5) * Snow.column - bump.x)
                    steps[i] += Int((3 * max(0, 1 - distance / 10)).rounded())
                }
            }
            if used == strips.count { strips.append(addStrip()) }
            if strips[used].steps != steps {
                strips[used].steps = steps
                strips[used].image = SpriteImages.snow(steps)
            }
            let width = CGFloat(steps.count) * Snow.column
            strips[used].panel.show(
                strips[used].image, pixel: Snow.step, feet: CGPoint(x: x + width / 2, y: edge.y - 2 * Snow.step))
            strips[used].grip.show(steps, at: CGPoint(x: x, y: edge.y))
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
    func show(_ steps: [Int], at place: CGPoint) {
        let height = CGFloat(steps.max() ?? 0) * Snow.step - Self.bottom
        guard height > 0 else { return orderOut(nil) }
        let frame = CGRect(
            x: place.x, y: place.y + Self.bottom, width: CGFloat(steps.count) * Snow.column, height: height)
        if frame != self.frame { setFrame(frame, display: true) }
        if steps != self.steps {
            self.steps = steps
            cover(steps)
        }
        if !isVisible { orderFrontRegardless() }
    }

    private func cover(_ steps: [Int]) {
        guard let root = view.layer else { return }
        // Not a bit higher than the snow.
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
            let layer = CALayer()
            // Cannot be seen, but is enough for macOS to notice clicks.
            layer.backgroundColor = CGColor(gray: 1, alpha: 0.01)
            root.addSublayer(layer)
        }
        for (piece, layer) in zip(pieces, root.sublayers ?? []) {
            layer.frame = CGRect(
                x: CGFloat(piece.first) * Snow.column, y: 0, width: CGFloat(piece.count) * Snow.column,
                height: CGFloat(piece.step) * Snow.step - Self.bottom)
        }
        CATransaction.commit()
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
        isPressed = true
        model.grab(ball, event.timestamp)
    }
    override func mouseDragged(with event: NSEvent) { model.drag(event.timestamp) }
    override func mouseUp(with event: NSEvent) {
        isPressed = false
        model.letGo(event.timestamp)
    }
    override func accessibilityPerformPress() -> Bool {
        if let ball { model.clickBall(ball) }
        return ball != nil
    }
}
