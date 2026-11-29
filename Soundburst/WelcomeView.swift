//
//  WelcomeView.swift
//  Soundburst
//
//  First-run welcome: what the colors mean, the privacy promise, and how to get
//  accurate readings. Shown before macOS asks for microphone access.
//  Reopenable from the menu (Privacy & Tips…).
//

import SwiftUI

enum WelcomeStore {
    private static let key = "hasSeenWelcome"
    static var hasSeenWelcome: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

struct WelcomeView: View {
    /// First run: ends with "Continue" (which triggers the mic prompt). Later: just "Done".
    let isFirstRun: Bool
    var onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(isFirstRun ? "Welcome to Soundburst" : "Privacy & Tips")
                    .font(.title2)
                    .fontWeight(.semibold)
                Text("A gentle nudge in your menu bar when your voice gets loud.")
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 14) {
                legend(.green, "Comfortable")
                legend(.orange, "Getting loud")
                legend(.red, "Too loud")
            }

            VStack(alignment: .leading, spacing: 14) {
                point(title: "Private by design",
                      text: "Soundburst only measures how loud your microphone is. It never records, saves or uploads audio, and it doesn't have permission to connect to the internet.")
                point(title: "Your data stays on this Mac",
                      text: "Calibration and daily totals are stored locally. No accounts, no analytics.")
                point(title: "Best with headphones",
                      text: "Speakers playing a call or video can reach the mic and be counted as your voice. People talking nearby can affect readings too.")
            }

            HStack {
                if isFirstRun {
                    Text("Next, macOS will ask for microphone access.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(isFirstRun ? "Continue" : "Done", action: onContinue)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 440, alignment: .leading)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func legend(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(label).font(.callout)
        }
    }

    private func point(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).fontWeight(.medium)
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
