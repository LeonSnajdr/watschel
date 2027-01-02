import AppKit

/// Calls back again and again, in step with the display if that has to be often.
@MainActor
final class Ticker: NSObject {
    private let action: () -> Void
    private var timer: Timer?
    private var link: CADisplayLink?
    /// Seconds between two calls, nil while nothing runs.
    private(set) var interval: TimeInterval?

    init(_ action: @escaping () -> Void) { self.action = action }

    /// Seconds until what is shown now can be seen, 0 without the display. Our panels are seen a bit later than a window
    /// that is dragged at the same time.
    var ahead: TimeInterval { link.map { min($0.targetTimestamp - $0.timestamp, 1.0 / 50) * 1.25 } ?? 0 }

    /// - Parameter interval: up to 1/60 follows the display.
    func run(every interval: TimeInterval) {
        guard interval != self.interval else { return }
        stop()
        self.interval = interval
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if interval <= 1.0 / 60, let screen {
            let link = screen.displayLink(target: self, selector: #selector(tick))
            let rate = Float(1 / interval)
            link.preferredFrameRateRange = CAFrameRateRange(minimum: min(rate, 60), maximum: rate, preferred: rate)
            // .common keeps ducks moving while a menu is open or a duck is dragged.
            link.add(to: .main, forMode: .common)
            self.link = link
        } else {
            let timer = Timer(timeInterval: interval, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
            timer.tolerance = interval / 10
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    func stop() {
        timer?.invalidate()
        link?.invalidate()
        timer = nil
        link = nil
        interval = nil
    }

    @objc private func tick() { action() }
}
