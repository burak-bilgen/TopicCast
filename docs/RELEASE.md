# Release checklist

Done in the repo
- App icon (1024 px, `Sources/Assets.xcassets`), launch color, privacy manifest (`PrivacyInfo.xcprivacy`: no tracking, no data collected).
- `ITSAppUsesNonExemptEncryption = false` (only standard HTTPS to Wikipedia), version 1.0 (1), portrait only, background audio.
- File sharing and debug sample button are removed or DEBUG-only.
- Credits and license screen, Wikipedia (CC BY-SA 4.0) attribution while listening and after, Commons photo credit.

You must do
1. In Xcode set your Team under Signing (the project uses automatic signing, bundle id `com.burak.SleepNarrator`; change it if taken).
2. Decide the final app name (currently "Murmur", set in `project.yml` and the Home title) and rerun `xcodegen generate`.
3. Archive on a real iPhone 15 Pro or newer (Apple Intelligence needs it) and test: first-run voice download, a Walk and a Sleep session,
   lock screen and headphones, interruption by a call, airplane mode (replay from "Listen again" must still work).
4. App Store Connect: privacy nutrition label "Data Not Collected"; age rating 4+ (generated text, no user content shared);
   review notes: "Requires a device with Apple Intelligence turned on. First launch downloads a 320 MB speech model."
5. Screenshots (6.9 inch), description, keywords. Mention it needs Apple Intelligence so reviewers on unsupported devices are not surprised.
6. Check the Apple developer terms for Foundation Models output before charging money (not verified here), and have the
   CC BY-SA question (retold Wikipedia text inside paid content) reviewed. Not legal advice.

Known limits
- Devices without Apple Intelligence cannot generate new sessions; saved sessions still replay.
- Wikipedia needs internet at session start; offline it falls back to improvised (less factual) narration.
- Not tested on a physical device in this session.
