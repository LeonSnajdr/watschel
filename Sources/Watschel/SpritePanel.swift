import AppKit

/// A tiny transparent window that shows one duck or one piece of bread.
final class SpritePanel: NSPanel {
    /// How the picture is bent. Lengths are in sprite pixels.
    struct Shape: Equatable {
        var squash: CGFloat = 1
        var lean: CGFloat = 0
        var swing: CGFloat = 0
    }

    private struct Look: Equatable {
        let image: CGImage
        let pixel: CGFloat
        let mirrored: Bool
        let shape: Shape
        let room: CGSize
    }

    private let sprite = CALayer()
    private var shown: Look?

    /// - Parameter view: what reacts to the mouse. Without it the mouse goes straight through.
    init(_ view: NSView? = nil) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        makeTransparent()

        // Never set to false: macOS would then also keep clicks beside the duck, where nothing is drawn.
        if view == nil { ignoresMouseEvents = true }
        let view = view ?? NSView()
        let root = CALayer()
        view.layer = root
        view.wantsLayer = true
        contentView = view
        sprite.magnificationFilter = .nearest
        // Everything turns and grows around the feet.
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
        root.addSublayer(sprite)
    }

    /// - Parameters:
    ///   - pixel: size of one sprite pixel in points.
    ///   - feet: bottom centre of the sprite on screen.
    ///   - shape: for somebody who moves. Leaves room around the picture, so that nothing is cut off.
    func show(_ image: CGImage, pixel: CGFloat, feet: CGPoint, mirrored: Bool = false, shape: Shape? = nil) {
        let size = CGSize(width: CGFloat(image.width) * pixel, height: CGFloat(image.height) * pixel)
        let room = shape == nil ? CGSize.zero : CGSize(width: 12 * pixel, height: 9 * pixel)
        let frame = CGSize(width: (size.width + 2 * room.width).rounded(.up), height: (size.height + room.height).rounded(.up))

        let look = Look(image: image, pixel: pixel, mirrored: mirrored, shape: shape ?? Shape(), room: room)
        if look != shown {
            shown = look
            draw(look, size: size, feet: CGPoint(x: frame.width / 2, y: 0))
        }

        // Only moving is much cheaper than a new size.
        let origin = CGPoint(x: (feet.x - frame.width / 2).rounded(), y: feet.y.rounded())
        if frame != self.frame.size {
            setFrame(CGRect(origin: origin, size: frame), display: true)
        } else if origin != self.frame.origin {
            setFrameOrigin(origin)
        }
        if !isVisible { orderFrontRegardless() }
    }

    private func draw(_ look: Look, size: CGSize, feet: CGPoint) {
        let shape = look.shape
        // Wider when squashed, thinner when stretched.
        let wide = 1 + (1 - shape.squash) * (shape.squash < 1 ? 0.75 : 0.5)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sprite.contents = look.image
        sprite.bounds.size = size
        sprite.position = feet
        // Mirror, squash, then lean.
        sprite.setAffineTransform(
            CGAffineTransform(
                a: look.mirrored ? -wide : wide, b: 0,
                c: (shape.lean - shape.swing) * look.pixel / size.height, d: shape.squash,
                tx: shape.swing * look.pixel, ty: 0))
        CATransaction.commit()
    }
}

/// Something that can only be clicked.
final class ClickView: NSView {
    private let action: () -> Void

    /// - Parameter label: what it is, for VoiceOver.
    init(_ label: String, action: @escaping () -> Void) {
        self.action = action
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { action() }
    override func accessibilityPerformPress() -> Bool {
        action()
        return true
    }
}

/// Petting, carrying and the context menu.
final class DuckView: NSView {
    private let duck: Int
    private unowned let model: AppModel
    /// Mouse position relative to the feet while the button is down.
    private var grip = CGPoint.zero
    private var carried = false

    init(duck: Int, model: AppModel) {
        self.duck = duck
        self.model = model
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        // AppKit opens the context menu for control-click.
        if event.modifierFlags.contains(.control) { return super.mouseDown(with: event) }
        guard let feet = model.feet(duck) else { return }
        let mouse = NSEvent.mouseLocation
        grip = CGPoint(x: mouse.x - feet.x, y: mouse.y - feet.y)
        carried = false
    }

    override func mouseDragged(with event: NSEvent) {
        carried = true
        let mouse = NSEvent.mouseLocation
        model.hold(duck, at: CGPoint(x: mouse.x - grip.x, y: mouse.y - grip.y))
    }

    override func mouseUp(with event: NSEvent) {
        carried ? model.drop(duck) : model.pet(duck)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        let duck = duck
        let model = model
        menu.addItem(.sectionHeader(title: model.title(duck)))
        menu.addRoundButtons([
            RoundAction(title: "Streicheln", symbol: "heart") { model.pet(duck) },
            RoundAction(title: "Füttern", symbol: "fork.knife") { model.feed(duck) },
            RoundAction(title: "Anziehen", symbol: "tshirt") { model.dress(duck) },
        ])
        menu.addItem(.separator())
        menu.addItem(ActionItem("Schlafen legen") { model.nap(duck) })
        menu.addItem(
            ActionItem("Hierbleiben", isOn: model.stays(duck)) { model.setStays(duck, !model.stays(duck)) })
        menu.addItem(sizeItem())
        if model.hasSnow {
            menu.addItem(.separator())
            menu.addItem(ActionItem("Schneeball werfen") { model.throwSnowball(duck) })
            if model.canBuildSnowman { menu.addItem(ActionItem("Schneemann bauen") { model.buildSnowman() }) }
        }
        menu.addItem(.separator())
        menu.addItem(ActionItem("Alle Enten ausblenden") { model.hidden = true })
        return menu
    }

    /// For the whole family, like the slider in the settings.
    private func sizeItem() -> NSMenuItem {
        let model = model
        let item = NSMenuItem(title: "Größe aller Enten", action: nil, keyEquivalent: "")
        let sizes = NSMenu()
        for (title, size) in [("Winzig", 0.5), ("Klein", 0.7), ("Normal", 1), ("Groß", 1.5), ("Riesig", 2)] {
            sizes.addItem(ActionItem(title, isOn: abs(model.size - size) < 0.05) { model.size = size })
        }
        item.submenu = sizes
        return item
    }
}
