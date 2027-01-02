import AppKit
import WatschelCore

/// What is on the screens right now.
struct WindowList {
    /// Normal windows, front to back.
    var windows: [WindowInfo] = []
    /// Frames of the screens that show a full-screen app.
    var fullScreens: [CGRect] = []

    init() {}

    /// Position and size need no permission, only titles would.
    @MainActor
    static func current() -> WindowList {
        guard let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]]
        else { return WindowList() }

        // Behind full-screen apps the Dock puts an extra surface right above the desktop picture.
        let backdrop = Int(CGWindowLevelForKey(.desktopWindow)) + 1
        var result = WindowList()
        for window in list {
            guard let layer = window[kCGWindowLayer as String] as? Int, layer == 0 || layer == backdrop,
                (window[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                // Small pictures of windows at the side of the screen.
                window[kCGWindowOwnerName as String] as? String != "WindowManager",
                let id = window[kCGWindowNumber as String] as? Int,
                let frame = frame(window), frame.width >= 120, frame.height >= 60
            else { continue }
            if layer == 0 {
                result.windows.append(WindowInfo(id: id, frame: frame))
            } else {
                result.fullScreens.append(frame)
            }
        }
        return result
    }

    @MainActor
    private static func frame(_ window: [String: Any]) -> CGRect? {
        guard let primary = NSScreen.screens.first, let bounds = window[kCGWindowBounds as String] as? NSDictionary,
            var frame = CGRect(dictionaryRepresentation: bounds)
        else { return nil }
        // Quartz counts down from the top of the primary screen, AppKit up from its bottom.
        frame.origin.y = primary.frame.maxY - frame.maxY
        return frame
    }
}
