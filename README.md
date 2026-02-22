# Soundburst

A **menu bar app** for macOS that shows how loud you’re speaking **in the room** using your microphone. The icon turns **green → orange → red** so you can keep your volume comfortable and avoid straining your voice on long calls.

- **Raw volume only** — measures your mic input level (RMS). No recording, no sending data anywhere, no VOIP processing.
- **Green** = comfortable (bars 1–4)
- **Orange** = getting loud (bars 5–7)
- **Red** = too loud (bars 8–10). Stay in green to avoid straining your voice.

## How to run

1. Open **Soundburst.xcodeproj** in Xcode (from the Soundburst folder).
2. Select the **Soundburst** scheme and your Mac as the run destination.
3. Press **Run** (⌘R).
4. Grant **microphone** access when prompted.
5. The app appears in the **menu bar** as **Soundburst**. It does not show in the Dock.
6. Click the icon for the menu; use **Show input level…** for the bar graph, **Quit** to exit.

## Thresholds

In `AudioLevelMonitor.swift`: bar scale uses **0.4** (orange) and **0.7** (red). Adjust **gain** (e.g. 24) and thresholds to match your mic.

## Tech

- **SwiftUI** + **AppDelegate** for a menu-bar-only app.
- **AVAudioEngine** for default input; level from RMS.
- **NSStatusItem** for the menu bar icon; **LevelMeterView** for the Zoom-style bar graph.
