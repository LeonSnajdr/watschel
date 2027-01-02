import AppKit
import WatschelCore

/// Snow or confetti that flies up once and falls down again. Core Animation does the work, then the panel is gone.
@MainActor
enum BurstPanel {
    private static var crumbling: [NSPanel] = []

    static func snow(at point: CGPoint, amount: Int, overFullScreen: Bool) {
        burst(SpriteImages.particles(.season(.winter)), at: point, amount: amount, reach: 45, seconds: 0.8, overFullScreen: overFullScreen)
    }

    static func confetti(_ occasion: Occasion, at point: CGPoint, overFullScreen: Bool) {
        burst(
            SpriteImages.particles(.occasion(occasion)), at: point, amount: 60, reach: 170, seconds: 2.2,
            overFullScreen: overFullScreen)
    }

    static func hearts(at point: CGPoint, pixel: CGFloat, overFullScreen: Bool) {
        burst(
            [SpriteImages.heart], at: point, amount: 8, reach: 40 * pixel, seconds: 1.3, pixel: pixel,
            overFullScreen: overFullScreen)
    }

    /// Flies away to both sides, right above the ground.
    static func dust(at point: CGPoint, pixel: CGFloat, overFullScreen: Bool) {
        burst(
            [SpriteImages.dust], at: point, amount: 8, reach: 20 * pixel, seconds: 0.5, pixel: pixel, height: 0.15,
            overFullScreen: overFullScreen)
    }

    /// A wide picture breaks into lumps that fall down.
    static func crumble(_ image: CGImage, pixel: CGFloat, at frame: CGRect, overFullScreen: Bool) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let depth: CGFloat = 240
        let (panel, root) = NSPanel.stage(
            CGRect(x: frame.minX, y: frame.minY - depth, width: frame.width, height: frame.height + depth),
            overFullScreen: overFullScreen)
        // macOS may have moved it.
        let bottom = frame.minY - panel.frame.minY
        crumbling.append(panel)

        CATransaction.begin()
        CATransaction.setCompletionBlock {
            MainActor.assumeIsolated {
                panel.close()
                crumbling.removeAll { $0 === panel }
            }
        }
        var x = 0
        while x < image.width {
            let width = min(.random(in: 2...6) * 2, image.width - x)
            let lump = CALayer()
            lump.contents = image.cropping(to: CGRect(x: x, y: 0, width: width, height: image.height))
            lump.magnificationFilter = .nearest
            lump.frame = CGRect(
                x: CGFloat(x) * pixel, y: bottom, width: CGFloat(width) * pixel, height: CGFloat(image.height) * pixel)
            lump.opacity = 0
            root.addSublayer(lump)
            x += width

            let fall = CABasicAnimation(keyPath: "position.y")
            fall.byValue = -depth * .random(in: 0.55...1)
            fall.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0.1, 0.75, 0.6)
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [1, 1, 0]
            fade.keyTimes = [0, 0.5, 1]
            let group = CAAnimationGroup()
            group.animations = [fall, fade]
            group.duration = .random(in: 0.4...0.65)
            lump.add(group, forKey: nil)
        }
        CATransaction.commit()
    }

    /// The window was only on another space.
    static func stopCrumbling() { crumbling.forEach { $0.orderOut(nil) } }

    /// - Parameter height: how far up and down it goes, compared with the sides.
    private static func burst(
        _ images: [CGImage], at point: CGPoint, amount: Int, reach: CGFloat, seconds: Double, pixel: CGFloat = 3,
        height: CGFloat = 1, overFullScreen: Bool
    ) {
        guard !images.isEmpty, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let (panel, root) = NSPanel.stage(
            CGRect(x: point.x - reach, y: point.y - reach, width: 2 * reach, height: 2 * reach),
            overFullScreen: overFullScreen)

        CATransaction.begin()
        CATransaction.setCompletionBlock { MainActor.assumeIsolated { panel.close() } }
        for i in 0..<amount {
            let image = images[i % images.count]
            let particle = CALayer()
            particle.contents = image
            particle.magnificationFilter = .nearest
            particle.bounds.size = CGSize(width: CGFloat(image.width) * pixel, height: CGFloat(image.height) * pixel)
            particle.opacity = 0
            root.addSublayer(particle)

            let side = CGFloat.random(in: -0.95...0.95) * reach
            let top = reach * height * .random(in: 0.3...0.9)
            let bottom = height < 1 ? 0 : -reach * .random(in: 0.3...0.9)
            let fly = CAKeyframeAnimation(keyPath: "position")
            fly.values = [
                CGPoint(x: reach, y: reach), CGPoint(x: reach + side * 0.5, y: reach + top),
                CGPoint(x: reach + side * 0.85, y: reach + top * 0.5), CGPoint(x: reach + side, y: reach + bottom),
            ]
            fly.keyTimes = [0, 0.25, 0.55, 1]
            fly.calculationMode = .cubic
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [1, 1, 0]
            fade.keyTimes = [0, 0.6, 1]
            let group = CAAnimationGroup()
            group.animations = [fly, fade]
            group.duration = seconds * .random(in: 0.7...1)
            particle.add(group, forKey: nil)
        }
        CATransaction.commit()
    }
}

