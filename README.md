<div align="center">

<img src="Sources/Assets.xcassets/AppIcon.appiconset/icon-1024.png" width="128" alt="Murmur app icon">

# Murmur

**Pick any topic. Close your eyes. Listen.**

A calm narrator for sleeping, unwinding and walking, written and voiced right on your iPhone.

![iOS 26+](https://img.shields.io/badge/iOS-26%2B-black) ![SwiftUI](https://img.shields.io/badge/SwiftUI-orange) ![On-device AI](https://img.shields.io/badge/AI-on--device-7c6f9f)

</div>

---

The Fall of Rome, the deep ocean, a potter at the wheel: type what you are curious about, choose how long, and Murmur turns it into a session made for you.

## Why Murmur

### 🔒 Private by design
Writing and speech both run on your device. No account, no API key, no tracking, no data collected. The network is used only to download the voice once and to read Wikipedia.

### 📚 Grounded in real sources
Murmur does not just ask a model to make things up. It retells real Wikipedia articles, then checks each section for refusals, repetition and names or numbers that are not in the source. Sections that fail are rewritten or skipped.

### 🌙 Built to let you drift off
In Sleep mode the voice slows, pauses grow longer, sentences get softer and the sound fades away at the end. Distressing subjects are filtered out of source selection.

### ⚡ No waiting for the whole story
Sections are written just ahead of playback, so listening starts without generating the full session first.

### 🎨 A cover for every topic
Each topic gets its own generated artwork (hills, contour lines or tides). When the article has a freely licensed photo, it is shown with proper credit.

## Three ways to listen

| Mode | For |
|---|---|
| 🌙 **Sleep** | Slow, soft narration that fades out |
| 🍃 **Unwind** | A gentle break at the end of the day |
| 🚶 **Walk** | Something interesting for the road |

## Also in the box

- Three voices
- Playback speed from 0.85x to 1.3x
- Replay past sessions offline
- Background and lock screen audio
- Text view or audio-only screen
- Reduce Motion support

## Hear it

Listen to a [sample narration](samples/sample.wav) (about a minute, normal speed) and read the [timing report](samples/sample-report.txt): in that run, speech was synthesized about 4x faster than real time.

## Under the hood

```
Topic → Plan → Wikipedia → Chunk → Retell → Quality gate → Voice → Playback
```

SwiftUI · Apple Foundation Models · Kokoro TTS on Core ML ([speech-swift](https://github.com/soniqo/speech-swift)) · AVAudioEngine

## Run it

You need Xcode 26 and, to create new sessions, a device with Apple Intelligence (iPhone 15 Pro or newer). The first launch downloads a voice model of about 320 MB.

```bash
brew install xcodegen
```

```bash
xcodegen generate
```

```bash
open SleepNarrator.xcodeproj
```

Choose your team under Signing & Capabilities, then run.

## Status

Murmur is a working prototype heading toward release and has not yet been tested on a physical device. See the [roadmap](docs/ROADMAP.md) and [release checklist](docs/RELEASE.md).

## Credits

- Voice: [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M) by hexgrad (Apache 2.0)
- Speech engine: [speech-swift](https://github.com/soniqo/speech-swift) by soniqo (Apache 2.0)
- Source text: Wikipedia ([CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/))

Narration is AI-generated and can contain mistakes.
