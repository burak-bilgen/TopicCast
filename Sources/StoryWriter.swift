import Foundation
import FoundationModels

enum WriterError: LocalizedError {
    case modelUnavailable(String)
    case emptyOutput
    case nothingToNarrate

    var errorDescription: String? {
        switch self {
        case .modelUnavailable(let reason): return reason
        case .emptyOutput: return "The writer returned no text."
        case .nothingToNarrate: return "I couldn't prepare a narration for this topic. Try rephrasing it or choosing another one."
        }
    }
}

/// The narrator's plan for one night: how long it should run, what to call it, and what to picture.
struct NightPlan {
    var title: String
    var minutes: Int
    var scene: String
    /// Titles of the real articles the narration is based on (empty when the narrator has to improvise).
    var sources: [String] = []
    /// Titles the model proposed for this topic, before they were checked against the real library.
    var articleTitles: [String] = []
    var isGrounded: Bool { !sources.isEmpty }
}

@Generable
struct GeneratedPlan {
    @Guide(description: "A calm, short title for this narration, two to five words, no quotes.")
    var title: String
    @Guide(description: "The ideal listening length in minutes for falling asleep to this topic. Small, simple topics suit 20 to 30 minutes. Rich topics with much to explore suit 45 to 60. Very broad, sweeping topics suit 75 to 90.", .range(20...90))
    var minutes: Int
    @Guide(description: "Exact titles of one to three English Wikipedia articles that best cover this topic. Prefer the main, general article.", .count(1...3))
    var articles: [String]
    @Guide(description: "One peaceful scene to illustrate the topic: soft light, mist or night, no people, no text, no logos. Under 18 words.")
    var scene: String
}

/// One section of the night: a chapter, the specific thing to describe, and (when details are reused) a fresh angle.
struct SectionBrief {
    var chapter: String
    var detail: String
    var angle: String?
}

@Generable
struct GeneratedChapter {
    @Guide(description: "A short chapter title, two to five words.")
    var title: String
    @Guide(description: "Four different, specific, concrete things to describe in this chapter: real objects, places, creatures, people, events or well-known facts. Each under twelve words.", .count(4))
    var details: [String]
}

@Generable
struct GeneratedOutline {
    @Guide(description: "Chapters that move gently from a quiet opening to a quiet ending, each covering a different part of the topic.", .count(8...10))
    var chapters: [GeneratedChapter]
}

/// Writes the narration text on-device with Apple's Foundation Models.
struct StoryWriter {
    var mode: ListenMode = .sleep

    var instructions: String {
        """
        \(mode.narratorStyle)
        Write plain prose only. No headings, no lists, no markdown, no questions, no exclamation marks.
        Stay concrete: name the actual places, materials, creatures, seasons and well-known facts of the topic, and say the topic's name in the text.
        Only state facts you are sure of. Be vivid with sensory details rather than vague or abstract.
        \(mode.writerTone)
        Do not address the listener by name and do not mention sleep unless the topic is sleep.
        """
    }

    static func checkAvailability() throws {
        switch SystemLanguageModel.default.availability {
        case .available:
            return
        case .unavailable(let reason):
            throw WriterError.modelUnavailable("Apple Intelligence is not available on this device (\(reason)). Turn it on in Settings, or use a supported device.")
        }
    }

    /// Asks the model for a title, a suggested length and a scene to picture. Never throws: falls back to sane defaults.
    func plan(topic: String) async -> NightPlan {
        let fallback = NightPlan(title: topic.prefix(1).uppercased() + topic.dropFirst(),
                                 minutes: 45,
                                 scene: "a calm, moonlit landscape inspired by \(topic), soft mist, gentle light")
        do {
            let session = LanguageModelSession(instructions: "You plan \(mode.planPurpose).")
            let response = try await session.respond(
                to: "Plan a narration about: \(topic)",
                generating: GeneratedPlan.self,
                options: GenerationOptions(temperature: 0.4)
            )
            let g = response.content
            let minutes = min(mode.minutesRange.upperBound, max(mode.minutesRange.lowerBound, Int((Double(g.minutes) / 5).rounded()) * 5))
            let title = g.title.trimmingCharacters(in: CharacterSet(charactersIn: "\"' \n"))
            return NightPlan(title: title.isEmpty ? fallback.title : title,
                             minutes: minutes,
                             scene: g.scene.isEmpty ? fallback.scene : g.scene,
                             articleTitles: g.articles)
        } catch {
            return fallback
        }
    }

