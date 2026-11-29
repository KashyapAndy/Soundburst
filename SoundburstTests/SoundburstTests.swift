//
//  SoundburstTests.swift
//  SoundburstTests
//

import Foundation
import Testing
@testable import Soundburst

/// Feeds a constant sample at `rate` Hz for `duration` seconds starting at `clock`,
/// advancing `clock`. Returns the level after each sample, with its time.
@discardableResult
private func feed(
    _ classifier: inout LevelClassifier,
    _ value: Float,
    for duration: TimeInterval,
    rate: Double = 94,
    clock: inout TimeInterval
) -> [(time: TimeInterval, level: VolumeLevel)] {
    var out: [(TimeInterval, VolumeLevel)] = []
    let steps = Int((duration * rate).rounded())
    for _ in 0..<steps {
        clock += 1 / rate
        out.append((clock, classifier.feed(sample: value, at: clock)))
    }
    return out
}

struct LevelClassifierTests {

    @Test func quietSpeechStaysGreen() {
        var c = LevelClassifier()
        var t: TimeInterval = 0
        let levels = feed(&c, 0.2, for: 10, clock: &t).map(\.level)
        #expect(levels.allSatisfy { $0 == .green })
    }

    @Test func risingLevelsEscalateToOrangeThenRed() {
        var c = LevelClassifier()
        var t: TimeInterval = 0
        feed(&c, 0.5, for: 2, clock: &t)
        #expect(c.volumeLevel == .orange)
        feed(&c, 0.9, for: 2, clock: &t)
        #expect(c.volumeLevel == .red)
    }

    @Test func briefPauseDoesNotDropToGreen() {
        var c = LevelClassifier()
        var t: TimeInterval = 0
        feed(&c, 0.9, for: 3, clock: &t)
        let pause = feed(&c, 0.0, for: 1.5, clock: &t).map(\.level)
        #expect(!pause.contains(.green))
    }

    @Test func longSilenceReturnsToGreen() {
        var c = LevelClassifier()
        var t: TimeInterval = 0
        feed(&c, 0.9, for: 3, clock: &t)
        feed(&c, 0.0, for: 8, clock: &t)
        #expect(c.volumeLevel == .green)
        #expect(c.classificationLevel < 0.05)
    }

    @Test func hysteresisHoldsOrangeBetweenExitAndEnterThresholds() {
        var c = LevelClassifier()
        var t: TimeInterval = 0
        feed(&c, 0.5, for: 6, clock: &t)
        #expect(c.volumeLevel == .orange)
        // Between orangeExit and orangeEnter.
        let between = (c.config.orangeExit + c.config.orangeEnter) / 2
        feed(&c, between, for: 6, clock: &t)
        #expect(c.volumeLevel == .orange)

        var fresh = LevelClassifier()
        var t2: TimeInterval = 0
        feed(&fresh, between, for: 6, clock: &t2)
        #expect(fresh.volumeLevel == .green)
    }

    @Test func releaseTimingDoesNotDependOnCallbackRate() throws {
        func secondsUntilGreen(rate: Double) -> TimeInterval? {
            var c = LevelClassifier()
            var t: TimeInterval = 0
            feed(&c, 0.9, for: 3, rate: rate, clock: &t)
            let quietStart = t
            let trace = feed(&c, 0.0, for: 8, rate: rate, clock: &t)
            return trace.first { $0.level == .green }.map { $0.time - quietStart }
        }
        let fast = try #require(secondsUntilGreen(rate: 94))
        let slow = try #require(secondsUntilGreen(rate: 10))
        // Each of the three transitions can land up to one 0.1 s block late at 10 Hz.
        #expect(abs(fast - slow) < 0.5)
    }

    @Test func resetReturnsToGreenAndClearsHistory() {
        var c = LevelClassifier()
        var t: TimeInterval = 0
        feed(&c, 0.9, for: 3, clock: &t)
        c.reset()
        #expect(c.volumeLevel == .green)
        #expect(c.classificationLevel == 0)
        var t2: TimeInterval = 0
        feed(&c, 0.1, for: 0.5, clock: &t2)
        #expect(c.volumeLevel == .green)
    }
}

struct CalibrationTests {

    @Test func gainMovesMedianToTarget() throws {
        let samples: [Float] = [0.01, 0.02, 0.04, 0.05, 0.08]
        let normal = try #require(Calibration.normalLevel(from: samples))
        #expect(normal == 0.04)
        #expect(abs(Calibration.gain(forNormalLevel: normal) * 0.04 - Calibration.targetLevel) < 1e-5)
    }

    @Test func silenceFailsCalibration() {
        #expect(Calibration.normalLevel(from: []) == nil)
        #expect(Calibration.normalLevel(from: Array(repeating: 0.0005, count: 500)) == nil)
    }

