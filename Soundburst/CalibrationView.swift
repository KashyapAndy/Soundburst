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

    private let passage = """
    I'm setting up Soundburst so it knows what my normal speaking voice sounds like. \
    I'll talk the way I usually do on a call, not quieter and not louder, \
    and keep going until the bar fills up.
    """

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
                .frame(maxWidth: .infinity, alignment: .leading)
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
                Button("Redo") { monitor.startCalibration() }
                Button("Done", action: onDone)
                    .keyboardShortcut(.defaultAction)
            }
        case .failed(let message):
            HStack {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Try again") { monitor.startCalibration() }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}
