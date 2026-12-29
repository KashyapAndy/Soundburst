//
//  Calibration.swift
//  Soundburst
//
//  Turns a few seconds of the user's normal speech into a per-microphone
//  "normal level", from which the gain is derived, so normal voice lands
//  in the green zone on any mic.
//

import Foundation

enum Calibration {
    /// Where normal speech sits on the 0...1 scale after calibration.
    /// With the classifier's thresholds, orange starts at +6 dB and red at +12 dB above normal.
    static let targetLevel: Float = 0.18
    /// Below this (un-gained) level we assume we heard room noise, not speech (~ -50 dBFS).
    static let minimumSpeechLevel: Float = 0.003
    static let gainRange: ClosedRange<Float> = 0.5...2000

    /// How long the user speaks, and how much of the start to ignore while the classifier warms up.
    static let duration: TimeInterval = 8
    static let warmup: TimeInterval = 1

    /// `samples` are classification levels measured with gain = 1.
    /// Returns their median (the user's normal level), or nil when they look like silence.
    static func normalLevel(from samples: [Float]) -> Float? {
        guard !samples.isEmpty else { return nil }
        let sorted = samples.sorted()
        let median = sorted[sorted.count / 2]
        return median >= minimumSpeechLevel ? median : nil
    }

    /// The pipeline is linear in amplitude, so this gain moves the normal level to `targetLevel`.
    static func gain(forNormalLevel normal: Float) -> Float {
        min(max(targetLevel / normal, gainRange.lowerBound), gainRange.upperBound)
    }
}

/// Calibrated normal levels, stored per input device (mics differ a lot in sensitivity).
/// Storing the measured level (not the gain) means threshold changes don't require recalibrating.
enum CalibrationStore {
    /// Used before the user has calibrated any device.
    static let defaultGain: Float = 8

    private static let levelsKey = "calibrationNormalLevelByDevice"
    private static let lastLevelKey = "lastCalibrationNormalLevel"
    private static let offeredKey = "didOfferCalibration"

    /// Calibration opens by itself only once, ever; after that it's in the menu.
    static var wasOffered: Bool {
        get { UserDefaults.standard.bool(forKey: offeredKey) }
        set { UserDefaults.standard.set(newValue, forKey: offeredKey) }
    }

    static func normalLevel(forDevice id: String?) -> Float? {
        guard let id,
              let levels = UserDefaults.standard.dictionary(forKey: levelsKey) as? [String: Double],
              let value = levels[id] else { return nil }
        return Float(value)
    }

    static var lastNormalLevel: Float? {
        guard UserDefaults.standard.object(forKey: lastLevelKey) != nil else { return nil }
        return UserDefaults.standard.float(forKey: lastLevelKey)
    }

    static var hasAnyCalibration: Bool { lastNormalLevel != nil }

    static func save(normalLevel: Float, forDevice id: String?) {
        let defaults = UserDefaults.standard
        if let id {
            var levels = defaults.dictionary(forKey: levelsKey) as? [String: Double] ?? [:]
            levels[id] = Double(normalLevel)
            defaults.set(levels, forKey: levelsKey)
        }
        defaults.set(normalLevel, forKey: lastLevelKey)
    }
}