    /// End to end: calibrate on "syllables" at gain 1, then the same speech with that gain sits in green.
    @Test func calibratedNormalSpeechIsGreenAndRaisedVoiceIsNot() throws {
        func speech(_ amplitude: Float, at t: TimeInterval) -> Float {
            // ~4 syllables/s: loud for 150 ms, quieter for 100 ms.
            t.truncatingRemainder(dividingBy: 0.25) < 0.15 ? amplitude : amplitude * 0.2
        }
        var raw = LevelClassifier()
        var samples: [Float] = []
        var t: TimeInterval = 0
        while t < Calibration.duration {
            t += 1 / 94
            raw.feed(sample: speech(0.03, at: t), at: t)
            if t >= Calibration.warmup { samples.append(raw.classificationLevel) }
        }
        let gain = Calibration.gain(forNormalLevel: try #require(Calibration.normalLevel(from: samples)))

        var normal = LevelClassifier()
        var raised = LevelClassifier()
        var loud = LevelClassifier()
        var normalLevels: [VolumeLevel] = []
        t = 0
        while t < 10 {
            t += 1 / 94
            normalLevels.append(normal.feed(sample: speech(0.03, at: t) * gain, at: t))
            // +8 dB (raised voice) and +14 dB (loud).
            raised.feed(sample: speech(0.03 * 2.51, at: t) * gain, at: t)
            loud.feed(sample: speech(0.03 * 5.01, at: t) * gain, at: t)
        }
        #expect(normalLevels.allSatisfy { $0 == .green })
        #expect(raised.volumeLevel == .orange)
        #expect(loud.volumeLevel == .red)
    }
}

struct SignalProcessingTests {

    @Test func steadyNoiseIsRemoved() {
        var tracker = NoiseFloorTracker()
        var cleaned: Float = 1
        for i in 0..<940 {
            // Steady noise with ±1 dB flicker.
            let power: Float = 1e-4 * (i % 2 == 0 ? 1.26 : 0.79)
            cleaned = tracker.clean(power: power, dt: 1 / 94)
        }
        #expect(cleaned == 0)
    }

    @Test func speechAboveNoiseSurvives() {
        var tracker = NoiseFloorTracker()
        let noise: Float = 1e-4
        var peak: Float = 0
        for i in 0..<940 {
            let t = Double(i) / 94
            let speaking = t > 3 && t.truncatingRemainder(dividingBy: 0.25) < 0.15
            let power = noise + (speaking ? 1e-2 : 0)
            peak = max(peak, tracker.clean(power: power, dt: 1 / 94))
        }
        // sqrt(1e-2 + 1e-4 - 3e-4) ≈ 0.099
        #expect(peak > 0.095)
    }

    @Test func floorAdaptsWhenNoiseStarts() {
        var tracker = NoiseFloorTracker()
        for _ in 0..<94 { _ = tracker.clean(power: 1e-8, dt: 1 / 94) }  // quiet room
        var cleaned: Float = 1
        for _ in 0..<(94 * 15) { cleaned = tracker.clean(power: 1e-4, dt: 1 / 94) }  // microwave starts (+40 dB)
        #expect(cleaned == 0)
    }

    @Test func highPassRemovesHumButKeepsSpeechBand() {
        func gain(frequency: Double) -> Float {
            var filter = HighPassFilter(cutoff: 150, sampleRate: 48_000)
            var inPower: Float = 0, outPower: Float = 0
            for n in 0..<48_000 {
                let x = Float(sin(2 * Double.pi * frequency * Double(n) / 48_000))
                let y = filter.process(x)
                if n > 4_800 { inPower += x * x; outPower += y * y }
            }
            return sqrt(outPower / inPower)
        }
        #expect(gain(frequency: 60) < 0.2)
        #expect(gain(frequency: 1_000) > 0.95)
    }
}

struct PauseHoldTests {

    /// Loud reading: syllables (150 ms on / 100 ms gap) with a 1.5 s full stop every 4 s.
    private func loudReading(at t: TimeInterval) -> Float {
        let inSentence = t.truncatingRemainder(dividingBy: 4) < 2.5
        guard inSentence else { return 0 }
        return t.truncatingRemainder(dividingBy: 0.25) < 0.15 ? 1.2 : 0  // syllable peaks; the envelope averages to ~70% of this
    }

    @Test func redHoldsThroughWordGapsAndFullStops() {
        var c = LevelClassifier()
        var t: TimeInterval = 0
        var levels: [VolumeLevel] = []
        while t < 20 {
            t += 1 / 94
            let level = c.feed(sample: loudReading(at: t), at: t)
            if t > 2 { levels.append(level) }  // after it first reaches red
        }
        #expect(levels.allSatisfy { $0 == .red })
    }

