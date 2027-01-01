import AppKit

/// A tiny transparent window that shows one duck or one piece of bread.
final class SpritePanel: NSPanel {
    private let sprite = CALayer()
    private let effect = CALayer()
    private var shown: (image: CGImage, pixel: CGFloat, mirrored: Bool, effect: CGImage?)?

    /// Without a duck the mouse goes straight through.
    init(duck: Int? = nil, model: AppModel? = nil) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none

        let view: NSView
        if let duck, let model {
            view = DuckView(duck: duck, model: model)
        } else {
            view = NSView()
            ignoresMouseEvents = true
        }
        let root = CALayer()
        view.layer = root
        view.wantsLayer = true
        contentView = view
        for layer in [sprite, effect] {
            layer.magnificationFilter = .nearest
            root.addSublayer(layer)
        }
    }

    /// - Parameters:
    ///   - pixel: size of one sprite pixel in points.
    ///   - feet: bottom centre of the sprite on screen.
    func show(_ image: CGImage, pixel: CGFloat, feet: CGPoint, mirrored: Bool = false, effect effectImage: CGImage? = nil)
    {
        let size = CGSize(width: CGFloat(image.width) * pixel, height: CGFloat(image.height) * pixel)
        let effectSize = effectImage.map { CGSize(width: CGFloat($0.width) * 2, height: CGFloat($0.height) * 2) } ?? .zero

        if let shown, shown.image === image, shown.pixel == pixel, shown.mirrored == mirrored, shown.effect === effectImage {
            // Same picture, at most the place changed.
        } else {
            shown = (image, pixel, mirrored, effectImage)
            draw(image, size: size, mirrored: mirrored, effect: effectImage, effectSize: effectSize)
        }

        let height = size.height + (effectImage == nil ? 0 : effectSize.height + 2)
        let frame = CGRect(x: (feet.x - size.width / 2).rounded(), y: feet.y.rounded(), width: size.width.rounded(.up), height: height.rounded(.up))
        if frame != self.frame { setFrame(frame, display: true) }
        if !isVisible { orderFrontRegardless() }
    }

    private func draw(_ image: CGImage, size: CGSize, mirrored: Bool, effect effectImage: CGImage?, effectSize: CGSize) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sprite.contents = image
        sprite.setAffineTransform(.identity)
        sprite.frame = CGRect(origin: .zero, size: size)
        sprite.setAffineTransform(CGAffineTransform(scaleX: mirrored ? -1 : 1, y: 1))
        effect.contents = effectImage
        effect.frame = CGRect(
            x: mirrored ? 0 : size.width - effectSize.width, y: size.height + 2,
            width: effectSize.width, height: effectSize.height)
        CATransaction.commit()
    }
}

/// Petting, carrying and the context menu.
private final class DuckView: NSView {
    private let duck: Int
    private unowned let model: AppModel
    /// Mouse position relative to the feet while the button is down.
    private var grip = CGPoint.zero
    private var carried = false

    init(duck: Int, model: AppModel) {
        self.duck = duck
        self.model = model
        super.init(frame: .zero)
        addTrackingArea(
            NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseEntered(with event: NSEvent) { model.pet(duck, quietly: true) }

    override func mouseDown(with event: NSEvent) {
        // AppKit opens the context menu for control-click.
        if event.modifierFlags.contains(.control) { return super.mouseDown(with: event) }
        guard let window else { return }
        let mouse = NSEvent.mouseLocation
        grip = CGPoint(x: mouse.x - window.frame.midX, y: mouse.y - window.frame.minY)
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
        menu.addItem(.sectionHeader(title: model.title(duck)))
        add("Streicheln", #selector(petDuck), to: menu)
        add("Brot geben", #selector(feedDuck), to: menu)
        add("Schlafen legen", #selector(napDuck), to: menu)
        menu.addItem(.separator())
        add("Hierbleiben", #selector(toggleStay), to: menu).state = model.stays(duck) ? .on : .off
        add("Alle Enten ausblenden", #selector(hideAll), to: menu)
        return menu
    }

    @discardableResult
    private func add(_ title: String, _ action: Selector, to menu: NSMenu) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func petDuck() { model.pet(duck) }
    @objc private func feedDuck() { model.feed(duck) }
    @objc private func napDuck() { model.nap(duck) }
    @objc private func toggleStay() { model.setStays(duck, !model.stays(duck)) }
    @objc private func hideAll() { model.hidden = true }
}
