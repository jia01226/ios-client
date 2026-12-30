import Foundation

enum LunarWeek {
    static func days(containing date: Date, calendar: Calendar = .current) -> [Date] {
        let origin = calendar.startOfDay(for: date)
        let offset = (calendar.component(.weekday, from: origin) + 5) % 7
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0 - offset, to: origin) }
    }
}
