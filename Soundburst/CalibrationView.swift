//
//  CalibrationView.swift
//  Soundburst
//
//  Guided calibration: the user reads a short passage at their normal volume.
//

import SwiftUI

struct CalibrationView: View {
    @ObservedObject var monitor: AudioLevelMonitor
    var onDone: () -> Void

    /// Read-aloud passages. Calm and conversational on purpose: laughing or "performing"
    /// while reading would skew what we learn as the user's normal voice.
    static let passages = [
        """
        My friends say I have two volume settings: loud and on mute. Today I'm trying a new one \
        called normal. This is what normal sounds like, according to me, and now according to my computer.
        """,
        """
        Nobody on a call has ever said, "Could you speak up? The people in the next building can't \
        quite hear you yet." So I'll keep it right here, at my everyday speaking voice.
        """,
        """
        In 1909, a French doctor named Étienne Lombard noticed that people talk louder in noisy rooms \
        without realizing it. That's why I'm checking what my normal voice sounds like right now.
        """,
        """
        When I talk, my vocal folds vibrate a couple of hundred times every second. Over a long day of \
        calls, that adds up quickly. Speaking at a comfortable volume is the easiest way to rest them.
        """,
        """
        Theodore Roosevelt advised people to speak softly and carry a big stick. I don't have a stick, \
        but I can manage the speaking softly part. This is my normal, everyday voice.
        """,
        """
        Every time a sound gets six decibels louder, its pressure doubles. My voice doesn't need to \
        double to make a point. A calm, steady voice like this one carries just fine on a call.
        """,
    ]

    @State private var passageIndex = Int.random(in: 0..<CalibrationView.passages.count)

    private var passage: String { Self.passages[passageIndex] }

    private func nextPassage() {
        passageIndex = (passageIndex + Int.random(in: 1..<Self.passages.count)) % Self.passages.count
    }

    private var differentTextButton: some View {
        Button("Different text", action: nextPassage)
            .buttonStyle(.link)
            .font(.caption)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Calibrate your normal voice")
                .font(.title2)
                .fontWeight(.semibold)

            Text("Wear headphones or mute any call audio. Click Start, then read this aloud at your usual speaking volume:")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Text(passage)
                .font(.body)
                .italic()
                .padding(12)
                .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .controlBackgroundColor)))
                .fixedSize(horizontal: false, vertical: true)

            controls
        }
        .padding(24)
        .frame(width: 420, alignment: .leading)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder
    private var controls: some View {
        switch monitor.calibration {
        case .idle:
            if let issue = monitor.issue {
                Label(issue.message, systemImage: "mic.slash")
                    .foregroundStyle(.secondary)
            } else {
                HStack {
                    Text("Using \(monitor.inputDeviceName)")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    differentTextButton
                    Spacer()
                    Button("Start") { monitor.startCalibration() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        case .running(let progress):
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: progress)
                Text("Keep talking normally…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .succeeded:
            HStack {
                Label("Calibrated for \(monitor.inputDeviceName)", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Spacer()
                Button("Redo") {
                    nextPassage()
                    monitor.startCalibration()
                }
                Button("Done", action: onDone)
                    .keyboardShortcut(.defaultAction)
            }
        case .failed(let message):
            HStack {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                differentTextButton
                Button("Try again") { monitor.startCalibration() }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}
