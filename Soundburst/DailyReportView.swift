//
//  DailyReportView.swift
//  Soundburst
//
//  The report: how long you spent green / orange / red while talking, today or
//  so far this week, month or year, plus time that couldn't be counted because
//  speakers were playing.
//

import SwiftUI

struct DailyReportView: View {
    @ObservedObject var monitor: AudioLevelMonitor
    @State private var period: ReportPeriod = .today

    var body: some View {
        ReportContent(
            period: $period,
            stats: monitor.total(for: period),
            firstDay: monitor.earlier[period]?.firstDay
        )
    }
}

struct ReportContent: View {
    @Binding var period: ReportPeriod
    let stats: DailyStats
    /// First day before today with data in this period; nil when there's only today.
    let firstDay: Date?

    private var title: String {
        period == .today ? "Today" : "This \(period.rawValue.lowercased())"
    }

    /// The days the total really covers, which can be less than the period for a new user.
    private var dates: String {
        guard period != .today, let firstDay else {
            return Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day())
        }
        return "\(firstDay.formatted(.dateTime.month(.wide).day())) to today"
    }

    private var footnote: String {
        period == .today
            ? "Counts only time the mic heard sound. Resets at midnight. Stays on this Mac."
            : "Counts only time the mic heard sound. Kept for about 13 months. Stays on this Mac."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("Period", selection: $period) {
                ForEach(ReportPeriod.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title2)
                    .fontWeight(.semibold)
                Text(dates)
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

            Text(stats.quip(for: period))
                .font(.callout)
                .italic()
                .fixedSize(horizontal: false, vertical: true)

            if stats.speakerAudio >= 60 {
                Text("For \(Self.duration(stats.speakerAudio)), audio was playing through your speakers while the mic heard sound. Soundburst can't tell that apart from your voice, so it isn't counted above. Headphones fix this.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(footnote)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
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
