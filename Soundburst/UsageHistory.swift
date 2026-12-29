//
//  UsageHistory.swift
//  Soundburst
//
//  Long-lived, local history of talking time, kept in its own JSON file:
//
//    <app container>/Library/Application Support/Soundburst/usage.json
//
//  Totals only, by local day and hour: no audio, no timestamps of individual moments.
//  The file carries a format version so later releases can upgrade it in place.
//

import Foundation

/// One local day's totals, by hour ("00"..."23").
struct DayUsage: Codable, Equatable {
    var hours: [String: DailyStats] = [:]
    /// Totals carried over from builds that only kept a daily total (no hour is known).
    var untimed: DailyStats?

    var total: DailyStats {
        var sum = untimed ?? DailyStats()
        for stats in hours.values { sum.add(stats) }
        return sum
    }
}

struct UsageHistory: Codable, Equatable {
    static let currentVersion = 1
    /// About 13 months, so a year-over-year view stays possible.
    static let retainedDays = 400

    var version = UsageHistory.currentVersion
    /// Keyed by local date, "yyyy-MM-dd" (sorts chronologically as text).
    var days: [String: DayUsage] = [:]

    /// Keys are compared and pruned as text, so they always use standard (Gregorian) dates in local time.
    static var localCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.firstWeekday = Calendar.current.firstWeekday
        return calendar
    }

    static func date(forDayKey key: String, calendar: Calendar = UsageHistory.localCalendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func dayKey(for date: Date, calendar: Calendar = UsageHistory.localCalendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func hourKey(for date: Date, calendar: Calendar = UsageHistory.localCalendar) -> String {
        String(format: "%02d", calendar.component(.hour, from: date))
    }

    /// Returns true if anything was counted. Silence adds nothing, not even an empty hour.
    @discardableResult
    mutating func record(
        level: VolumeLevel, loudness: Float, speakerAudioActive: Bool, dt: TimeInterval,
        day: String, hour: String
    ) -> Bool {
        var moment = DailyStats()
        moment.record(level: level, loudness: loudness, speakerAudioActive: speakerAudioActive, dt: dt)
        guard moment != DailyStats() else { return false }
        days[day, default: DayUsage()].hours[hour, default: DailyStats()].add(moment)
        return true
    }

    func total(for day: String) -> DailyStats {
        days[day]?.total ?? DailyStats()
    }

    /// Drop days more than `keepingDays` calendar days before `now`, however many days were recorded.
    /// Returns true if anything was removed.
    @discardableResult
    mutating func prune(
        keepingDays: Int = UsageHistory.retainedDays, now: Date = Date(),
        calendar: Calendar = UsageHistory.localCalendar
    ) -> Bool {
        guard let cutoffDate = calendar.date(byAdding: .day, value: -keepingDays, to: now) else { return false }
        let cutoff = Self.dayKey(for: cutoffDate, calendar: calendar)
        let expired = days.keys.filter { $0 < cutoff }
        for old in expired { days.removeValue(forKey: old) }
        return !expired.isEmpty
    }
}

enum UsageStore {
    /// Inside the sandbox this resolves to the app's own container.
    static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Soundburst", isDirectory: true)
            .appendingPathComponent("usage.json")
    }

    struct Loaded {
        var history: UsageHistory
        /// False when a file exists that must not be replaced; the app then keeps totals in memory only.
        var canSave: Bool
    }

    private struct Header: Decodable { var version: Int }

    /// - Missing file → empty history.
    /// - File that can't be read right now → empty history, and saving is off so the file survives.
    /// - File from a newer version → shown if possible, and saving is off so its extra data isn't dropped.
    /// - Damaged file → set aside (never deleted) and start fresh; saving is off if it can't be moved.
    static func load(from url: URL = defaultURL) -> Loaded {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return Loaded(history: UsageHistory(), canSave: true)
        } catch {
            return Loaded(history: UsageHistory(), canSave: false)
        }

        let decoder = JSONDecoder()
        let history = try? decoder.decode(UsageHistory.self, from: data)
        if let header = try? decoder.decode(Header.self, from: data), header.version > UsageHistory.currentVersion {
            return Loaded(history: history ?? UsageHistory(), canSave: false)
        }
        if let history { return Loaded(history: history, canSave: true) }

        let stamp = Int(Date().timeIntervalSince1970)
        let aside = url.deletingLastPathComponent().appendingPathComponent("usage-unreadable-\(stamp).json")
        let moved = (try? FileManager.default.moveItem(at: url, to: aside)) != nil
        return Loaded(history: UsageHistory(), canSave: moved)
    }

    /// Written atomically (temp file, then rename) so a crash mid-save can't leave a half-written file.
    static func save(_ history: UsageHistory, to url: URL = defaultURL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(history).write(to: url, options: .atomic)
    }

    // MARK: - Migration from 1.0 builds (daily totals in UserDefaults)

    private static let legacyKey = "dailyStats"

    /// Moves daily totals saved by earlier builds into `history` as untimed day totals.
    /// Returns true if anything was imported; the caller removes the old key once the file is saved.
    @discardableResult
    static func importLegacyDailyTotals(into history: inout UsageHistory, defaults: UserDefaults = .standard) -> Bool {
        guard let legacy = defaults.dictionary(forKey: legacyKey) as? [String: Data], !legacy.isEmpty else { return false }
        var imported = false
        for (day, data) in legacy {
            guard let stats = try? JSONDecoder().decode(DailyStats.self, from: data) else { continue }
            var record = history.days[day] ?? DayUsage()
            if record.untimed == nil {
                record.untimed = stats
                history.days[day] = record
                imported = true
            }
        }
        return imported
    }

    static func removeLegacyDailyTotals(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: legacyKey)
    }
}