    @Test func redClearsSoonAfterSpeakingStops() throws {
        var c = LevelClassifier()
        var t: TimeInterval = 0
        while t < 10 {
            t += 1 / 94
            c.feed(sample: loudReading(at: t), at: t)
        }
        let stoppedAt = t
        var leftRedAt: TimeInterval?
        while t < stoppedAt + 10 {
            t += 1 / 94
            if c.feed(sample: 0, at: t) != .red, leftRedAt == nil { leftRedAt = t }
        }
        let delay = try #require(leftRedAt) - stoppedAt
        #expect(delay > 2 && delay < 6)
        #expect(c.volumeLevel == .green)
    }
}

struct StepDownTests {

    @Test func redStepsDownThroughOrangeBeforeGreen() throws {
        var c = LevelClassifier()
        var t: TimeInterval = 0
        feed(&c, 0.9, for: 3, clock: &t)
        #expect(c.volumeLevel == .red)
        let trace = feed(&c, 0.0, for: 10, clock: &t)

        let firstOrange = try #require(trace.first { $0.level == .orange }?.time)
        let firstGreen = try #require(trace.first { $0.level == .green }?.time)
        #expect(firstOrange < firstGreen)
        // Orange stays visible for the hold time.
        #expect(firstGreen - firstOrange >= c.config.holdTime - 0.05)
    }
}

struct SpikeTests {

    /// Normal speech at 0.18 with one 150 ms syllable at 3× (+10 dB): should not turn orange.
    @Test func singleLoudSyllableDoesNotTriggerOrange() {
        var c = LevelClassifier()
        var t: TimeInterval = 0
        var levels: [VolumeLevel] = []
        while t < 6 {
            t += 1 / 94
            let spike = t > 3 && t < 3.15
            levels.append(c.feed(sample: spike ? 0.54 : 0.18, at: t))
        }
        #expect(levels.allSatisfy { $0 == .green })
    }

    /// Sustained raised voice (+8 dB) turns orange within about a second.
    @Test func sustainedRaisedVoiceTurnsOrangeQuickly() throws {
        var c = LevelClassifier()
        var t: TimeInterval = 0
        let trace = feed(&c, 0.18 * 2.51, for: 3, clock: &t)
        let firstOrange = try #require(trace.first { $0.level == .orange }?.time)
        #expect(firstOrange < 1.0)
    }
}

struct DailyStatsTests {

    @Test func silenceIsNotCounted() {
        var s = DailyStats()
        s.record(level: .green, loudness: 0.01, speakerAudioActive: false, dt: 1)
        #expect(s.speaking == 0 && s.speakerAudio == 0)
    }

    @Test func talkingIsCountedByColor() {
        var s = DailyStats()
        s.record(level: .green, loudness: 0.2, speakerAudioActive: false, dt: 3)
        s.record(level: .orange, loudness: 0.4, speakerAudioActive: false, dt: 2)
        s.record(level: .red, loudness: 0.8, speakerAudioActive: false, dt: 1)
        s.record(level: .unavailable, loudness: 0.8, speakerAudioActive: false, dt: 5)
        #expect(s.green == 3 && s.orange == 2 && s.red == 1)
        #expect(s.speaking == 6)
        #expect(abs(s.share(of: s.green) - 0.5) < 1e-9)
    }

    @Test func soundDuringSpeakerPlaybackGoesToItsOwnBucket() {
        var s = DailyStats()
        s.record(level: .red, loudness: 0.8, speakerAudioActive: true, dt: 4)
        #expect(s.speakerAudio == 4)
        #expect(s.speaking == 0)
    }

    @Test func quipReflectsTheDay() {
        #expect(DailyStats().quip.contains("Quiet"))
        #expect(DailyStats(green: 950, orange: 50, red: 0).quip.contains("Library"))
        #expect(DailyStats(green: 600, orange: 100, red: 300).quip.contains("overtime"))
        #expect(DailyStats(green: 700, orange: 200, red: 100).quip.contains("loud moments"))
        #expect(DailyStats(green: 850, orange: 150, red: 0).quip.contains("Mostly"))
    }

    @Test func storeRoundTripsAndPrunesOldDays() throws {
        let suite = "SoundburstTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let stats = DailyStats(green: 10, orange: 5, red: 1, speakerAudio: 2)
        DailyStatsStore.save(stats, day: "2026-11-28", defaults: defaults)
        #expect(DailyStatsStore.load(day: "2026-11-28", defaults: defaults) == stats)
        #expect(DailyStatsStore.load(day: "2026-11-27", defaults: defaults) == DailyStats())

        for day in 1...70 {
            DailyStatsStore.save(stats, day: String(format: "2026-01-%02d", day), defaults: defaults)
        }
        #expect(DailyStatsStore.load(day: "2026-01-01", defaults: defaults) == DailyStats())
        #expect(DailyStatsStore.load(day: "2026-11-28", defaults: defaults) == stats)
    }

    @Test func dayKeyIsLocalCalendarDate() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let date = Date(timeIntervalSince1970: 1_794_970_000)  // 18:46 on 2026-11-17 in LA, already 11-18 in UTC
        #expect(DailyStatsStore.dayKey(for: date, calendar: calendar) == "2026-11-17")
    }
}
