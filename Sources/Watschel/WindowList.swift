import AppKit
import WatschelCore

/// Normal windows on screen, front to back. Position and size need no permission, only titles would.
@MainActor
func readWindowList() -> [WindowInfo] {
    guard let primary = NSScreen.screens.first,
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]]
    else { return [] }

    return list.compactMap { window in
        guard window[kCGWindowLayer as String] as? Int == 0,
            (window[kCGWindowAlpha as String] as? Double ?? 1) > 0,
            let id = window[kCGWindowNumber as String] as? Int,
            let bounds = window[kCGWindowBounds as String] as? NSDictionary,
            var frame = CGRect(dictionaryRepresentation: bounds),
            frame.width >= 120, frame.height >= 60
        else { return nil }
        // Quartz counts down from the top of the primary screen, AppKit up from its bottom.
        frame.origin.y = primary.frame.maxY - frame.maxY
        return WindowInfo(id: id, frame: frame)
    }
}
