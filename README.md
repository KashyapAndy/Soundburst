# Soundburst

A gentle nudge in your menu bar when you get loud.

Soundburst is a lightweight macOS menu bar app that shows how loud you're speaking, calibrated to your own voice. A glanceable green / orange / red dot keeps your voice comfortable on back-to-back calls, in meetings and in open offices. It never records audio, and nothing leaves your Mac.

**Download:** [free on the Mac App Store](https://apps.apple.com/app/soundburst/id6843053609). Requires macOS 14 or later.
**Website:** [anirudhkashyap.io/soundburst](https://anirudhkashyap.io/soundburst/)

![The Soundburst dot in the menu bar going green, orange, red and back](AppStore/Screenshots/menubar-colors.gif)

> Built to solve a real problem: voice strain on back-to-back calls, with zero friction.

---

## How it works

| Color | Meaning |
|---|---|
| Green | Comfortable speaking volume |
| Orange | Getting loud, about 6 dB above your normal voice |
| Red | Too loud, about 12 dB above your normal voice |

- **Calibrated to your voice.** Read a short passage once and the thresholds are set relative to your own normal speaking level. Each microphone keeps its own calibration.
- **Ignores steady background noise.** A high-pass filter removes hum, and a noise-floor tracker removes fans, air conditioning and other steady sound.
- **Stable colors.** VU-style timing (about a quarter second to react) means a single loud syllable doesn't trigger orange. A 2-second hold keeps pauses from dropping the color, and red always steps down through orange.
- **Today's Report.** Time spent green, orange and red while talking, today or so far this week, month or year, with a one-line summary. Time when audio was playing through your speakers is counted separately, since the mic can't tell it apart from your voice.
- **First-run welcome** that explains privacy before macOS asks for microphone access, then guided calibration.
- **Microphone selection**, optional **Launch at Login**, and a live speaking-level window.

Headphones or a headset mic give the most accurate readings. Speaker audio and other people talking nearby reach the mic too; the menu shows a note while audio plays through your speakers.

App Store screenshots: [`AppStore/Screenshots/appstore`](AppStore/Screenshots/appstore).

---

## Privacy

Soundburst only measures loudness. Audio is processed in memory a few milliseconds at a time and discarded; it is never recorded, saved or uploaded. The app has no network entitlement, so it can't connect to the internet, and it has no accounts or analytics.

It stores, inside its own sandbox container on your Mac:

- your calibrated normal speaking level for each microphone and your chosen microphone (UserDefaults)
- talking totals per hour, kept for about 13 months, in `Library/Application Support/Soundburst/usage.json`: seconds in green, orange and red, plus seconds while speakers were playing. Totals only; no audio and no record of individual moments.

Full [privacy policy](https://anirudhkashyap.io/soundburst/privacy.html) and [support page](https://anirudhkashyap.io/soundburst/).

---

## Install

- **Mac App Store:** [download Soundburst](https://apps.apple.com/app/soundburst/id6843053609) (free).
- **From source:**
  1. Clone the repo and open `Soundburst.xcodeproj` in Xcode.
  2. Choose the **Soundburst** scheme and **My Mac**, then Build and Run (Cmd+R).
  3. The app lives in the menu bar; there's no Dock icon. Follow the welcome window, allow microphone access and calibrate.

---

## Project layout

```
Soundburst/
  SoundburstApp.swift, AppDelegate.swift   App entry; menu-bar-only (LSUIElement)
  StatusBarController.swift                Menu bar dot, menu, windows
  AudioLevelMonitor.swift                  AVAudioEngine tap, permissions, device changes, recording
  SignalProcessing.swift                   High-pass filter and noise-floor tracker
  LevelClassifier.swift                    VU-style envelope, thresholds, hysteresis, 2 s hold
  Calibration.swift                        Per-microphone normal level and gain
  DailyStats.swift, UsageHistory.swift     Talking totals and the hourly usage.json history
  ReportPeriod.swift                       Week, month and year totals for the report
  AudioDevices.swift, OutputActivity.swift Input device list, speaker detection (Core Audio)
  *View.swift                              Welcome, calibration, report and level windows (SwiftUI)
SoundburstTests/                           Unit tests (Swift Testing)
AppStore/
  listing.md, check_lengths.py             App Store listing text and length checker
  IconSource/                              Original artwork and make_icons.swift for the icon set
  Screenshots/appstore/                    2880x1800 screenshots submitted to the App Store
```

The audio and classification logic lives in plain types with no UI, so it's covered by unit tests.

---

## Development

Run the unit tests:

```bash
xcodebuild test -project Soundburst.xcodeproj -scheme Soundburst -destination 'platform=macOS' -only-testing:SoundburstTests
```

Regenerate the app icon set from the artwork:

```bash
swift AppStore/IconSource/make_icons.swift AppStore/IconSource/soundburst-artwork-1024.png Soundburst/Assets.xcassets/AppIcon.appiconset
```

Check the App Store listing against Apple's character limits:

```bash
python3 AppStore/check_lengths.py
```

**Releasing a build**

1. Bump `CURRENT_PROJECT_VERSION` (the build number); bump `MARKETING_VERSION` for a new version.
2. In Xcode, set the destination to **Any Mac (Apple Silicon, Intel)**, then Product → Archive.
3. In the Organizer: Validate App, then Distribute App → App Store Connect.
4. Test the processed build through TestFlight before submitting it.

Bundle ID: `io.anirudhkashyap.soundburst`.

---

## Why I built this

I was on 6-8 hours of calls a day and kept losing my voice. I wanted a passive, at-a-glance signal in the corner of my screen — something that wouldn't interrupt my flow. Nothing I found did exactly this, so I built it.

---

## License

MIT