/// Hearts and dreams that rise slowly. Neighbours share a panel, because stroking makes many of them.
@MainActor
enum RisingPanel {
    private static var open: [(panel: NSPanel, root: CALayer, count: Int)] = []

    /// - Parameters:
    ///   - pixel: size of a pixel of the image in points.
    ///   - speed: points per second.
    static func show(_ image: CGImage, pixel: CGFloat, at point: CGPoint, speed: CGFloat, overFullScreen: Bool) {
        let seconds = Double.random(in: 1.3...1.8)
        let height = speed * seconds * 0.75
        let isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let size = CGSize(width: CGFloat(image.width) * pixel, height: CGFloat(image.height) * pixel)
        let path = CGRect(x: point.x, y: point.y, width: 0, height: height)
            .insetBy(dx: -size.width - 4 * pixel, dy: -size.height)

        let known = open.firstIndex { $0.panel.frame.contains(path) }
        if known == nil {
            let (panel, root) = NSPanel.stage(path.insetBy(dx: -40, dy: -40), overFullScreen: overFullScreen)
            open.append((panel, root, 0))
        }
        // macOS may have moved the new one, for example below the menu bar.
        let index = known ?? open.count - 1
        let (panel, root, _) = open[index]
        open[index].count += 1

        let layer = CALayer()
        layer.contents = image
        layer.magnificationFilter = .nearest
        layer.bounds.size = size
        layer.opacity = 0
        let start = CGPoint(x: point.x - panel.frame.minX, y: point.y - panel.frame.minY)
        layer.position = start
        root.addSublayer(layer)

        CATransaction.begin()
        CATransaction.setCompletionBlock {
            MainActor.assumeIsolated {
                layer.removeFromSuperlayer()
                guard let index = open.firstIndex(where: { $0.panel === panel }) else { return }
                open[index].count -= 1
                if open[index].count == 0 { open.remove(at: index).panel.close() }
            }
        }
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 1, 0]
        fade.keyTimes = [0, 0.08, 0.65, 1]
        let group = CAAnimationGroup()
        group.animations = [fade]
        if !isStill {
            let side = CGFloat.random(in: -1...1) * 4 * pixel
            let rise = CAKeyframeAnimation(keyPath: "position")
            rise.values = [(0, 0), (side, 0.4), (-side / 2, 0.75), (side / 2, 1)].map { x, y in
                CGPoint(x: start.x + x, y: start.y + y * height)
            }
            rise.calculationMode = .cubic
            let pop = CAKeyframeAnimation(keyPath: "transform.scale")
            pop.values = [0, 1.25, 1, 1]
            pop.keyTimes = [0, 0.1, 0.18, 1]
            group.animations! += [rise, pop]
        }
        group.duration = seconds
        group.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 60, preferred: 30)
        layer.add(group, forKey: nil)
        CATransaction.commit()
    }
}

extension NSPanel {
    /// Nothing but its content can be seen.
    func makeTransparent() {
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }
    /// Above the ducks, for things the mouse does not notice.
    static func stage(_ frame: CGRect, overFullScreen: Bool) -> (NSPanel, CALayer) {
        let panel = NSPanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.makeTransparent()
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(NSWindow.Level.floating.rawValue + 1)
        panel.collectionBehavior = .everywhere(overFullScreen: overFullScreen)
        let root = CALayer()
        let view = NSView()
        view.layer = root
        view.wantsLayer = true
        panel.contentView = view
        panel.orderFrontRegardless()
        return (panel, root)
    }
}
