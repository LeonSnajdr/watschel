import AppKit
import SwiftUI
import WatschelCore

/// What can be seen in the air.
struct Sky: Equatable {
    enum Fall: Equatable {
        case season(Season)
        case occasion(Occasion)
    }

    var fall: Fall
    var fireworks: Fireworks?

    enum Fireworks { case few, many }
}

/// Snow, petals, leaves, butterflies, confetti and fireworks. Core Animation moves everything, so this costs no work per frame.
final class WeatherView: NSView {
    private let sky: Sky
    private let amount: CGFloat
    private var particles: [CALayer] = []
    /// Butterflies or fireworks.
    private var visitors: Task<Void, Never>?
    /// Slow enough for pixel art and easy on the battery.
    private static let frameRate = CAFrameRateRange(minimum: 10, maximum: 20, preferred: 15)

    /// - Parameter amount: 1 is a little, more is denser.
    init(sky: Sky, amount: CGFloat) {
        self.sky = sky
        self.amount = amount
        super.init(frame: .zero)
        layer = CALayer()
        wantsLayer = true
        layer?.masksToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func setFrameSize(_ size: NSSize) {
        guard size != frame.size else { return }
        super.setFrameSize(size)
        setUpParticles()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        visitors?.cancel()
        visitors = nil
        let fireworks = sky.fireworks
        guard window != nil, fireworks != nil || sky.fall == .season(.spring) || sky.fall == .season(.summer) else { return }
        visitors = Task { [weak self] in
            var pause = 2.0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(pause))
                guard !Task.isCancelled, let self else { return }
                if window?.occlusionState.contains(.visible) == true { fireworks == nil ? flyButterfly() : launchRocket() }
                pause = .random(in: fireworks == .many ? 2...5 : 25...60) / amount
            }
        }
    }

    private func setUpParticles() {
        particles.forEach { $0.removeFromSuperlayer() }
        particles = []
        let images = SpriteImages.particles(sky.fall)
        guard !images.isEmpty, bounds.width > 0, bounds.height > 0 else { return }

        // About 14 on a laptop screen.
        let count = max(Int(amount * bounds.width * bounds.height / 90_000), 8)
        for i in 0..<count {
            let image = images[i % images.count]
            let particle = CALayer()
            particle.contents = image
            particle.magnificationFilter = .nearest
            particle.bounds.size = CGSize(width: image.width * 3, height: image.height * 3)
            particle.position = CGPoint(x: -50, y: -50)

            // Falls straight through the view while swinging from side to side.
            let x = CGFloat.random(in: 0...bounds.width)
            let swing = CGFloat.random(in: 8...26) * (Bool.random() ? 1 : -1)
            let steps = 12
            let fall = CAKeyframeAnimation(keyPath: "position")
            fall.values = (0...steps).map { step in
                let side: CGFloat = step % 2 == 0 ? 1 : -1
                return CGPoint(
                    x: x + side * swing, y: bounds.height + 12 - (bounds.height + 24) * CGFloat(step) / CGFloat(steps))
            }
            fall.calculationMode = .cubic
            fall.duration = Double(bounds.height / .random(in: 16...34)) * (sky.fall == .season(.autumn) ? 0.7 : 1)
            fall.timeOffset = .random(in: 0...fall.duration)
            fall.repeatCount = .infinity
            fall.preferredFrameRateRange = Self.frameRate
            fall.isRemovedOnCompletion = false
            particle.add(fall, forKey: "fall")
            layer?.addSublayer(particle)
            particles.append(particle)
        }
    }

    /// The last bit of the way of a flake that stays there.
    func land(at place: CGPoint) {
        let image = SpriteImages.flakes.randomElement()!
        let flake = CALayer()
        flake.contents = image
        flake.magnificationFilter = .nearest
        flake.bounds.size = CGSize(width: image.width * 3, height: image.height * 3)
        flake.position = place
        flake.opacity = 0
        layer?.addSublayer(flake)

        let way = CGFloat.random(in: 180...240)
        let side = CGFloat.random(in: -22...22)
        let fall = CAKeyframeAnimation(keyPath: "position")
        fall.values = [(1, 1), (0.66, -0.4), (0.33, 0.5), (0, 0)].map { (height: CGFloat, swing: CGFloat) in
            CGPoint(x: place.x + side * swing, y: place.y + way * height)
        }
        fall.calculationMode = .cubic
        let appear = CAKeyframeAnimation(keyPath: "opacity")
        appear.values = [0, 1, 1]
        appear.keyTimes = [0, 0.25, 1]
        let group = CAAnimationGroup()
        group.animations = [fall, appear]
        group.duration = Snow.flight
        group.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 24)
        CATransaction.begin()
        CATransaction.setCompletionBlock { MainActor.assumeIsolated { flake.removeFromSuperlayer() } }
        flake.add(group, forKey: nil)
        CATransaction.commit()
    }

    /// Rises from the ground and bursts into pixels.
    func launchRocket() {
        guard bounds.width > 200, bounds.height > 300 else { return }
        let start = CGPoint(x: .random(in: 100...bounds.width - 100), y: 0)
        let top = CGPoint(x: start.x + .random(in: -40...40), y: bounds.height * .random(in: 0.6...0.88))
        let rise = 0.9
        var sparks: [CALayer] = []
        let now = layer?.convertTime(CACurrentMediaTime(), from: nil) ?? 0

        func spark(_ size: CGFloat, _ color: Int, _ move: CABasicAnimation, _ seconds: Double, after: Double) {
            let spark = CALayer()
            spark.backgroundColor = CGColor(
                red: CGFloat(color >> 16 & 0xFF) / 255, green: CGFloat(color >> 8 & 0xFF) / 255,
                blue: CGFloat(color & 0xFF) / 255, alpha: 1)
            spark.bounds.size = CGSize(width: size, height: size)
            spark.opacity = 0
            layer?.addSublayer(spark)
            sparks.append(spark)
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [1, 1, 0]
            fade.keyTimes = [0, 0.5, 1]
            let group = CAAnimationGroup()
            group.animations = [move, fade]
            group.duration = seconds
            group.beginTime = now + after
            group.timingFunction = CAMediaTimingFunction(name: .easeOut)
            group.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 30, preferred: 30)
            spark.add(group, forKey: nil)
        }
        func move(from: CGPoint, to: CGPoint) -> CABasicAnimation {
            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = from
            move.toValue = to
            return move
        }

        spark(4, 0xFFE9A8, move(from: start, to: top), rise, after: 0)
        let color = SpriteImages.confettiColors.randomElement()!
        let radius = CGFloat.random(in: 60...110)
        for i in 0..<32 {
            let angle = CGFloat(i % 16) * .pi / 8 + (i < 16 ? 0 : .pi / 16)
            let reach = radius * (i < 16 ? 1 : 0.55)
            let end = CGPoint(x: top.x + cos(angle) * reach, y: top.y + sin(angle) * reach - 18)
            spark(4, i % 2 == 0 ? color : 0xFFF3C4, move(from: top, to: end), 1.4, after: rise)
        }
        Task {
            try? await Task.sleep(for: .seconds(rise + 1.6))
            sparks.forEach { $0.removeFromSuperlayer() }
        }
    }

    private func flyButterfly() {
        let size = CGSize(width: 9, height: 12)
        guard bounds.width > 100, let frames = SpriteImages.butterflies.randomElement() else { return }
        let butterfly = CALayer()
        butterfly.contents = frames[0]
        butterfly.magnificationFilter = .nearest
        butterfly.frame = CGRect(origin: CGPoint(x: -50, y: -50), size: size)
        layer?.addSublayer(butterfly)

        let steps = 7
        let fromLeft = Bool.random()
        let path = CAKeyframeAnimation(keyPath: "position")
        path.values = (0...steps).map { step in
            let t = CGFloat(step) / CGFloat(steps) * 1.1 - 0.05
            return CGPoint(x: bounds.width * (fromLeft ? t : 1 - t), y: bounds.height * .random(in: 0.35...0.85))
        }
        path.calculationMode = .cubic
        path.duration = max(bounds.width / 55, 9)
        path.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 30, preferred: 30)

        let wings = CAKeyframeAnimation(keyPath: "contents")
        wings.values = frames
        wings.calculationMode = .discrete
        wings.duration = 0.3
        wings.repeatCount = .infinity

        CATransaction.begin()
        CATransaction.setCompletionBlock { MainActor.assumeIsolated { butterfly.removeFromSuperlayer() } }
        butterfly.add(path, forKey: "path")
        CATransaction.commit()
        butterfly.add(wings, forKey: "wings")
    }
}

