//
//  LevelMeterView.swift
//  Soundburst
//
//  Zoom-style microphone level panel: horizontal bar graph, raw input (no modulation).
//

import SwiftUI

struct LevelMeterView: View {
    @ObservedObject var monitor: AudioLevelMonitor

    private let segmentCount = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Microphone")
                .font(.title2)
                .fontWeight(.semibold)
                .foregroundStyle(.primary)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    Text("Raw input level")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                // Horizontal bar graph: 10 segments, fill based on level (0–1).
                HStack(spacing: 4) {
                    ForEach(0..<segmentCount, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(segmentColor(for: index))
                            .frame(maxWidth: .infinity)
                            .frame(height: 22)
                    }
                }
                .animation(.easeOut(duration: 0.08), value: filledCount())
            }

            Text("No modulation — this is your in-room volume at the mic.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(24)
        .frame(width: 340, alignment: .leading)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func filledCount() -> Int {
        min(segmentCount, Int(monitor.level * Float(segmentCount) + 0.5))
    }

    /// Bar is a linear 1–10 meter: segments 1–4 green, 5–7 orange, 8–10 red (so red only at high level).
    private func segmentColor(for index: Int) -> Color {
        let filled = filledCount()
        if index >= filled {
            return Color(nsColor: .quaternaryLabelColor)
        }
        // Color by position on the bar, not by current zone.
        if index < 4 { return Color.green }
        if index < 7 { return Color.orange }
        return Color.red
    }
}
