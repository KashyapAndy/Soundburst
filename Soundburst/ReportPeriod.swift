//
//  ReportPeriod.swift
//  Soundburst
//
//  The spans the report can show: today, or this calendar week, month or year so far.
//

import Foundation

enum ReportPeriod: String, CaseIterable, Identifiable {
    case today = "Today"
    case week = "Week"
    case month = "Month"
    case year = "Year"

    var id: Self { self }

    /// Start of the period containing `date`. Weeks start on the user's own first weekday.
    func start(for date: Date, calendar: Calendar = UsageHistory.localCalendar) -> Date {
        let component: Calendar.Component
        switch self {
        case .today: component = .day
        case .week:  component = .weekOfYear
        case .month: component = .month
        case .year:  component = .year
        }
        return calendar.dateInterval(of: component, for: date)?.start ?? calendar.startOfDay(for: date)
    }
}

/// A period's totals up to, but not including, today. Adding up a year is too much to repeat for
/// every redraw, so this is worked out once a day and today's running total is added to it.
struct EarlierTotals: Equatable {
    var stats = DailyStats()
    /// First day in the period that has any data, so the report can show what the total really covers.
    var firstDay: Date?

    init() {}

    init(period: ReportPeriod, history: UsageHistory, now: Date, calendar: Calendar = UsageHistory.localCalendar) {
        let start = UsageHistory.dayKey(for: period.start(for: now, calendar: calendar), calendar: calendar)
        let today = UsageHistory.dayKey(for: now, calendar: calendar)
        let keys = history.days.keys.filter { $0 >= start && $0 < today }
        for key in keys { stats.add(history.total(for: key)) }
        firstDay = keys.min().flatMap { UsageHistory.date(forDayKey: $0, calendar: calendar) }
    }
}
