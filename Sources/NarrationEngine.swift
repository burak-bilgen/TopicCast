import Foundation
import FoundationModels

/// One narrated section, ready to be spoken.
struct NarrationSegment {
    let text: String
    let chapter: String
    let index: Int
    let total: Int
}

/// What the engine will narrate: real source chunks when it could gather them, otherwise imagined sections.
struct PreparedNight {
    enum Unit {
        case source(SourceChunk)
        case imagined(SectionBrief)
    }
    var plan: NightPlan
    var units: [Unit]
}

/// The narration engine.
///
/// 1. **Plan** (on-device model): title, suggested length, a scene to picture, which real articles cover the topic.
/// 2. **Gather** real text (Wikipedia), verify the articles exist, pull related ones if more material is needed.
/// 3. **Chunk** it into clean, speakable parts and pick enough of them, evenly, for the chosen length.
/// 4. **Narrate**: the model retells one chunk at a time in a calm voice. Every result passes a quality gate
///    (no refusals, no repeats, no invented names or numbers) and is retried or skipped otherwise.
/// 5. **Prefetch**: sections are produced ahead of playback with a small bounded buffer, so the next one is
///    ready when the current one has been spoken, without writing a whole night in advance.
///
/// If the library cannot be reached or the topic has no usable article, it falls back to imagined narration.
final class NarrationEngine {
    /// Narrated seconds per source word (speech slowed to ~0.8 and pauses between sentences included).
    static let secondsPerWord = 0.6

    private let writer: StoryWriter
    private let narrator: Narrator
    let mode: ListenMode

    init(mode: ListenMode = .sleep) {
        self.mode = mode
        writer = StoryWriter(mode: mode)
        narrator = Narrator(mode: mode)
    }
    private let wiki = WikiClient()
    private let buffer = SegmentBuffer(capacity: 2)
    private var producer: Task<Void, Never>?

    // MARK: Prepare

    func prepare(topic: String, minutesOverride: Int?, status: @escaping @Sendable (String) -> Void) async -> PreparedNight {
        status("Planning your session…")
        var plan = await writer.plan(topic: topic)
        let requestedMinutes = minutesOverride ?? plan.minutes

        status("Gathering real sources…")
        let articles = await gather(topic: topic, titles: plan.articleTitles, targetMinutes: requestedMinutes)
        let all = articles.flatMap { SourceMaterial.chunks(from: $0) }

        if all.count >= 4 {
            let selected = Self.select(all, targetSeconds: Double(requestedMinutes * 60))
            let capacity = selected.reduce(0.0) { $0 + Double($1.wordCount) * Self.secondsPerWord }
            // The session never claims more minutes than the material can fill.
            let minutes = min(requestedMinutes, max(10, Int(capacity / 60 / 5) * 5))
            plan.minutes = minutes
            plan.sources = Self.uniqueArticleTitles(selected)
            return PreparedNight(plan: plan, units: selected.map { .source($0) })
        }

        // Fallback: no usable library material. Improvise, as before (clearly less factual).
        status("Could not reach the library, improvising…")
        plan.minutes = requestedMinutes
        let count = max(4, Int(ceil(Double(requestedMinutes * 60) / 150.0)))
        let briefs = (try? await writer.outline(topic: topic, count: count)) ?? []
        return PreparedNight(plan: plan, units: briefs.map { .imagined($0) })
    }

    /// Finds the real articles for a topic: model-proposed titles first (verified), then the best search hit,
    /// then related articles until there is enough text for the requested length.
    private func gather(topic: String, titles: [String], targetMinutes: Int) async -> [WikiArticle] {
        var articles: [WikiArticle] = []
        func add(_ article: WikiArticle) {
            if !articles.contains(where: { $0.title == article.title }) { articles.append(article) }
        }

        for title in titles.prefix(3) {
            if Task.isCancelled { return articles }
            // Only titles that resolve directly count. A search fallback pulls in unrelated pages
            // (a "snowy cabin" became a horror film), so atmospheric topics go to imagined mode instead.
            if Self.isSuitable(title), let article = try? await wiki.article(title), Self.isSuitable(article.title) {
                add(article)
            }
        }
        guard let first = articles.first else { return [] }

        let neededWords = Double(targetMinutes * 60) / Self.secondsPerWord * 1.1
        func usableWords() -> Double {
            Double(articles.flatMap { SourceMaterial.chunks(from: $0) }.reduce(0) { $0 + $1.wordCount })
        }
        if usableWords() < neededWords, let relatedTitles = try? await wiki.related(to: first.title, limit: 8) {
            for title in relatedTitles where articles.count < 6 && Self.isSuitable(title) {
                if Task.isCancelled || usableWords() >= neededWords { break }
                if let article = try? await wiki.article(title) { add(article) }
            }
        }
        return articles
    }

    /// Keeps fiction, media and distressing subjects out of a sleep session.
    static func isSuitable(_ title: String) -> Bool {
        let lower = title.lowercased()
        let blocked = ["(film", "(novel", "(tv", "(album", "(band", "(song", "(video game", "(series", "list of",
                       "sex", "homosexual", "genocide", "massacre", "rape", "suicide", "torture", "execution",
                       "holocaust", "terror", "murder", "abuse", "slavery", "war crime"]
        return !blocked.contains { lower.contains($0) }
    }

