import Foundation
import SwiftUI
import UIKit

enum SessionPhase: Equatable {
    case idle
    case preparing
    case playing
    case finished
    case failed(String)
}

struct VoiceOption: Identifiable, Hashable {
    var id: String { code }
    let code: String
    let label: String
    let detail: String

    static let all: [VoiceOption] = [
        VoiceOption(code: "af_heart", label: "Heart", detail: "US, warm"),
        VoiceOption(code: "bf_alice", label: "Alice", detail: "UK, soft"),
        VoiceOption(code: "am_puck", label: "Puck", detail: "US, male")
    ]
}

/// Which preparation steps are done (shown as a checklist while the session starts).
struct PrepProgress: Equatable {
    var plan = false
    var sources = false
    var voice = false
    var words = false
}

@MainActor
final class SessionController: ObservableObject {
    @Published var phase: SessionPhase = .idle
    @Published var status = ""
    @Published var downloadFraction: Double = 0
    @Published var prep = PrepProgress()
    @Published var plan: NightPlan?
    @Published var sectionTitle = ""
    @Published var elapsed: TimeInterval = 0
    @Published var targetSeconds: TimeInterval = 0
    @Published var isPaused = false
    /// Every sentence queued so far, in order. `currentLine` indexes into it (lyrics).
    @Published var lines: [String] = []
    @Published var currentLine = 0
    @Published var photo: UIImage?
    @Published var photoCredit = ""
    @Published var speed: Float = 1
    @Published private(set) var chapterCount = 0

    private let audio = PlaybackEngine()
    private let tts = TTSEngine.shared
    private var engine = NarrationEngine()
    private(set) var mode: ListenMode = .sleep
    private var task: Task<Void, Never>?
    private var photoTask: Task<Void, Never>?
    private var cancelled = false
    private var playbackStarted = false
    private var voiceStatus: String?
    private var prepareStatus = "Planning your session…"
    private var recorded: [SavedSession.Segment] = []
    private var topic = ""
    private var saved = false

    /// `minutesOverride` nil = let the narrator suggest the length. `replay` plays saved text without the model.
    func start(topic: String, minutesOverride: Int?, voice: String, mode: ListenMode = .sleep, replay: SavedSession? = nil) {
        guard task == nil else { return }
        self.mode = mode
        self.topic = topic
        engine = NarrationEngine(mode: mode)
        audio.configure(for: mode)
        cancelled = false
        task = Task { await run(topic: topic, minutesOverride: minutesOverride, voice: voice, replay: replay) }
    }

    func togglePause() {
        if audio.isPaused { audio.resume() } else { audio.pause() }
        isPaused = audio.isPaused
    }

    func setSpeed(_ value: Float) {
        speed = value
        audio.userSpeed = value
    }

    func stop() {
        cancelled = true
        task?.cancel()
        photoTask?.cancel()
        engine.cancel()
        audio.stop()
        saveIfWorthIt()
        if case .failed = phase { return }
        phase = .finished
    }

    private func saveIfWorthIt() {
        guard !saved, recorded.count >= 3, let plan else { return }
        saved = true
        SessionStore.shared.add(SavedSession(topic: topic, modeRaw: mode.rawValue, title: plan.title,
                                             minutes: plan.minutes, date: Date(), sources: plan.sources,
                                             isGrounded: plan.isGrounded, segments: recorded))
    }

    private func refreshStatus() {
        guard phase == .preparing else { return }
        status = voiceStatus ?? prepareStatus
    }

