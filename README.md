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

- **Calibration:** read a short passage once and the colors are set relative to your own normal voice: orange at about +6 dB, red at about +12 dB. Each microphone keeps its own calibration.
- **Noise handling:** a high-pass filter removes hum, and a noise-floor tracker removes steady background noise such as fans or AC.
- **Stable colors:** loudness is measured with VU-style timing, about a quarter second to react, so a single loud syllable doesn't trigger orange. A 2-second hold keeps pauses from dropping the color, and red always steps down through orange.
- **Today's Report:** shows the time you spent in green, orange and red while talking, plus a summary line. Time when speakers were playing is counted separately.
- **Microphone selection** and an optional **Launch at Login**.

Use headphones or a headset mic for the best accuracy. Sound from the speakers and other people talking nearby can reach the mic.

---

## Stack

- **Swift** + **SwiftUI** + **AppKit**. The app lives only in the menu bar (`LSUIElement`).
- **AVAudioEngine** reads the mic, and **Core Audio** handles device selection and speaker detection.
- The loudness and classification logic lives in pure types (`LevelClassifier`, `Calibration`, `SignalProcessing`, `DailyStats`) and has unit tests.
- macOS 14+ (Sonoma and later)

---

## Installation

> No App Store listing — build from source.

1. Clone the repo
2. Open `Soundburst.xcodeproj` in Xcode
3. Build and run (Cmd+R)
4. The app lives entirely in your menu bar — no dock icon

---

## Privacy

Soundburst does not record audio. It reads the microphone level only to compute a volume reading, which is displayed locally. The app has no network entitlement, so it can't connect to the internet. The only things it stores are your calibration, your mic choice and your daily totals, all on your Mac. See the full [privacy policy](https://anirudhkashyap.io/soundburst/privacy.html) and the [support page](https://anirudhkashyap.io/soundburst/).

---

## Why I built this

I was on 6-8 hours of calls a day and kept losing my voice. I wanted a passive, at-a-glance signal in the corner of my screen — something that wouldn't interrupt my flow. Nothing I found did exactly this, so I built it.

---

## License

MIT
