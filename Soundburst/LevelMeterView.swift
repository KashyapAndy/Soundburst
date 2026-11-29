//
//  LevelMeterView.swift
//  Soundburst
//
//  Speaking level panel: horizontal bar graph driven by the same value and color
//  as the menu bar icon.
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
                    Text(monitor.issue?.message ?? "Speaking level")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                // Horizontal bar graph: 10 segments, filled in the current menu bar color.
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

            Text("Smoothed over the last few seconds — the same reading as the menu bar icon.")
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

    /// Filled segments use the menu bar color, so the bar and the icon always agree.
    private func segmentColor(for index: Int) -> Color {
        guard index < filledCount() else {
            return Color(nsColor: .quaternaryLabelColor)
        }
        switch monitor.volumeLevel {
        case .green:       return .green
        case .orange:      return .orange
        case .red:         return .red
        case .unavailable: return Color(nsColor: .quaternaryLabelColor)
        }
    }
}
