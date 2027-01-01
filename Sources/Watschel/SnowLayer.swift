import AppKit
import WatschelCore

/// Shows the snow on windows and lets the mouse wipe it away. Reads the mouse position only, so no permission is needed.
@MainActor
final class SnowLayer {
    private var snow = Snow()
    private var strips: [(panel: SpritePanel, steps: [Int], image: CGImage)] = []
    private var drawn: (version: Int, edges: [Platform])?
    private var mouse = NSEvent.mouseLocation
    private var lastPuff: TimeInterval = 0

    /// - Parameters:
    ///   - edges: what can be seen of the windows, `inset` shorter at both ends.
    ///   - rate: how fast it gets deeper.
    func update(_ elapsed: TimeInterval, windows: [WindowInfo], edges: [Platform], inset: CGFloat, world: World, rate: CGFloat) {
        // The floor is the top of the Dock, which is narrower than the screen. Snow beside it would float, so it only
        // lies there if the Dock is hidden.
        let floors = NSScreen.screens.enumerated()
            .filter { $1.visibleFrame.minY == $1.frame.minY }
            .map { index, screen in
                let area = screen.visibleFrame
                return WindowInfo(id: -1 - index, frame: CGRect(x: area.minX, y: area.minY - 1, width: area.width, height: 1))
            }
        // Snow that slides off behind another window is not seen.
        var puffs = snow.fall(elapsed, on: windows + floors, rate: rate)
            .filter { place in edges.contains { $0.y == place.y && $0.contains(place.x) } }
        snow.tread(world)
        let now = NSEvent.mouseLocation
        if now != mouse { puffs += snow.sweep(from: mouse, to: now, platforms: edges, inset: inset) }
        mouse = now

        let time = ProcessInfo.processInfo.systemUptime
        if let puff = puffs.randomElement(), time - lastPuff > 0.15 {
            lastPuff = time
            BurstPanel.snow(at: puff, amount: 5)
        }
        draw(edges, inset)
    }

    func clear() {
        strips.forEach { $0.panel.close() }
        strips = []
        drawn = nil
        snow = Snow()
    }

    /// Hidden for now, but nothing melts.
    func hide() {
        strips.forEach { $0.panel.close() }
        strips = []
        drawn = nil
    }

    private func draw(_ edges: [Platform], _ inset: CGFloat) {
        guard drawn?.version != snow.version || drawn?.edges != edges else { return }
        drawn = (snow.version, edges)

        var used = 0
        for edge in edges {
            let (x, steps) = snow.profile(edge.id, from: edge.minX - inset, to: edge.maxX + inset)
            guard steps.contains(where: { $0 > 0 }) else { continue }
            if used == strips.count {
                let panel = SpritePanel()
                // In front of the feet of the ducks.
                panel.level = NSWindow.Level(NSWindow.Level.floating.rawValue + 1)
                panel.collectionBehavior = .everywhere(overFullScreen: true)
                strips.append((panel, [], SpriteImages.snow([0])))
            }
            if strips[used].steps != steps {
                strips[used].steps = steps
                strips[used].image = SpriteImages.snow(steps)
            }
            let width = CGFloat(steps.count) * Snow.column
            strips[used].panel.show(
                strips[used].image, pixel: Snow.step, feet: CGPoint(x: x + width / 2, y: edge.y - 2 * Snow.step))
            used += 1
        }
        strips[used...].forEach { $0.panel.close() }
        strips.removeSubrange(used...)
    }
}
