import AppKit
import SwiftUI
import WatschelCore

/// Snow, petals, leaves and butterflies. Core Animation moves everything, so this costs no work per frame.
final class WeatherView: NSView {
    private let season: Season
    private let amount: CGFloat
    private var particles: [CALayer] = []
    private var butterflies: Task<Void, Never>?
    /// Slow enough for pixel art and easy on the battery.
    private static let frameRate = CAFrameRateRange(minimum: 10, maximum: 20, preferred: 15)

    /// - Parameter amount: 1 is a little, more is denser.
    init(season: Season, amount: CGFloat) {
        self.season = season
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
        butterflies?.cancel()
        butterflies = nil
        guard window != nil, season == .spring || season == .summer else { return }
        butterflies = Task { [weak self] in
            var pause = 2.0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(pause))
                guard !Task.isCancelled, let self else { return }
                if window?.occlusionState.contains(.visible) == true { flyButterfly() }
                pause = .random(in: 25...60) / amount
            }
        }
    }

    private func setUpParticles() {
        particles.forEach { $0.removeFromSuperlayer() }
        particles = []
        let images = SpriteImages.particles(season)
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
            fall.duration = Double(bounds.height / .random(in: 16...34)) * (season == .autumn ? 0.7 : 1)
            fall.timeOffset = .random(in: 0...fall.duration)
            fall.repeatCount = .infinity
            fall.preferredFrameRateRange = Self.frameRate
            fall.isRemovedOnCompletion = false
            particle.add(fall, forKey: "fall")
            layer?.addSublayer(particle)
            particles.append(particle)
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

    func makeNSView(context: Context) -> WeatherView { WeatherView(season: season, amount: 1) }
    func updateNSView(_ view: WeatherView, context: Context) {}
}

/// One click-through window per screen, below the ducks and above everything else.
@MainActor
final class WeatherPanels {
    private var panels: [NSPanel] = []

    func show(_ season: Season, amount: CGFloat, overFullScreen: Bool) {
        hide()
        panels = NSScreen.screens.map { screen in
            let panel = NSPanel(
                contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
                defer: false)
            panel.level = NSWindow.Level(NSWindow.Level.floating.rawValue - 1)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.hidesOnDeactivate = false
            panel.ignoresMouseEvents = true
            panel.isReleasedWhenClosed = false
            panel.animationBehavior = .none
            panel.collectionBehavior = .everywhere(overFullScreen: overFullScreen)
            panel.contentView = WeatherView(season: season, amount: amount)
            panel.setFrame(screen.frame, display: true)
            panel.orderFrontRegardless()
            return panel
        }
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
