//
//  AudioLevelMonitor.swift
//  Soundburst
//
//  Measures raw microphone input level (RMS) for in-room volume feedback.
//  Does not process or send audio anywhere — local monitoring only.
//

import Foundation
import AVFoundation
import QuartzCore

/// Output: 0 = silent, 1 = max. Smoothly updated for UI.
enum VolumeLevel {
    case green   // comfortable
    case orange  // getting loud
    case red     // too loud
}

final class AudioLevelMonitor: ObservableObject {
    /// Current level 0...1 — rolling average over last 5 seconds (momentum, not instant spike).
    @Published private(set) var level: Float = 0

    /// Green / Orange / Red for menu bar icon (based on momentum + short-term intensity).
    @Published private(set) var volumeLevel: VolumeLevel = .green

    private let engine = AVAudioEngine()
    /// Input smoothing on the audio thread; keeps signal stable without over-lagging.
    private let smoothingFactor: Float = 0.35
    private var smoothedLevel: Float = 0

    /// Envelope follower used for classification: quick rise, intentionally slow fall.
    private let attackFactor: Float = 0.60
    private let releaseFactor: Float = 0.06
    private var envelopeLevel: Float = 0

    /// Rolling window: last 5 seconds at ~30 Hz so bar/icon reflect "were you loud lately?"
    private let momentumWindowSeconds: TimeInterval = 5.0
    private let momentumSampleInterval: TimeInterval = 1.0 / 30.0
    private let peakWindowSeconds: TimeInterval = 4.0
    private var momentumSamples: [Float] = []
    private var lastMomentumSampleTime: TimeInterval = 0

    /// Hysteresis thresholds (enter/exit) to avoid dropping to green during short pauses.
    private let orangeEnterThreshold: Float = 0.42
    private let orangeExitThreshold: Float = 0.33
    private let redEnterThreshold: Float = 0.68
    private let redExitThreshold: Float = 0.56

    private var isRunning = false

    func start() {
        guard !isRunning else { return }

        let input = engine.inputNode
        let format = input.inputFormat(forBus: 0)

        guard format.sampleRate > 0 else {
            return
        }

        // Smaller buffer = more frequent callbacks for real-time feel (~11 ms at 48 kHz).
        input.installTap(onBus: 0, bufferSize: 512, format: format) { [weak self] buffer, _ in
            self?.processBuffer(buffer)
        }

        do {
            try engine.start()
            isRunning = true
        } catch {
            // e.g. no mic permission
        }
    }

    func stop() {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        isRunning = false
        level = 0
        smoothedLevel = 0
        envelopeLevel = 0
        momentumSamples.removeAll()
        lastMomentumSampleTime = 0
        volumeLevel = .green
    }

    private func processBuffer(_ buffer: AVAudioPCMBuffer) {
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return }

        var rms: Float
        if buffer.format.commonFormat == .pcmFormatFloat32, let channelData = buffer.floatChannelData?[0] {
            var sum: Float = 0
            for i in 0..<frameLength {
                let s = channelData[i]
                sum += s * s
            }
            rms = sqrt(sum / Float(frameLength))
        } else if buffer.format.commonFormat == .pcmFormatInt16, let channelData = buffer.int16ChannelData?[0] {
            var sum: Float = 0
            for i in 0..<frameLength {
                let s = Float(channelData[i]) / 32768.0
                sum += s * s
            }
            rms = sqrt(sum / Float(frameLength))
        } else {
            return
        }

        // Gain: higher = bar and zones respond to quieter speech (tune to your mic/distance).
        let gain: Float = 24.0
        let normalized = min(1.0, rms * gain)

        // Smooth the raw input on the audio thread first.
        smoothedLevel = smoothingFactor * normalized + (1 - smoothingFactor) * smoothedLevel
        let smoothedSample = smoothedLevel

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.updateMomentumLevel(with: smoothedSample)
        }
    }

    /// Feed smoothed level into momentum history; meter uses 5-second average.
    /// Color uses a blend of envelope, momentum, and recent peak so it doesn't stay green.
    private func updateMomentumLevel(with sample: Float) {
        let now = CACurrentMediaTime()
        if now - lastMomentumSampleTime >= momentumSampleInterval {
            lastMomentumSampleTime = now
            momentumSamples.append(sample)
            let maxCount = Int(momentumWindowSeconds / momentumSampleInterval)
            if momentumSamples.count > maxCount {
                momentumSamples.removeFirst(momentumSamples.count - maxCount)
            }
        }
        let averageLevel: Float
        if momentumSamples.isEmpty {
            averageLevel = sample
        } else {
            averageLevel = momentumSamples.reduce(0, +) / Float(momentumSamples.count)
        }
        level = averageLevel

        // Envelope gets quick rise for responsiveness and slower release for stability.
        let envelopeFactor = sample > envelopeLevel ? attackFactor : releaseFactor
        envelopeLevel = envelopeFactor * sample + (1 - envelopeFactor) * envelopeLevel

        // Keep recent peaks relevant so speaking up can leave green even with momentum averaging.
        let peakCount = max(1, Int(peakWindowSeconds / momentumSampleInterval))
        let recentPeak = momentumSamples.suffix(peakCount).max() ?? sample

        // Blend metrics to keep momentum while preserving loudness memory through brief pauses.
        let classificationLevel = max(envelopeLevel, (0.40 * averageLevel) + (0.60 * recentPeak))
        switch volumeLevel {
        case .green:
            if classificationLevel >= redEnterThreshold {
                volumeLevel = .red
            } else if classificationLevel >= orangeEnterThreshold {
                volumeLevel = .orange
            }
        case .orange:
            if classificationLevel >= redEnterThreshold {
                volumeLevel = .red
            } else if classificationLevel < orangeExitThreshold {
                volumeLevel = .green
            }
        case .red:
            if classificationLevel < redExitThreshold {
                volumeLevel = classificationLevel >= orangeExitThreshold ? .orange : .green
            }
        }
    }
}
