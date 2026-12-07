import Foundation
import AVFoundation
import MediaPlayer

/// Plays queued speech buffers, slows the voice down over time, and fades out at the end.
@MainActor
final class SleepAudio {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private let format = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                       sampleRate: TTSEngine.sampleRate,
                                       channels: 1,
                                       interleaved: false)!

    private(set) var pendingBuffers = 0
    /// Rough wall-clock seconds of audio already queued (accounts for slowdown and pauses).
    private(set) var queuedWallSeconds: TimeInterval = 0
    private(set) var targetSeconds: TimeInterval = 0
    private(set) var isPaused = false

    var fadeSeconds: TimeInterval = 90
    var startRate: Float = 0.92
    var endRate: Float = 0.72
    var pauseBase: TimeInterval = 0.8
    /// Listener-chosen speed multiplier (0.85 to 1.3).
    var userSpeed: Float = 1
    var pauseGrowth: TimeInterval = 1.6

    func configure(for mode: ListenMode) {
        fadeSeconds = mode.fadeSeconds
        startRate = mode.startRate
        endRate = mode.endRate
        pauseBase = mode.pauseBase
        pauseGrowth = mode.pauseGrowth
    }

    var onTick: ((TimeInterval) -> Void)?
    var onFinished: (() -> Void)?
    /// Called with the index of the sentence (as passed to `enqueue(text:)`) that is being spoken now.
    var onLine: ((Int) -> Void)?

    private var timer: Timer?
    private var startDate: Date?
    private var pausedAt: Date?
    private var pausedTotal: TimeInterval = 0
    private var finished = false
    private var nowPlayingTitle = ""
    private var scheduledFrames: AVAudioFramePosition = 0
    private var lineStarts: [AVAudioFramePosition] = []
    private var lastLine = -1
    private var interruptionObserver: NSObjectProtocol?
    private var pausedByInterruption = false
    private var remoteTargets: [(MPRemoteCommand, Any)] = []

    var elapsed: TimeInterval {
        guard let startDate else { return 0 }
        let reference = pausedAt ?? Date()
        return max(0, reference.timeIntervalSince(startDate) - pausedTotal)
    }

    // MARK: Setup

    func prepare(title: String) throws {
        guard !finished else { return }
        nowPlayingTitle = title
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .spokenAudio, options: [])
        try session.setActive(true)

        engine.attach(player)
        engine.attach(timePitch)
        engine.connect(player, to: timePitch, format: format)
        engine.connect(timePitch, to: engine.mainMixerNode, format: format)
        timePitch.rate = startRate
        engine.mainMixerNode.outputVolume = 1.0
        engine.prepare()
        try engine.start()

        setupRemoteCommands()
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil, queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let shouldResume = AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume)
            Task { @MainActor in
                guard let self, !self.finished else { return }
                if type == .began {
                    // Phone call, alarm, Siri: pause, remember that we did it (not the user).
                    if !self.isPaused {
                        self.pausedByInterruption = true
                        self.pause()
                    }
                } else if self.pausedByInterruption, shouldResume {
                    self.pausedByInterruption = false
                    try? AVAudioSession.sharedInstance().setActive(true)
                    if !self.engine.isRunning { try? self.engine.start() }
                    self.resume()
                } else {
                    self.pausedByInterruption = false
                }
            }
        }
    }

    func play(targetSeconds: TimeInterval) {
        guard !finished, timer == nil else { return }
        self.targetSeconds = targetSeconds
        startDate = Date()
        player.play()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        updateNowPlaying()
    }

    // MARK: Queueing

    /// Queue speech followed by a pause. Pause grows as the night goes on.
    func enqueue(samples: [Float], pauseAfter: TimeInterval, text: String? = nil) {
        guard !finished else { return }
        if text != nil { lineStarts.append(scheduledFrames) }
        schedule(makeBuffer(samples: samples))
        queuedWallSeconds += (Double(samples.count) / TTSEngine.sampleRate) / Double(currentRate(progressFromQueue: true))
        if pauseAfter > 0 {
            let count = Int(pauseAfter * TTSEngine.sampleRate)
            schedule(makeBuffer(samples: [Float](repeating: 0, count: count)))
            queuedWallSeconds += pauseAfter
        }
    }

    /// Pause length used between sentences, based on how far through the session the queue is.
    func pauseForQueuedProgress() -> TimeInterval {
        guard targetSeconds > 0 else { return pauseBase }
        let progress = min(1, queuedWallSeconds / targetSeconds)
        return pauseBase + pauseGrowth * progress
    }

    func waitForRoom(maxPending: Int = 6) async {
        while pendingBuffers > maxPending, !finished {
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
    }

    func waitUntilDrained() async {
        while pendingBuffers > 0, !finished {
            try? await Task.sleep(nanoseconds: 400_000_000)
        }
    }

    // MARK: Controls

    func pause() {
        guard !isPaused, !finished else { return }
        isPaused = true
        pausedAt = Date()
        player.pause()
        updateNowPlaying()
    }

    func resume() {
        guard isPaused, !finished else { return }
        if let pausedAt { pausedTotal += Date().timeIntervalSince(pausedAt) }
        pausedAt = nil
        isPaused = false
        player.play()
        updateNowPlaying()
    }

    func stop() {
        guard !finished else { return }
        finished = true
        timer?.invalidate()
        timer = nil
        if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) }
        interruptionObserver = nil
        for (command, token) in remoteTargets { command.removeTarget(token) }
        remoteTargets = []
        player.stop()
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        onFinished?()
    }

    // MARK: Internals

    /// Maps the player's position (in source samples, before the time-pitch slowdown) to a sentence index.
    private func updateLine() {
        guard player.isPlaying, let nodeTime = player.lastRenderTime,
              let playerTime = player.playerTime(forNodeTime: nodeTime) else { return }
        let played = playerTime.sampleTime
        var index = lastLine
        while index + 1 < lineStarts.count, lineStarts[index + 1] <= played { index += 1 }
        if index != lastLine {
            lastLine = index
            onLine?(index)
        }
    }

    private func tick() {
        guard !finished, !isPaused else { return }
        updateLine()
        let t = elapsed
        let progress = targetSeconds > 0 ? min(1, t / targetSeconds) : 0
        timePitch.rate = max(0.5, min(2, (startRate + (endRate - startRate) * Float(progress)) * userSpeed))

        let remaining = targetSeconds - t
        if fadeSeconds > 0, remaining <= fadeSeconds {
            let volume = max(0, Float(remaining / fadeSeconds))
            engine.mainMixerNode.outputVolume = volume
        }
        onTick?(t)
        if remaining <= 0 {
            stop()
        }
    }

    private func currentRate(progressFromQueue: Bool) -> Float {
        guard targetSeconds > 0 else { return startRate }
        let progress = Float(min(1, queuedWallSeconds / targetSeconds))
        return startRate + (endRate - startRate) * progress
    }

    private func schedule(_ buffer: AVAudioPCMBuffer) {
        pendingBuffers += 1
        scheduledFrames += AVAudioFramePosition(buffer.frameLength)
        player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in self?.pendingBuffers -= 1 }
        }
    }

    private func makeBuffer(samples: [Float]) -> AVAudioPCMBuffer {
        let frames = AVAudioFrameCount(samples.count)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: max(frames, 1))!
        buffer.frameLength = frames
        if frames > 0, let channel = buffer.floatChannelData?[0] {
            samples.withUnsafeBufferPointer { src in
                channel.update(from: src.baseAddress!, count: samples.count)
            }
        }
        return buffer
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        let play = center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        let pause = center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        remoteTargets = [(center.playCommand, play), (center.pauseCommand, pause)]
    }

    private func updateNowPlaying() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: nowPlayingTitle,
            MPMediaItemPropertyArtist: "Sleep Narrator",
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPMediaItemPropertyPlaybackDuration: targetSeconds,
            MPNowPlayingInfoPropertyPlaybackRate: isPaused ? 0.0 : 1.0
        ]
    }
}