    /// Picks chunks evenly across the material (keeping order) until there is about `targetSeconds` of narration,
    /// plus a little reserve for chunks the quality gate may have to skip.
    static func select(_ chunks: [SourceChunk], targetSeconds: Double) -> [SourceChunk] {
        let total = chunks.reduce(0.0) { $0 + Double($1.wordCount) * secondsPerWord }
        let wanted = targetSeconds * 1.12
        guard total > wanted else { return chunks }
        let ratio = wanted / total
        return chunks.enumerated().compactMap { index, chunk in
            Int(Double(index + 1) * ratio) > Int(Double(index) * ratio) ? chunk : nil
        }
    }

    private static func uniqueArticleTitles(_ chunks: [SourceChunk]) -> [String] {
        var seen: [String] = []
        for chunk in chunks where !seen.contains(chunk.article) { seen.append(chunk.article) }
        return seen
    }

    // MARK: Produce

    func start(_ night: PreparedNight, topic: String) {
        producer?.cancel()
        let buffer = buffer
        producer = Task { [narrator, writer] in
            var gate = QualityGate()
            var previousTail = ""
            var failures = 0
            let total = night.units.count

            for (index, unit) in night.units.enumerated() {
                if Task.isCancelled { break }
                let progress = Double(index) / Double(max(total - 1, 1))
                let isLast = index == total - 1
                do {
                    let segment: NarrationSegment
                    switch unit {
                    case .source(let chunk):
                        let text = try await Self.narrate(chunk: chunk, topic: topic, progress: progress, isLast: isLast,
                                                          tail: previousTail, narrator: narrator, gate: &gate)
                        segment = NarrationSegment(text: text, chapter: chunk.heading, index: index, total: total)
                    case .imagined(let brief):
                        let raw = try await writer.section(topic: topic, brief: brief, index: index, total: total,
                                                           previousTail: previousTail)
                        let review = gate.review(raw, source: nil)
                        guard review.issue == nil || review.issue == .tooShort && !review.text.isEmpty else {
                            throw NarratorErrorSkip.rejected
                        }
                        segment = NarrationSegment(text: review.text, chapter: brief.chapter, index: index, total: total)
                    }
                    previousTail = TextTools.tail(of: segment.text)
                    failures = 0
                    await buffer.put(segment)
                } catch {
                    if Task.isCancelled { break }
                    // One bad section is skipped; a run of failures ends the night with an error.
                    failures += 1
                    if failures >= 4 {
                        await buffer.finish(error: error)
                        return
                    }
                }
            }
            await buffer.finish(error: nil)
        }
    }

    /// Next ready section, or nil at the end of the night.
    func next() async throws -> NarrationSegment? {
        try await buffer.take()
    }

    func cancel() {
        producer?.cancel()
        producer = nil
        Task { await buffer.finish(error: nil) }
    }

    /// Debug: narrate a single unit of a prepared night (used by the text dump tool).
    func debugNarrate(night: PreparedNight, index: Int, topic: String, tail: String) async throws -> (text: String, source: String?) {
        var gate = QualityGate()
        let total = night.units.count
        let progress = Double(index) / Double(max(total - 1, 1))
        switch night.units[index] {
        case .source(let chunk):
            let text = try await Self.narrate(chunk: chunk, topic: topic, progress: progress, isLast: index == total - 1,
                                              tail: tail, narrator: narrator, gate: &gate)
            return (text, chunk.text)
        case .imagined(let brief):
            let text = try await writer.section(topic: topic, brief: brief, index: index, total: total, previousTail: tail)
            return (text, nil)
        }
    }

    private enum NarratorErrorSkip: Error { case rejected }

    /// Narrates one chunk with up to three attempts: normal, then stricter, then higher-temperature and softened.
    private static func narrate(chunk: SourceChunk, topic: String, progress: Double, isLast: Bool, tail: String,
                                narrator: Narrator, gate: inout QualityGate) async throws -> String {
        var soften = false
        var lastError: Error = NarratorErrorSkip.rejected
        let temperatures = [0.5, 0.3, 0.7]
        for attempt in 0..<3 {
            do {
                let raw = try await narrator.retell(chunk: chunk, topic: topic, progress: progress, isLast: isLast,
                                                    previousTail: tail, soften: soften || attempt == 2,
                                                    strict: attempt > 0, temperature: temperatures[attempt])
                let review = gate.review(raw, source: chunk.text)
                if review.issue == nil { return review.text }
            } catch let error as LanguageModelSession.GenerationError {
                if case .guardrailViolation = error { soften = true }
                lastError = error
            } catch {
                if Task.isCancelled { throw error }
                lastError = error
            }
        }
        throw lastError
    }
}

/// A small bounded queue between the producer (model) and the consumer (speech). Polling keeps cancellation simple.
actor SegmentBuffer {
    private var items: [NarrationSegment] = []
    private var finished = false
    private var failure: Error?
    private let capacity: Int

    init(capacity: Int) { self.capacity = capacity }

    func put(_ segment: NarrationSegment) async {
        while items.count >= capacity, !finished, !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        if !finished { items.append(segment) }
    }

    func finish(error: Error?) {
        finished = true
        if let error, failure == nil { failure = error }
    }

    func take() async throws -> NarrationSegment? {
        while items.isEmpty, !finished {
            try Task.checkCancellation()
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        if !items.isEmpty { return items.removeFirst() }
        if let failure { throw failure }
        return nil
    }
}
