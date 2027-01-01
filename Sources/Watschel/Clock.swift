import Foundation

/// The time for everything that depends on the calendar.
/// `open Watschel.app --args -now 2026-12-31T23:50` starts the app at another time.
enum Clock {
    private static let shift: TimeInterval = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let forced = UserDefaults.standard.string(forKey: "now").flatMap(format.date)
        return forced?.timeIntervalSinceNow ?? 0
    }()

    static var now: Date { Date(timeIntervalSinceNow: shift) }
}
