import Foundation

/// One certain day or night. A new one begins at 7:00 and at 22:00, also if the Mac slept at that moment.
public struct DayPhase: Equatable, Sendable {
    private let day: DateComponents
    public let isNight: Bool

    /// - Parameter isLate: the night only begins at 1:00.
    public init(_ date: Date, isLate: Bool = false, calendar: Calendar = .current) {
        let hour = calendar.component(.hour, from: date)
        isNight = (hour >= 22 || hour < 7) && !(isLate && (hour >= 22 || hour < 1))
        // The hours after midnight still belong to the night before.
        let start = hour < 7 ? calendar.date(byAdding: .day, value: -1, to: date) ?? date : date
        day = calendar.dateComponents([.year, .month, .day], from: start)
    }
}

/// How sleepy the ducks are.
public enum Mood: Sendable {
    case awake
    /// Yawns now and then.
    case tired
    /// Chicks sit close to mama.
    case cuddly

    /// Tired from 21:30, cuddly from 21:50 and all night.
    public init(at date: Date, isNight: Bool, calendar: Calendar = .current) {
        let time = calendar.dateComponents([.hour, .minute], from: date)
        let minutes = (time.hour ?? 0) * 60 + (time.minute ?? 0)
        switch minutes {
        case _ where isNight: self = .cuddly
        case 21 * 60 + 30..<21 * 60 + 50: self = .tired
        case 21 * 60 + 50..<22 * 60: self = .cuddly
        default: self = .awake
        }
    }
}
