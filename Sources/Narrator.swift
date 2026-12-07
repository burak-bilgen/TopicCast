import Foundation
import FoundationModels
import NaturalLanguage

/// Retells real source notes as calm narration. The model is the *narrator*, not the author: it may choose
/// words and rhythm, but every fact has to come from the notes.
struct Narrator {
    var mode: ListenMode = .sleep

    var instructions: String {
    """
    \(mode.narratorStyle)
    You will receive SOURCE NOTES. Retell them in your own spoken words.
    Rules:
    - Use only facts that are in the notes. Never add dates, numbers, names or claims that are not in them.
    - Keep names and places exactly as written in the notes.
    - Plain prose only: no lists, headings, markdown, questions or exclamation marks.
    - Sentences that are easy to follow by ear.
    - You may add soft linking phrases, but no new information.
    - Do not mention the notes, the source, or that you are retelling.
    """
    }

    func retell(chunk: SourceChunk, topic: String, progress: Double, isLast: Bool,
                previousTail: String, soften: Bool, strict: Bool, temperature: Double) async throws -> String {
        let targetWords = min(260, max(120, chunk.wordCount))
        var prompt = """
        Topic of the whole narration: \(topic)
        This part is about: \(chunk.heading) (from the article "\(chunk.article)")

        SOURCE NOTES:
        \(chunk.text)

        Retell these notes as spoken narration of about \(targetWords) words.
        """
        if !previousTail.isEmpty {
            prompt += "\nThe narration so far ended with: \"\(previousTail)\"\nFlow on from there without repeating it."
        }
        if mode == .sleep, progress > 0.85 {
            prompt += "\nThe night is deep now: use short, sparse sentences and a very soft, drowsy rhythm."
        } else if mode == .sleep, progress > 0.6 {
            prompt += "\nThe night is getting late: use shorter sentences and a slower, softer rhythm."
        }
        if isLast {
            prompt += "\nThis is the final part. \(mode == .walk ? "Close with a warm, satisfying thought." : "Let it settle into stillness.")"
        }
        if soften {
            prompt += "\nSpeak gently of any conflict or hardship; do not describe violence or death in detail."
        }
        if strict {
            prompt += "\nImportant: mention only people, places, dates and numbers that appear in the notes above."
        }

        let session = LanguageModelSession(instructions: instructions)
        let response = try await session.respond(to: prompt, options: GenerationOptions(temperature: temperature))
        return response.content
    }
}

/// Checks narrated text before it is spoken: cleans it, removes repeats, and flags invented details.
struct QualityGate {
    enum Issue: Equatable {
        case tooShort
        case refusal
        case ungrounded(Double)
    }

    struct Review {
        let text: String
        let issue: Issue?
    }

    private var recent: [Set<String>] = []
    private let memory = 80

    mutating func review(_ raw: String, source: String?) -> Review {
        var text = TextTools.sanitize(raw)
        let lower = text.lowercased()
        let refusals = ["i can't", "i cannot", "i'm sorry", "i am sorry", "as an ai", "unable to assist", "can't help with"]
        if refusals.contains(where: lower.contains) { return Review(text: text, issue: .refusal) }

        text = removeRepeats(from: text)
        if text.split(whereSeparator: \.isWhitespace).count < 60 { return Review(text: text, issue: .tooShort) }

        if let source {
            let missing = Self.ungroundedRatio(narration: text, source: source)
            if missing > 0.4 { return Review(text: text, issue: .ungrounded(missing)) }
        }
        remember(text)
        return Review(text: text, issue: nil)
    }

    // MARK: Repetition

    private mutating func removeRepeats(from text: String) -> String {
        var kept: [String] = []
        var seenHere: [Set<String>] = []
        for sentence in Self.sentences(in: text) {
            let grams = Self.trigrams(sentence)
            if grams.isEmpty { kept.append(sentence); continue }
            let isRepeat = (recent + seenHere).contains { Self.jaccard($0, grams) >= 0.6 }
            if !isRepeat {
                kept.append(sentence)
                seenHere.append(grams)
            }
        }
        return kept.joined(separator: " ")
    }

    private mutating func remember(_ text: String) {
        for sentence in Self.sentences(in: text) {
            let grams = Self.trigrams(sentence)
            if !grams.isEmpty { recent.append(grams) }
        }
        if recent.count > memory { recent.removeFirst(recent.count - memory) }
    }

    static func sentences(in text: String) -> [String] {
        var result: [String] = []
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let sentence = text[range].trimmingCharacters(in: .whitespacesAndNewlines)
            if !sentence.isEmpty { result.append(sentence) }
            return true
        }
        return result
    }

    private static func trigrams(_ sentence: String) -> Set<String> {
        let words = sentence.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        guard words.count >= 3 else { return Set(words) }
        return Set((0...(words.count - 3)).map { words[$0...$0 + 2].joined(separator: " ") })
    }

    private static func jaccard(_ a: Set<String>, _ b: Set<String>) -> Double {
        let union = a.union(b).count
        return union == 0 ? 0 : Double(a.intersection(b).count) / Double(union)
    }

    // MARK: Grounding

    /// Share of mid-sentence capitalized words and numbers that never occur in the source: a cheap hallucination signal.
    static func ungroundedRatio(narration: String, source: String) -> Double {
        let haystack = source.lowercased()
        var candidates: [String] = []
        for sentence in sentences(in: narration) {
            let words = sentence.split(whereSeparator: \.isWhitespace).dropFirst()
            for word in words {
                let token = word.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
                guard token.count > 3 || token.contains(where: \.isNumber) else { continue }
                if token.first?.isUppercase == true || token.contains(where: \.isNumber) {
                    candidates.append(token.lowercased())
                }
            }
        }
        guard candidates.count >= 4 else { return 0 }
        let missing = candidates.filter { !haystack.contains($0) }.count
        return Double(missing) / Double(candidates.count)
    }
}
