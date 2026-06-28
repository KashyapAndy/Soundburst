# Soundburst

A lightweight macOS menu-bar app that monitors your microphone volume in real time. A glanceable green / orange / red icon tells you whether your voice is at a comfortable level — no recording, no data leaves the device.

> Built to solve a real problem: voice strain on back-to-back calls, with zero friction.

---

## How it works

The icon in your menu bar reflects your current mic level:

| Color | Meaning |
|---|---|
| Green | Good — comfortable speaking volume |
| Orange | Loud — consider backing off |
| Red | Too loud — risk of voice strain or distortion |

Soundburst uses momentum + peak hysteresis so the icon doesn't flicker during brief pauses or breathing. It reads your microphone in real time but never records audio or sends any data anywhere.

---

## Stack

- **Swift** + **SwiftUI** — menu-bar-only app via `AppDelegate`
- **AVAudioEngine** — measures mic RMS in real time
- macOS 13+ (Ventura and later)

---

## Installation

> No App Store listing — build from source.

1. Clone the repo
2. Open `Soundburst.xcodeproj` in Xcode
3. Build and run (Cmd+R)
4. The app lives entirely in your menu bar — no dock icon

---

## Privacy

Soundburst does not record audio. It reads the microphone level only to compute a volume reading, which is displayed locally. No data is stored, logged, or transmitted.

---

## Why I built this

I was on 6-8 hours of calls a day and kept losing my voice. I wanted a passive, at-a-glance signal in the corner of my screen — something that wouldn't interrupt my flow. Nothing I found did exactly this, so I built it.

---

## License

MIT
