# TopicCast: design critique, roadmap, feature list

## Why the old design looked generic
- Purple/blue gradient background with twinkling stars, glass pills and glowing orbs: the default "AI app" look.
- Cards were gradient rectangles with an SF Symbol in the corner. Every card looked the same.
- No typographic hierarchy, no sense of place, same layout in every mode.
- Animation was decoration (pulses, drifting blobs), not tied to what the app does.

## Art direction now
- Editorial and quiet. Flat ink backgrounds with film grain, one muted accent per mode (moonlight butter, sage, terracotta).
- System serif (New York) for voice and titles, small monospaced caps for metadata. No gradients on UI chrome.
- Every topic gets its own generated cover (layered hills, contour lines or tides, seeded by the topic). Covers are the only
  decoration, so they carry the identity. The same art is the full-screen backdrop while listening.
- Real photo from Wikipedia (free licenses only, credited) replaces the art when the topic has one.

## Animation, screen by screen
| Screen | Motion |
|---|---|
| Home | Greeting and title reveal line by line. Placeholder types example topics. Mode tabs share a sliding underline. Covers tilt and scale as they scroll past. Begin bar rises with a spring only when there is a topic. Selected cover lifts. |
| Cover to player | Native zoom transition from the cover you tapped into the player. |
| Preparing | Four steps (plan, sources, voice, first words) tick off with drawn checkmarks while the cover art slowly sharpens from blur. |
| Player | Cover art drifts in parallax layers. Current sentence slides in and brightens, past lines dim and rise. Play/pause morphs. Controls fade away after a few seconds. Sleep mode darkens over time. |
| Finish | Art fades to ink, closing line settles in, stats count up. |
| Reduce Motion | All drifting and parallax stops. |

## Features
Shipped in this pass:
1. Three listening modes (Sleep, Unwind, Walk), default picked by time of day.
2. History: every finished session is saved with its text. "Listen again" works offline, with no model run.
3. Playback speed (0.85x to 1.3x).
4. Text on or off (audio-only screen).
5. Voice setup card: download the voice on purpose, on Wi-Fi, before the first session.
6. Voice and mode are remembered.
7. Free pictures: procedural covers always, Wikipedia photo when available. Image Playground is no longer needed.
8. Friendly failures: retry button, Apple Intelligence explanation with a Settings shortcut, offline fallback note.
9. Credits and license screen, Wikipedia attribution while listening and on the finish screen.
10. Release files: app icon, privacy manifest, export compliance key, version numbers, release checklist.

Later (not started): download-and-keep audio for offline walks, Shortcuts/Siri ("tell me about Rome"), home-screen widget,
more voices and languages, subscription (RevenueCat), podcast-style multi-voice mode, unit tests for the quality gate.
