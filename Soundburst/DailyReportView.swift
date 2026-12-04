//
//  DailyReportView.swift
//  Soundburst
//
//  Today's report: how long you spent green / orange / red while talking,
//  plus time that couldn't be counted because speakers were playing.
//

import SwiftUI

struct DailyReportView: View {
    @ObservedObject var monitor: AudioLevelMonitor

    private var stats: DailyStats { monitor.today }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Today")
                    .font(.title2)
                    .fontWeight(.semibold)
                Text(Date.now, format: .dateTime.weekday(.wide).month(.wide).day())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if stats.speaking >= 60 {
                Text("You talked for \(Self.duration(stats.speaking))")
                    .font(.headline)

                bar

                VStack(alignment: .leading, spacing: 6) {
                    row("Comfortable", color: .green, time: stats.green)
                    row("Getting loud", color: .orange, time: stats.orange)
                    row("Too loud", color: .red, time: stats.red)
                }
            }

            Text(stats.quip)
                .font(.callout)
                .italic()
                .fixedSize(horizontal: false, vertical: true)

            if stats.speakerAudio >= 60 {
                Text("For \(Self.duration(stats.speakerAudio)), audio was playing through your speakers while the mic heard sound. Soundburst can't tell that apart from your voice, so it isn't counted above. Headphones fix this.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("Counts only time the mic heard sound. Resets at midnight. Stays on this Mac.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(24)
        .frame(width: 380, alignment: .leading)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var bar: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                segment(.green, stats.share(of: stats.green), geo.size.width)
                segment(.orange, stats.share(of: stats.orange), geo.size.width)
                segment(.red, stats.share(of: stats.red), geo.size.width)
            }
        }
        .frame(height: 14)
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    @ViewBuilder
    private func segment(_ color: Color, _ share: Double, _ width: CGFloat) -> some View {
        if share > 0 {
            color.frame(width: max(2, width * share))
        }
    }

    private func row(_ label: String, color: Color, time: TimeInterval) -> some View {
        HStack {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
            Spacer()
            Text(Self.duration(time))
                .monospacedDigit()
            Text("\(Int((stats.share(of: time) * 100).rounded()))%")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 40, alignment: .trailing)
        }
        .font(.callout)
    }

    /// Under 10 minutes, show seconds so small amounts are visible ("52s", "4m 20s");
    /// from 10 minutes on, hours and minutes ("12m", "1h 12m").
    static func duration(_ seconds: TimeInterval) -> String {
        let whole = max(0, Int(seconds))
        if whole < 60 { return "\(whole)s" }
        if whole < 600 {
            let minutes = whole / 60, rest = whole % 60
            return rest == 0 ? "\(minutes)m" : "\(minutes)m \(rest)s"
        }
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: seconds) ?? "\(Int(seconds / 60)) min"
    }
}
