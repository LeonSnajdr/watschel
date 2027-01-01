import AppKit
import WatschelCore

/// Snow or confetti that flies up once and falls down again. Core Animation does the work, then the panel is gone.
@MainActor
enum BurstPanel {
    static func snow(at point: CGPoint, amount: Int) {
        burst(SpriteImages.particles(.season(.winter)), at: point, amount: amount, reach: 45, seconds: 0.8)
    }

    static func confetti(_ occasion: Occasion, at point: CGPoint) {
        burst(SpriteImages.particles(.occasion(occasion)), at: point, amount: 60, reach: 170, seconds: 2.2)
    }

    private static func burst(_ images: [CGImage], at point: CGPoint, amount: Int, reach: CGFloat, seconds: Double) {
        guard !images.isEmpty, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let panel = NSPanel(
            contentRect: CGRect(x: point.x - reach, y: point.y - reach, width: 2 * reach, height: 2 * reach),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.makeTransparent()
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(NSWindow.Level.floating.rawValue + 1)
        panel.collectionBehavior = .everywhere(overFullScreen: false)
        let root = CALayer()
        let view = NSView()
        view.layer = root
        view.wantsLayer = true
        panel.contentView = view

        CATransaction.begin()
        CATransaction.setCompletionBlock { MainActor.assumeIsolated { panel.close() } }
        for i in 0..<amount {
            let image = images[i % images.count]
            let particle = CALayer()
            particle.contents = image
            particle.magnificationFilter = .nearest
            particle.bounds.size = CGSize(width: image.width * 3, height: image.height * 3)
            particle.opacity = 0
            root.addSublayer(particle)

            let side = CGFloat.random(in: -0.95...0.95) * reach
            let top = reach * .random(in: 0.3...0.9)
            let bottom = -reach * .random(in: 0.3...0.9)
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
        panel.orderFrontRegardless()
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
}
