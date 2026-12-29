//
//  DailyStats.swift
//  Soundburst
//
//  Totals for a span of time (an hour, a day): time spent green / orange / red
//  while the mic heard sound, plus time that couldn't be attributed because
//  speakers were playing. Stored by UsageStore; nothing leaves the Mac.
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

    mutating func add(_ other: DailyStats) {
        green += other.green
        orange += other.orange
        red += other.red
        speakerAudio += other.speakerAudio
    }

    func share(of time: TimeInterval) -> Double {
        speaking > 0 ? time / speaking : 0
    }

    /// A one-liner for the report.
    func quip(for period: ReportPeriod = .today) -> String {
        let span: String
        switch period {
        case .today: span = "day"
        case .week:  span = "week"
        case .month: span = "month"
        case .year:  span = "year"
        }
        guard speaking >= 60 else {
            return "Quiet \(span) so far. Your vocal folds are on vacation."
        }
        let redShare = share(of: red), orangeShare = share(of: orange)
        if redShare >= 0.20 {
            let when = period == .today ? "today" : "this \(span)"
            return "Your voice worked overtime \(when). Maybe let the mute button do some of the talking."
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
