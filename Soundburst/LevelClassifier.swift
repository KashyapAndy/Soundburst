//
//  LevelClassifier.swift
//  Soundburst
//
//  Pure, testable classification of a mic level into green / orange / red.
//
//  Model:
//  1. Loudness = VU-style envelope (~0.25 s rise, ~0.5 s fall). A single loud
//     syllable barely moves it; speaking louder for half a second does.
//  2. Hysteresis thresholds (enter above, exit below) so it doesn't flicker.
//  3. Hold time: a color stays until loudness has been below its exit threshold
//     for `holdTime`, so word gaps, full stops and breaths don't drop it.
//     Red always steps down through orange.
//
//  All time constants are in seconds, so behavior doesn't depend on how often
//  the audio hardware delivers buffers.
//

import Foundation

enum VolumeLevel: Equatable {
    case green        // comfortable
    case orange       // getting loud
    case red          // too loud
    case unavailable  // not measuring (no permission, no input device, engine failure)
}

struct LevelClassifier {
    struct Configuration {
        /// VU-style ballistics.
        var attackTime: TimeInterval = 0.25
        var releaseTime: TimeInterval = 0.5
        /// Gaps longer than this (e.g. a stalled stream) are clamped so one sample can't jump the envelope.
        var maxStep: TimeInterval = 0.5
        /// Orange / red stay until loudness has been below the exit threshold this long.
        var holdTime: TimeInterval = 2.0

        /// Calibrated normal speech sits at `Calibration.targetLevel` (0.18), so orange enters
        /// at +6 dB (raised voice) and red at +12 dB (loud); exits are ~2 dB lower.
        var orangeEnter: Float = 0.36
        var orangeExit: Float = 0.29
        var redEnter: Float = 0.72
        var redExit: Float = 0.57
    }

    let config: Configuration

    /// Loudness the color is decided from, clamped to 0...1 for display. The meter shows this same value.
    private(set) var classificationLevel: Float = 0
    private(set) var volumeLevel: VolumeLevel = .green

    private var envelope: Float = 0
    private var lastTime: TimeInterval?
    /// When loudness first went below the current color's exit threshold (nil while above it).
    private var belowExitSince: TimeInterval?

    init(config: Configuration = Configuration()) {
        self.config = config
    }

    /// Feed one sample (≥ 0, may exceed 1 for very loud input) taken at `time` seconds on any monotonic clock.
    @discardableResult
    mutating func feed(sample: Float, at time: TimeInterval) -> VolumeLevel {
        let dt = lastTime.map { min(max(time - $0, 0), config.maxStep) } ?? 0
        lastTime = time

        let tau = sample > envelope ? config.attackTime : config.releaseTime
        let alpha = Float(1 - exp(-dt / tau))
        envelope += alpha * (sample - envelope)

        let level = envelope
        classificationLevel = min(1, max(0, level))

        /// True once loudness has stayed below `exit` for `holdTime`.
        func heldBelow(_ exit: Float) -> Bool {
            guard level < exit else {
                belowExitSince = nil
                return false
            }
            let since = belowExitSince ?? time
            belowExitSince = since
            return time - since >= config.holdTime
        }

        switch volumeLevel {
        case .green, .unavailable:
            belowExitSince = nil
            if level >= config.redEnter {
                volumeLevel = .red
            } else if level >= config.orangeEnter {
                volumeLevel = .orange
            } else {
                volumeLevel = .green
            }
        case .orange:
            if level >= config.redEnter {
                belowExitSince = nil
                volumeLevel = .red
            } else if heldBelow(config.orangeExit) {
                belowExitSince = nil
                volumeLevel = .green
            }
        case .red:
            // Always step down through orange so the user sees they're coming back down.
            if heldBelow(config.redExit) {
                belowExitSince = nil
                volumeLevel = .orange
            }
        }
        return volumeLevel
    }

    mutating func reset() {
        classificationLevel = 0
        volumeLevel = .green
        envelope = 0
        lastTime = nil
        belowExitSince = nil
    }
}
