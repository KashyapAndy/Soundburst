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

    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func hourKey(for date: Date, calendar: Calendar = .current) -> String {
        String(format: "%02d", calendar.component(.hour, from: date))
    }

    mutating func record(
        level: VolumeLevel, loudness: Float, speakerAudioActive: Bool, dt: TimeInterval,
        day: String, hour: String
    ) {
        days[day, default: DayUsage()].hours[hour, default: DailyStats()]
            .record(level: level, loudness: loudness, speakerAudioActive: speakerAudioActive, dt: dt)
    }

    func total(for day: String) -> DailyStats {
        days[day]?.total ?? DailyStats()
    }

    /// Drop the oldest days beyond the retention window.
    mutating func prune(keepingDays: Int = UsageHistory.retainedDays) {
        let excess = days.count - keepingDays
        guard excess > 0 else { return }
        for old in days.keys.sorted().prefix(excess) { days.removeValue(forKey: old) }
    }
}

enum UsageStore {
    /// Inside the sandbox this resolves to the app's own container.
    static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Soundburst", isDirectory: true)
            .appendingPathComponent("usage.json")
    }

    /// Missing file → empty history. Unreadable file → set aside (never deleted) and start fresh,
    /// so a damaged file can't stop the app or be silently overwritten.
    static func load(from url: URL = defaultURL) -> UsageHistory {
        guard let data = try? Data(contentsOf: url) else { return UsageHistory() }
        if let history = try? JSONDecoder().decode(UsageHistory.self, from: data) {
            return history
        }
        let stamp = Int(Date().timeIntervalSince1970)
        let aside = url.deletingLastPathComponent().appendingPathComponent("usage-unreadable-\(stamp).json")
        try? FileManager.default.moveItem(at: url, to: aside)
        return UsageHistory()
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
