import Foundation

/// A calendar-aware seven-day window. Missing observations stay missing.
struct WeeklyWellnessSummary {
    struct Sample {
        var date: Date
        var value: Double
    }

    let days: [Date]
    private let calendar: Calendar

    init(ending date: Date = .now, calendar: Calendar = .current) {
        self.calendar = calendar
        let end = calendar.startOfDay(for: date)
        days = (-6...0).compactMap { calendar.date(byAdding: .day, value: $0, to: end) }
    }

    func contains(_ date: Date) -> Bool {
        guard let first = days.first, let last = days.last,
              let nextDay = calendar.date(byAdding: .day, value: 1, to: last) else { return false }
        return date >= first && date < nextDay
    }

    func samples(_ values: [Sample]) -> [Sample] {
        var byDay: [Date: Sample] = [:]
        for sample in values.sorted(by: { $0.date < $1.date }) where contains(sample.date) && sample.value.isFinite {
            let day = calendar.startOfDay(for: sample.date)
            byDay[day] = Sample(date: day, value: sample.value)
        }
        return byDay.values.sorted { $0.date < $1.date }
    }

    func average(_ values: [Sample]) -> Double? {
        let recorded = samples(values)
        guard !recorded.isEmpty else { return nil }
        return recorded.reduce(0) { $0 + $1.value } / Double(recorded.count)
    }

    static func percentageChange(current: Double?, previous: Double?) -> Double? {
        guard let current, let previous, current.isFinite, previous.isFinite, previous > 0 else { return nil }
        return (current - previous) / previous * 100
    }
}
