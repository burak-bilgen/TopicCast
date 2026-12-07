import Foundation

/// One finished (or ended) session with its full text, so it can be replayed offline without the model.
struct SavedSession: Codable, Identifiable, Equatable {
    struct Segment: Codable, Equatable {
        let chapter: String
        let text: String
    }

    var id = UUID()
    let topic: String
    let modeRaw: String
    let title: String
    let minutes: Int
    let date: Date
    let sources: [String]
    let isGrounded: Bool
    let segments: [Segment]

    var mode: ListenMode { ListenMode(rawValue: modeRaw) ?? .sleep }
    var wordCount: Int { segments.reduce(0) { $0 + $1.text.split(whereSeparator: \.isWhitespace).count } }
}

/// History of sessions, stored as one small JSON file in Application Support.
@MainActor
final class SessionStore: ObservableObject {
    static let shared = SessionStore()
    @Published private(set) var sessions: [SavedSession] = []

    private let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("sessions.json")
    }()

    private init() {
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([SavedSession].self, from: data) {
            sessions = decoded
        }
    }

    func add(_ session: SavedSession) {
        sessions.removeAll { $0.topic == session.topic && $0.modeRaw == session.modeRaw }
        sessions.insert(session, at: 0)
        if sessions.count > 40 { sessions.removeLast(sessions.count - 40) }
        persist()
    }

    func remove(_ session: SavedSession) {
        sessions.removeAll { $0.id == session.id }
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(sessions) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