/// The same weather inside our own windows.
struct WeatherScene: NSViewRepresentable {
    let season: Season

    func makeNSView(context: Context) -> WeatherView { WeatherView(sky: Sky(fall: .season(season)), amount: 1) }
    func updateNSView(_ view: WeatherView, context: Context) {}
}

/// One click-through window per screen, below the ducks and above everything else.
@MainActor
final class WeatherPanels {
    private var panels: [NSPanel] = []

    func show(_ sky: Sky, amount: CGFloat, overFullScreen: Bool) {
        hide()
        panels = NSScreen.screens.map { screen in
            let panel = NSPanel(
                contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
                defer: false)
            panel.level = NSWindow.Level(NSWindow.Level.floating.rawValue - 1)
            panel.makeTransparent()
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = .everywhere(overFullScreen: overFullScreen)
            panel.contentView = WeatherView(sky: sky, amount: amount)
            panel.setFrame(screen.frame, display: true)
            panel.orderFrontRegardless()
            return panel
        }
    }

    /// A flake that stays at a place on the screen.
    func land(at place: CGPoint) {
        guard let panel = panels.first(where: { $0.isVisible && $0.frame.contains(place) }) else { return }
        (panel.contentView as? WeatherView)?.land(at: CGPoint(x: place.x - panel.frame.minX, y: place.y - panel.frame.minY))
    }

    func launchRockets() {
        for panel in panels where panel.isVisible { (panel.contentView as? WeatherView)?.launchRocket() }
    }

    /// Shows it again on all other screens.
    func hide(on screens: [CGRect]) {
        for panel in panels {
            let isCovered = screens.contains { $0.intersects(panel.frame) }
            if isCovered == panel.isVisible { isCovered ? panel.orderOut(nil) : panel.orderFrontRegardless() }
        }
    }

    func hide() {
        panels.forEach { $0.close() }
        panels = []
    }
}

extension NSWindow.CollectionBehavior {
    /// On every space. Without `.fullScreenAuxiliary` full-screen apps stay free of ducks.
    static func everywhere(overFullScreen: Bool) -> Self {
        let everywhere: Self = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        return overFullScreen ? everywhere.union(.fullScreenAuxiliary) : everywhere
    }
}
