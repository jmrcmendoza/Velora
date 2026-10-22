import Foundation

@main
struct WeeklyWellnessSummaryChecks {
    static func main() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let ending = calendar.date(from: DateComponents(year: 2026, month: 11, day: 3, hour: 12))!
        let week = WeeklyWellnessSummary(ending: ending, calendar: calendar)
        precondition(week.days.count == 7, "Calendar days must survive daylight saving changes")
        let first = week.days[0]
        let last = week.days[6]
        precondition(week.contains(first) && week.contains(last))
        precondition(!week.contains(calendar.date(byAdding: .day, value: -1, to: first)!))
        precondition(!week.contains(calendar.date(byAdding: .day, value: 1, to: last)!))
        precondition(week.average([]) == nil, "Missing data cannot become a zero average")
        precondition(week.average([.init(date: first, value: 0), .init(date: last, value: 10)]) == 5, "Actual zero samples count; missing days do not")
        precondition(week.samples([.init(date: first, value: .nan)]).isEmpty)
        precondition(WeeklyWellnessSummary.percentageChange(current: 8, previous: 0) == nil)
        precondition(WeeklyWellnessSummary.percentageChange(current: nil, previous: 4) == nil)
        precondition(WeeklyWellnessSummary.percentageChange(current: 6, previous: 4) == 50)
        print("Weekly wellness summary checks passed")
    }
}
