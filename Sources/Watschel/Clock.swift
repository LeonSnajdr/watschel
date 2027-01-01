import Foundation

/// The time for everything that depends on the calendar.
/// `open Watschel.app --args -now 2026-12-31T23:50` starts the app at another time.
@MainActor
enum Clock {
    private static let start: TimeInterval = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let forced = UserDefaults.standard.string(forKey: "now").flatMap(format.date)
        return forced?.timeIntervalSinceNow ?? 0
    }()
    private static var shift = start

    static var now: Date { Date(timeIntervalSinceNow: shift) }

    /// - Parameter minutes: since midnight.
    static func turn(to minutes: Int) {
        let calendar = Calendar.current
        let goal = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: now)
        shift = goal?.timeIntervalSinceNow ?? shift
    }

    static func reset() { shift = start }
}