    private func run(topic: String, minutesOverride: Int?, voice: String, replay: SavedSession?) async {
        do {
            if replay == nil { try StoryWriter.checkAvailability() }

            phase = .preparing
            refreshStatus()

            var night: PreparedNight?
            var prepared: Task<PreparedNight, Never>?
            if replay == nil {
                // Planning and gathering real sources do not depend on the voice: do both at once.
                let sink: @Sendable (String) -> Void = { [weak self] text in
                    Task { @MainActor in
                        self?.prepareStatus = text
                        if text.hasPrefix("Gathering") || text.hasPrefix("Could not") { self?.prep.plan = true }
                        self?.refreshStatus()
                    }
                }
                let engine = self.engine
                prepared = Task { await engine.prepare(topic: topic, minutesOverride: minutesOverride, status: sink) }
            } else {
                prep.plan = true
                prep.sources = true
            }

            try await tts.load { [weak self] fraction, _ in
                Task { @MainActor in
                    guard let self, self.phase == .preparing else { return }
                    let clamped = max(0, min(1, fraction))
                    self.downloadFraction = clamped
                    self.voiceStatus = clamped >= 1 ? nil
                        : (TTSEngine.isInstalled ? "Waking the voice…"
                                                 : "Downloading the voice, once (about 300 MB): \(Int(clamped * 100))%")
                    self.refreshStatus()
                }
            }
            voiceStatus = nil
            prep.voice = true

            if let prepared {
                night = await prepared.value
                prep.plan = true
                prep.sources = true
                if cancelled { return }
                guard let night, !night.units.isEmpty else { throw WriterError.nothingToNarrate }
                plan = night.plan
                targetSeconds = TimeInterval(night.plan.minutes * 60)
            } else if let replay {
                plan = NightPlan(title: replay.title, minutes: replay.minutes, scene: "", sources: replay.sources,
                                 articleTitles: [])
                targetSeconds = min(TimeInterval(replay.minutes * 60), Double(replay.wordCount) * NarrationEngine.secondsPerWord)
            }
            if cancelled { return }
            if let plan, plan.isGrounded, let title = plan.sources.first { startPhoto(title: title) }
            prepareStatus = "First words…"
            refreshStatus()

            try audio.prepare(title: plan?.title ?? topic)
            audio.onTick = { [weak self] t in self?.elapsed = t }
            audio.onLine = { [weak self] index in self?.currentLine = index }
            audio.onFinished = { [weak self] in
                guard let self else { return }
                if case .failed = self.phase { return }
                self.saveIfWorthIt()
                self.phase = .finished
            }

            if let night { engine.start(night, topic: topic) }
            sectionTitle = mode == .walk ? "Setting off" : "Settling in"
            var reachedTarget = try await speak(mode.welcome(topic: topic), voice: voice)

            if let replay {
                recorded = replay.segments
                saved = true   // already in the library
                for segment in replay.segments where !reachedTarget && !cancelled {
                    sectionTitle = segment.chapter
                    chapterCount += 1
                    reachedTarget = try await speak(TextTools.chunks(from: segment.text), voice: voice)
                }
            } else {
                while !reachedTarget, !cancelled {
                    let segment: NarrationSegment?
                    do {
                        segment = try await engine.next()
                    } catch {
                        if playbackStarted { break }   // part-way through the night: wind down instead of failing
                        throw error
                    }
                    guard let segment else { break }
                    sectionTitle = segment.chapter
                    recorded.append(SavedSession.Segment(chapter: segment.chapter, text: segment.text))
                    chapterCount += 1
                    reachedTarget = try await speak(TextTools.chunks(from: segment.text), voice: voice)
                }
            }

            engine.cancel()
            if !cancelled { await audio.waitUntilDrained() }
            if !cancelled { audio.stop() }
        } catch {
            if cancelled { return }
            engine.cancel()
            audio.stop()
            phase = .failed(error.localizedDescription)
        }
    }

    /// Synthesizes and queues sentences. Returns true when the queued audio already covers the whole night.
    private func speak(_ sentences: [String], voice: String) async throws -> Bool {
        for sentence in sentences {
            if cancelled { return true }
            let samples = try await tts.synthesize(sentence, voice: voice)
            if cancelled { return true }
            lines.append(sentence)
            audio.enqueue(samples: samples, pauseAfter: audio.pauseForQueuedProgress(), text: sentence)

            if !playbackStarted {
                playbackStarted = true
                phase = .playing
                prep.words = true
                status = ""
                audio.play(targetSeconds: targetSeconds)
            }
            await audio.waitForRoom()
            if audio.queuedWallSeconds >= targetSeconds { return true }
        }
        return false
    }

    /// A real photo from the article, when it has a freely licensed one. The generated cover is always there underneath.
    private func startPhoto(title: String) {
        photoTask = Task { [weak self] in
            let result = await WikiClient().leadPhoto(for: title)
            guard let self, !Task.isCancelled, let result else { return }
            self.photoCredit = result.credit
            withAnimation(.easeInOut(duration: 2.5)) { self.photo = result.image }
        }
    }
}
