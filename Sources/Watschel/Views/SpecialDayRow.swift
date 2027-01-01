import SwiftUI
import WatschelCore

/// One day to celebrate every year: what, when and a button to remove it.
struct SpecialDayRow: View {
    @Binding var day: SpecialDay
    let remove: () -> Void

    private static let months = Calendar.gregorian.monthNames

    var body: some View {
        HStack(spacing: 6) {
            picker("Anlass", $day.occasion, [Occasion.birthday, .anniversary]) { Self.name($0) }
            Spacer()
            picker("Tag", $day.day, Array(1...SpecialDay.length(ofMonth: day.month))) { "\($0)." }
            picker("Monat", month, Array(1...12)) { Self.months[$0 - 1] }
            Button("\(Self.name(day.occasion)) am \(day.day). \(Self.months[day.month - 1]) entfernen", systemImage: "minus", action: remove)
                .labelStyle(.iconOnly)
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .help("Tag entfernen")
        }
    }

    private static func name(_ occasion: Occasion) -> String { occasion == .birthday ? "Geburtstag" : "Jahrestag" }

    /// Shorter months take their last day.
    private var month: Binding<Int> {
        Binding(
            get: { day.month },
            set: {
                var new = day
                new.month = $0
                new.day = min(new.day, SpecialDay.length(ofMonth: $0))
                day = new
            })
    }

    private func picker<Value: Hashable>(
        _ title: String, _ selection: Binding<Value>, _ values: [Value], name: @escaping (Value) -> String
    ) -> some View {
        Picker(title, selection: selection) {
            ForEach(values, id: \.self) { Text(name($0)).tag($0) }
        }
        .labelsHidden()
        .fixedSize()
    }
}

/// Last row of a list that can grow.
struct AddRow: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "plus").fontWeight(.medium).foregroundStyle(Color.duckGreen)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

extension SpecialDay {
    @MainActor static func today(_ occasion: Occasion) -> SpecialDay {
        let now = Calendar.gregorian.dateComponents([.month, .day], from: Clock.now)
        return SpecialDay(occasion: occasion, month: now.month ?? 1, day: now.day ?? 1)
    }
}

extension Calendar {
    /// The app speaks German, whatever the Mac does.
    fileprivate var monthNames: [String] {
        var calendar = self
        calendar.locale = Locale(identifier: "de_DE")
        return calendar.standaloneMonthSymbols
    }
}
