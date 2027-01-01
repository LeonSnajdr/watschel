import Foundation

extension Calendar {
    /// Birthdays and seasons follow it, whatever calendar the Mac shows.
    public static var gregorian: Calendar { Calendar(identifier: .gregorian) }
}

/// A reason to celebrate.
public enum Occasion: String, Codable, CaseIterable, Sendable {
    case birthday, anniversary, newYear

    /// What is celebrated right now. Days of the user come first, New Year's Eve lasts until 1:00.
    public init?(at date: Date, days: [SpecialDay], calendar: Calendar = .gregorian) {
        let evening = calendar.dateComponents([.month, .day], from: date - 3600)
        if let day = days.first(where: { $0.isOn(date, calendar: calendar) }) {
            self = day.occasion
        } else if evening.month == 12, evening.day == 31 {
            self = .newYear
        } else {
            return nil
        }
    }

    /// Worn on top of whatever was chosen.
    public func hat(for kind: Kind) -> Piece {
        switch self {
        case .birthday, .newYear: .party
        case .anniversary: kind == .mama ? .flowers : .bow
        }
    }
}

/// A day of the user that comes back every year.
public struct SpecialDay: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var occasion: Occasion
    public var month: Int
    public var day: Int

    public init(occasion: Occasion, month: Int, day: Int) {
        id = UUID()
        self.occasion = occasion
        self.month = month
        self.day = day
    }

    /// The 29th of February counts every year.
    public static func length(ofMonth month: Int) -> Int { [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1] }

    public var isValid: Bool { (1...12).contains(month) && (1...Self.length(ofMonth: month)).contains(day) }

    func isOn(_ date: Date, calendar: Calendar) -> Bool {
        let today = calendar.dateComponents([.year, .month, .day], from: date)
        if today.month == month, today.day == day { return true }
        // Without a leap day it is celebrated on the 28th.
        return month == 2 && day == 29 && today.month == 2 && today.day == 28
            && calendar.range(of: .day, in: .month, for: date)?.count == 28
    }
}
