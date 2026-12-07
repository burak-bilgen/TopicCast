# Sleep Narrator (Murmur)

An iOS app that tells you about any topic in a calm voice. Type a topic, pick a length, and the text is written and spoken on your device.

> Prototype. Not yet tested on a physical device.

## Features

- **Three listening modes:** Sleep, Unwind and Walk, with a default picked by time of day
- **On-device writing** with Apple Foundation Models, grounded in Wikipedia articles
- **On-device voice** with Kokoro TTS (three voices)
- **Winding down:** speech gradually slows and fades out at the end
- **History:** replay finished sessions offline
- **Generated cover art** for every topic
- Playback speed control, audio-only screen, background audio

## How it works

1. **Plan:** the on-device model picks a title, a length and the articles to use.
2. **Gather:** article text is fetched from Wikipedia and split into chunks.
3. **Narrate:** each chunk is retold calmly and passes a quality check.
4. **Speak:** Kokoro synthesizes the audio, which is played as it is produced.

## Requirements

- iOS 26 or later
- A device with Apple Intelligence turned on (iPhone 15 Pro or newer) to create new sessions
- Internet on first launch to download the voice model (about 320 MB), and for Wikipedia
- Xcode 26

## Getting started

```bash
brew install xcodegen
```

```bash
xcodegen generate
```

```bash
open SleepNarrator.xcodeproj
```

In Xcode, choose your team under Signing & Capabilities, then run.

## Project layout

| Path | Contents |
|---|---|
| `Sources/` | Swift source, assets, privacy manifest |
| `docs/` | [Roadmap](docs/ROADMAP.md) and [release checklist](docs/RELEASE.md) |
| `samples/` | Sample narration text, audio and timing report |
| `project.yml` | XcodeGen project definition |

## Credits

- Voice: [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M) by hexgrad (Apache 2.0)
- Speech engine: [speech-swift](https://github.com/soniqo/speech-swift) by soniqo (Apache 2.0)
- Source text: Wikipedia ([CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/))

Narration is AI-generated and can contain mistakes.
