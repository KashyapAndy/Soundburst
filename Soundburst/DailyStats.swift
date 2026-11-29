//
//  DailyStats.swift
//  Soundburst
//
//  Per-day totals: time spent green / orange / red while the mic heard sound,
//  plus time that couldn't be attributed because speakers were playing.
//  Stored locally in UserDefaults; nothing leaves the Mac.
//

import Foundation

struct DailyStats: Codable, Equatable {
    var green: TimeInterval = 0
    var orange: TimeInterval = 0
    var red: TimeInterval = 0
    /// Mic heard sound while audio played through speakers — can't tell it apart from the user's voice.
    var speakerAudio: TimeInterval = 0

    var speaking: TimeInterval { green + orange + red }

    /// Below this loudness (calibrated normal speech ≈ 0.18) we treat the moment as silence.
    static let soundThreshold: Float = 0.05

    mutating func record(level: VolumeLevel, loudness: Float, speakerAudioActive: Bool, dt: TimeInterval) {
        guard dt > 0, level != .unavailable, loudness >= Self.soundThreshold else { return }
        if speakerAudioActive {
            speakerAudio += dt
            return
        }
        switch level {
        case .green:       green += dt
        case .orange:      orange += dt
        case .red:         red += dt
        case .unavailable: break
        }
    }

    func share(of time: TimeInterval) -> Double {
        speaking > 0 ? time / speaking : 0
    }

    /// A one-liner for the report.
    var quip: String {
        guard speaking >= 60 else {
            return "Quiet day so far. Your vocal folds are on vacation."
        }
        let redShare = share(of: red), orangeShare = share(of: orange)
        if redShare >= 0.20 {
            return "Your voice worked overtime today. Maybe let the mute button do some of the talking."
        }
        if redShare >= 0.05 || orangeShare >= 0.25 {
            return "A few loud moments — totally normal, but your throat noticed."
        }
        if share(of: green) >= 0.90 {
            return "Smooth and steady. Library-approved."
        }
        return "Mostly comfortable. Nicely done."
    }
}

enum DailyStatsStore {
    private static let key = "dailyStats"
    /// How many days of history to keep.
    private static let retainedDays = 60

    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func load(day: String, defaults: UserDefaults = .standard) -> DailyStats {
        guard let all = defaults.dictionary(forKey: key) as? [String: Data],
              let data = all[day],
              let stats = try? JSONDecoder().decode(DailyStats.self, from: data) else { return DailyStats() }
        return stats
    }

    static func save(_ stats: DailyStats, day: String, defaults: UserDefaults = .standard) {
        var all = defaults.dictionary(forKey: key) as? [String: Data] ?? [:]
        guard let data = try? JSONEncoder().encode(stats) else { return }
        all[day] = data
        // Day keys sort chronologically; drop the oldest beyond the retention window.
        let excess = all.count - retainedDays
        if excess > 0 {
            for old in all.keys.sorted().prefix(excess) { all.removeValue(forKey: old) }
        }
        defaults.set(all, forKey: key)
    }
}
