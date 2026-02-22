//
//  AudioLevelMonitor.swift
//  Soundburst
//
//  Measures raw microphone input level (RMS) for in-room volume feedback.
//  Does not process or send audio anywhere — local monitoring only.
//

import Foundation
import AVFoundation

/// Output: 0 = silent, 1 = max. Smoothly updated for UI.
enum VolumeLevel {
    case green   // comfortable
    case orange  // getting loud
    case red     // too loud
}

final class AudioLevelMonitor: ObservableObject {
    /// Current level 0...1 (smoothed). Use for thresholds.
    @Published private(set) var level: Float = 0

    /// Green / Orange / Red for menu bar icon.
    @Published private(set) var volumeLevel: VolumeLevel = .green

    private let engine = AVAudioEngine()
    /// Lighter smoothing = more real-time response (0.5 tracks voice quickly, still stable).
    private let smoothingFactor: Float = 0.5
    private var smoothedLevel: Float = 0

    /// Green / orange / red zones (0–1). Orange starts earlier so “I think I’m loud” shows orange.
    private let orangeThreshold: Float = 0.30   // was 0.4 → orange starts earlier
    private let redThreshold: Float = 0.58     // was 0.7 → red starts earlier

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

        // Smooth for stable UI
        smoothedLevel = smoothingFactor * normalized + (1 - smoothingFactor) * smoothedLevel

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.level = self.smoothedLevel
            if self.smoothedLevel >= self.redThreshold {
                self.volumeLevel = .red
            } else if self.smoothedLevel >= self.orangeThreshold {
                self.volumeLevel = .orange
            } else {
                self.volumeLevel = .green
            }
        }
    }
}
