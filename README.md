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

In `AudioLevelMonitor.swift`: status color uses a blend of momentum + recent peak with hysteresis. Enter thresholds are **0.42** (orange) and **0.68** (red), while exit thresholds are lower (**0.33** and **0.56**) so brief pauses do not immediately reset to green.

## Tech

- **SwiftUI** + **AppDelegate** for a menu-bar-only app.
- **AVAudioEngine** for default input; level from RMS.
- **NSStatusItem** for the menu bar icon; **LevelMeterView** for the Zoom-style bar graph.
