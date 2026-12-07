import Foundation
import CoreML
import KokoroTTS

enum TTSError: LocalizedError {
    case notLoaded
    var errorDescription: String? { "Voice model is not loaded." }
}

/// Wraps the on-device Kokoro model. Output is 24 kHz mono Float PCM.
///
/// API verified against soniqo/speech-swift `Sources/KokoroTTS/KokoroTTS.swift`:
/// - `static func fromPretrained(modelId:voice:cacheDir:offlineMode:computeUnits:downloadOptions:warmUp:progressHandler:) async throws -> KokoroTTSModel`
/// - `func synthesize(text:voice:language:speed:) throws -> [Float]` (chunks long text internally)
/// - `var availableVoices: [String]`, `static let outputSampleRate = 24000`, `static let defaultVoice = "af_heart"`
///
/// The model (~320 MB) is downloaded once into Application Support (iOS may purge `Caches`, which would force
/// a re-download). After the first successful load it is loaded in the package's offline mode: no network at all.
actor TTSEngine {
    static let sampleRate = Double(KokoroTTSModel.outputSampleRate)
    static let fallbackVoice = KokoroTTSModel.defaultVoice

    private static let installedKey = "kokoroModelInstalled"

    /// True once the voice has been downloaded and loaded successfully at least once.
    static var isInstalled: Bool { UserDefaults.standard.bool(forKey: installedKey) }

    /// One shared engine: the loaded model stays in memory between sessions, so the second session starts instantly.
    static let shared = TTSEngine()

    private var model: KokoroTTSModel?

    /// Downloads the model on first launch (needs internet once), then loads it from disk without touching the network.
    /// `progress` receives (0...1, status text) from the package's loader.
    func load(progress: (@Sendable (Double, String) -> Void)? = nil) async throws {
        guard model == nil else { return }

        #if targetEnvironment(simulator)
        // The simulator cannot build the Kokoro CoreML execution plan with ANE/GPU (error -14); use CPU.
        let units: MLComputeUnits = .cpuOnly
        #else
        let units: MLComputeUnits = .all
        #endif

        let directory = try Self.prepareModelDirectory()

        if Self.isInstalled {
            do {
                model = try await KokoroTTSModel.fromPretrained(cacheDir: directory, offlineMode: true,
                                                                computeUnits: units, progressHandler: progress)
                return
            } catch {
                // Files were purged or are incomplete: fall back to a normal (online) load below.
                UserDefaults.standard.set(false, forKey: Self.installedKey)
            }
        }

        model = try await KokoroTTSModel.fromPretrained(cacheDir: directory, computeUnits: units,
                                                        progressHandler: progress)
        UserDefaults.standard.set(true, forKey: Self.installedKey)
    }

    /// `speed` is Kokoro's native speaking rate (1.0 = normal). The app keeps it at 1.0
    /// and slows playback with AVAudioUnitTimePitch instead.
    func synthesize(_ text: String, voice: String, speed: Float = 1.0) throws -> [Float] {
        guard let model else { throw TTSError.notLoaded }
        // An unknown voice throws `AudioModelError.voiceNotFound`; pick a known one up front
        // instead of catching every error and synthesizing twice.
        let resolvedVoice = model.availableVoices.contains(voice) ? voice : Self.fallbackVoice
        return try model.synthesize(text: text, voice: resolvedVoice, language: "en", speed: speed)
    }

    // MARK: Storage

    /// Application Support/KokoroModel, excluded from backups. Moves a copy that an earlier build downloaded
    /// into Caches so nobody downloads 320 MB twice.
    private static func prepareModelDirectory() throws -> URL {
        let fm = FileManager.default
        let support = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                 appropriateFor: nil, create: true)
        var directory = support.appendingPathComponent("KokoroModel", isDirectory: true)

        if !fm.fileExists(atPath: directory.path) {
            let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            let legacy = caches.appendingPathComponent("qwen3-speech/models/aufklarer/Kokoro-82M-CoreML", isDirectory: true)
            if fm.fileExists(atPath: legacy.appendingPathComponent("kokoro_5s.mlmodelc").path) {
                try? fm.moveItem(at: legacy, to: directory)
            }
        }
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)

        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? directory.setResourceValues(values)
        return directory
    }
}
