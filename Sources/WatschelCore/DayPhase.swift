import Foundation

/// One certain day or night. A new one begins at 7:00 and at 22:00, also if the Mac slept at that moment.
public struct DayPhase: Equatable, Sendable {
    private let day: DateComponents
    public let isNight: Bool

    public init(_ date: Date, calendar: Calendar = .current) {
        let hour = calendar.component(.hour, from: date)
        isNight = hour >= 22 || hour < 7
        // The hours after midnight still belong to the night before.
        let start = hour < 7 ? calendar.date(byAdding: .day, value: -1, to: date) ?? date : date
        day = calendar.dateComponents([.year, .month, .day], from: start)
    }
}
