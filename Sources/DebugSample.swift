import Foundation
import AVFoundation

/// Debug harness: writes a ~60 s narration sample to Documents so voice and text quality can be judged
/// without running the whole session. Also records how fast text generation and synthesis run.
///
/// Output (Documents/): `sample.wav` (16-bit, 24 kHz mono, played at normal speed),
/// `sample.txt` (the generated text) and `sample-report.txt` (timings).
/// The real app also slows playback to 0.92...0.72; to hear that on a Mac use `afplay -r 0.8 -q 1 sample.wav`.
@MainActor
final class SampleRunner: ObservableObject {
    @Published var status = ""
    @Published var running = false

    static var outputDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    func run(topic: String, voice: String, targetSeconds: Double = 60) async {
        guard !running else { return }
        running = true
        defer { running = false }
        do {
            try StoryWriter.checkAvailability()

            status = "Loading voice…"
            let tts = TTSEngine()
            let tLoad = Date()
            try await tts.load { fraction, text in
                Task { @MainActor in self.status = "Loading voice… \(Int(fraction * 100))% \(text)" }
            }
            let loadSeconds = Date().timeIntervalSince(tLoad)

            status = "Writing text…"
            let tWrite = Date()
            let engine = NarrationEngine()
            let night = try await engine.prepare(topic: topic, minutesOverride: nil, status: { _ in })
            guard !night.units.isEmpty else { throw WriterError.nothingToNarrate }
            let text = try await engine.debugNarrate(night: night, index: 0, topic: topic, tail: "").text
            let writeSeconds = Date().timeIntervalSince(tWrite)

            status = "Synthesizing…"
            var samples: [Float] = []
            let tSynth = Date()
            var spoken: [String] = []
            for (i, chunk) in TextTools.chunks(from: text).enumerated() {
                let part = try await tts.synthesize(chunk, voice: voice)
                samples += part
                spoken.append(chunk)
                let pause = 0.8 + 0.7 * min(1, Double(i) / 12)
                samples += [Float](repeating: 0, count: Int(pause * TTSEngine.sampleRate))
                if Double(samples.count) / TTSEngine.sampleRate >= targetSeconds { break }
            }
            let synthSeconds = Date().timeIntervalSince(tSynth)
            let audioSeconds = Double(samples.count) / TTSEngine.sampleRate

            let dir = Self.outputDirectory
            try writeWAV(samples, to: dir.appendingPathComponent("sample.wav"))
            try spoken.joined(separator: "\n").write(to: dir.appendingPathComponent("sample.txt"), atomically: true, encoding: .utf8)

            let words = text.split(separator: " ").count
            let report = """
            topic: \(topic)
            voice: \(voice)
            voice load: \(String(format: "%.1f", loadSeconds)) s
            text: \(words) words in \(String(format: "%.1f", writeSeconds)) s
            synthesis: \(String(format: "%.1f", audioSeconds)) s of audio (incl. pauses) in \(String(format: "%.1f", synthSeconds)) s
            real-time factor (synthesis time / audio time): \(String(format: "%.2f", synthSeconds / max(audioSeconds, 0.001))) (must stay well below 1.0)
            """
            try report.write(to: dir.appendingPathComponent("sample-report.txt"), atomically: true, encoding: .utf8)
            print("SAMPLE DONE \(dir.path)\n\(report)")
            status = "Done: \(Int(audioSeconds)) s sample saved to Documents (sample.wav)."
        } catch {
            status = "Sample failed: \(error.localizedDescription)"
            print("SAMPLE FAILED \(error)")
        }
    }

    /// Text only (no voice): runs the real engine and dumps plan, sources and a few narrated sections with
    /// their source text and a grounding score, so quality can be judged by reading.
    func dumpText(topic: String, fileName: String) async {
        do {
            try StoryWriter.checkAvailability()
            let engine = NarrationEngine()
            let started = Date()
            let night = try await engine.prepare(topic: topic, minutesOverride: nil, status: { _ in })
            let prepSeconds = Date().timeIntervalSince(started)
            var out = "TOPIC: \(topic)\n"
            out += "PLAN: \(night.plan.title) | \(night.plan.minutes) min | grounded: \(night.plan.isGrounded)\n"
            out += "MODEL-PROPOSED ARTICLES: \(night.plan.articleTitles)\nUSED SOURCES: \(night.plan.sources)\n"
            out += "UNITS: \(night.units.count) | prepare took \(String(format: "%.1f", prepSeconds)) s\n"

            let last = night.units.count - 1
            let picks = Array(Set([0, 1, 2, last / 2, max(last - 1, 0)])).sorted().filter { $0 <= last }
            var tail = ""
            for index in picks {
                let t0 = Date()
                let (text, source) = try await engine.debugNarrate(night: night, index: index, topic: topic, tail: tail)
                tail = TextTools.tail(of: text)
                out += "\n=== unit \(index) (\(String(format: "%.1f", Date().timeIntervalSince(t0))) s) ===\n"
                if let source {
                    let ratio = QualityGate.ungroundedRatio(narration: text, source: source)
                    out += "SOURCE (\(source.split(separator: " ").count) words):\n\(source)\n\n"
                    out += "NARRATION (\(text.split(separator: " ").count) words, ungrounded \(String(format: "%.2f", ratio))):\n\(text)\n"
                } else {
                    out += "NARRATION (imagined, \(text.split(separator: " ").count) words):\n\(text)\n"
                }
            }
            try out.write(to: Self.outputDirectory.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
            print("TEXT DONE \(fileName)")
        } catch {
            print("TEXT FAILED \(error)")
            try? "FAILED: \(error)".write(to: Self.outputDirectory.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
        }
    }

    private func writeWAV(_ samples: [Float], to url: URL) throws {
        try? FileManager.default.removeItem(at: url)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: TTSEngine.sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings,
                                   commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = file.processingFormat
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { src in
            buffer.floatChannelData![0].update(from: src.baseAddress!, count: samples.count)
        }
        try file.write(from: buffer)
    }
}
