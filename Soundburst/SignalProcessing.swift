//
//  SignalProcessing.swift
//  Soundburst
//
//  Small, pure DSP building blocks used on the audio thread:
//  a high-pass filter (drops hum / rumble) and a noise-floor tracker
//  (removes steady background noise such as fans or a microwave).
//

import Foundation

/// 2nd-order Butterworth high-pass (RBJ cookbook biquad), direct form I.
struct HighPassFilter {
    private let b0, b1, b2, a1, a2: Float
    private var x1: Float = 0, x2: Float = 0, y1: Float = 0, y2: Float = 0

    init(cutoff: Double, sampleRate: Double) {
        let w0 = 2 * Double.pi * min(cutoff, sampleRate * 0.45) / sampleRate
        let cosW0 = cos(w0)
        let alpha = sin(w0) / (2 * 0.7071)
        let a0 = 1 + alpha
        b0 = Float((1 + cosW0) / 2 / a0)
        b1 = Float(-(1 + cosW0) / a0)
        b2 = Float((1 + cosW0) / 2 / a0)
        a1 = Float(-2 * cosW0 / a0)
        a2 = Float((1 - alpha) / a0)
    }

    mutating func process(_ x: Float) -> Float {
        let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1; x1 = x
        y2 = y1; y1 = y
        return y
    }
}

/// Tracks the background noise power and subtracts it.
///
/// The floor drops immediately to any quieter reading (the gaps between words)
/// and rises only slowly, so steady noise is learned within seconds while speech
/// — which always has gaps — is not mistaken for noise.
struct NoiseFloorTracker {
    /// How fast the floor may rise when the room gets noisier.
    var riseDecibelsPerSecond: Double = 3
    /// Subtract a bit more than the floor (in power) so noise flicker doesn't leak through (3 ≈ 4.8 dB).
    var overSubtraction: Float = 3
    private static let minimumFloor: Float = 1e-10  // -100 dBFS

    private(set) var floor: Float?

    /// `power` is mean-square signal for one block; `dt` is that block's duration in seconds.
    /// Returns the RMS with the noise floor removed.
    mutating func clean(power: Float, dt: Double) -> Float {
        let p = max(power, Self.minimumFloor)
        if let current = floor {
            let risen = current * Float(pow(10, riseDecibelsPerSecond * dt / 10))
            floor = min(p, risen)
        } else {
            floor = p
        }
        return sqrt(max(0, power - overSubtraction * (floor ?? 0)))
    }
}