    /// Builds `count` section briefs. The model proposes chapters with concrete details; each section then covers
    /// one detail, so no two sections get the same assignment (this is what keeps long sessions from repeating).
    func outline(topic: String, count: Int) async throws -> [SectionBrief] {
        var briefs: [SectionBrief] = []
        do {
            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(
                to: """
                Topic: \(topic)
                Plan the chapters of a narration about this topic. The chapters move gently from an opening \
                to a quiet ending and each covers a different part of the topic.
                """,
                generating: GeneratedOutline.self,
                options: GenerationOptions(temperature: 0.7)
            )
            for chapter in response.content.chapters {
                let title = Self.cleanTitle(chapter.title)
                for detail in chapter.details {
                    let clean = detail.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !clean.isEmpty { briefs.append(SectionBrief(chapter: title, detail: clean, angle: nil)) }
                }
            }
        } catch {
            if Task.isCancelled { throw error }
            briefs = []
        }

        if briefs.isEmpty {
            // The model failed: still never fall back to identical filler. Vary the angle instead.
            briefs = Self.angles.map { SectionBrief(chapter: topic, detail: "the topic itself, seen through \($0)", angle: $0) }
        }

        if briefs.count > count {
            // Keep the arc (opening ... ending) by sampling evenly instead of cutting off the end.
            let step = Double(briefs.count - 1) / Double(max(count - 1, 1))
            briefs = (0..<count).map { briefs[Int((Double($0) * step).rounded())] }
        }
        let originalCount = briefs.count
        var round = 0
        while briefs.count < count {
            // More minutes than details: revisit earlier details from a fresh angle each time.
            let base = briefs[round % originalCount]
            let angle = Self.angles[(round + 1) % Self.angles.count]
            briefs.append(SectionBrief(chapter: base.chapter, detail: base.detail, angle: angle))
            round += 1
        }
        return briefs
    }

    func section(topic: String, brief: SectionBrief, index: Int, total: Int, previousTail: String) async throws -> String {
        let isLate = Double(index) / Double(max(total - 1, 1)) > 0.6
        let isLast = index == total - 1
        var prompt = """
        Overall topic: \(topic)
        Chapter: \(brief.chapter)
        Focus of this part: \(brief.detail)
        """
        if let angle = brief.angle {
            prompt += "\nApproach it through: \(angle). Say new things that earlier parts did not say."
        }
        prompt += "\nWrite about 250 words of calm narration about this focus. Describe it concretely and name the topic."
        if !previousTail.isEmpty {
            prompt += "\nThe narration so far ended with: \"\(previousTail)\"\nContinue naturally from there. Do not repeat it."
        }
        if isLate {
            prompt += "\n\(mode == .walk ? "Keep it lively and concrete." : "Use shorter sentences and an even slower, softer rhythm, but stay concrete.")"
        }
        if isLast {
            prompt += "\nThis is the final part. Let it settle into stillness."
        }

        do {
            return try await generate(prompt)
        } catch {
            if Task.isCancelled { throw error }
            // Guardrails or context errors: retry once with a simpler request that keeps the specific focus.
            let fallback = "Write about 200 words of peaceful, gentle narration about \(brief.detail), as part of a calm talk on \(topic). Plain prose only."
            return try await generate(fallback)
        }
    }

    private static let angles = [
        "the light", "the sounds", "textures and materials", "the weather and the seasons",
        "the people and their daily routines", "the smallest details", "a memory from long ago", "the quiet of evening"
    ]

    private func generate(_ prompt: String) async throws -> String {
        let session = LanguageModelSession(instructions: instructions)
        let response = try await session.respond(to: prompt, options: GenerationOptions(temperature: 0.8))
        let text = TextTools.sanitize(response.content)
        if text.isEmpty { throw WriterError.emptyOutput }
        return text
    }

    private static func cleanTitle(_ line: String) -> String {
        var s = line.trimmingCharacters(in: .whitespacesAndNewlines)
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: "-•*#0123456789.) "))
        return s
    }
}
