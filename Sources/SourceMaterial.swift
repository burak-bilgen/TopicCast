import Foundation

/// A piece of real source text (about 150-260 words) that one narrated section is built from.
struct SourceChunk {
    let article: String
    let heading: String
    let text: String
    var wordCount: Int { text.split(whereSeparator: \.isWhitespace).count }
}

/// Turns raw Wikipedia plain text into clean, speakable chunks.
enum SourceMaterial {
    /// Section headings that are never narrated.
    private static let skippedHeadings: Set<String> = [
        "see also", "references", "notes", "citations", "further reading", "external links", "bibliography",
        "sources", "footnotes", "gallery", "works cited", "primary sources", "secondary sources",
        "explanatory notes", "related", "in popular culture", "in fiction", "in media", "awards", "legacy and commemoration",
        "discography", "filmography", "publications", "selected works", "list of", "references and notes"
    ]

    /// Once one of these appears, everything after it is bibliography and link lists.
    private static let endMarkers: Set<String> = [
        "references", "notes", "citations", "further reading", "external links", "bibliography", "footnotes", "works cited"
    ]

    static let targetWords = 190
    static let maxWords = 260
    static let minWords = 70

    /// Parses `== Heading ==` markers and returns clean chunks in article order.
    static func chunks(from article: WikiArticle) -> [SourceChunk] {
        var chunks: [SourceChunk] = []
        var heading = "Introduction"
        var buffer: [String] = []
        var skipping = false
        var ended = false

        func flush() {
            guard !skipping else { buffer = []; return }
            chunks.append(contentsOf: build(paragraphs: buffer, article: article.title, heading: heading))
            buffer = []
        }

        for line in article.extract.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("=="), let range = trimmed.range(of: #"^=+\s*(.+?)\s*=+$"#, options: .regularExpression) {
                flush()
                let title = String(trimmed[range])
                    .trimmingCharacters(in: CharacterSet(charactersIn: "= "))
                heading = title
                let lower = title.lowercased()
                if endMarkers.contains(lower) { ended = true }
                skipping = ended || skippedHeadings.contains(lower) || skippedHeadings.contains { lower.hasPrefix($0 + " ") && $0.count > 6 }
                continue
            }
            if let paragraph = clean(trimmed) { buffer.append(paragraph) }
        }
        flush()
        return chunks.filter { narratable($0) }
    }

    // MARK: Cleaning

    /// Returns a speakable paragraph, or nil for lists, tables, math and other non-prose lines.
    static func clean(_ raw: String) -> String? {
        guard !raw.isEmpty, !raw.contains("displaystyle"), !raw.contains("{") else { return nil }
        var text = raw
        text = text.replacingOccurrences(of: #"\[[^\]]*\]"#, with: "", options: .regularExpression)
        // Parentheticals (pronunciations, dates, conversions) read badly aloud. Strip nested ones too.
        for _ in 0..<3 {
            text = text.replacingOccurrences(of: #"\s*\([^()]*\)"#, with: "", options: .regularExpression)
        }
        text = text.replacingOccurrences(of: "\u{00A0}", with: " ")
        text = text.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: " ,", with: ",").replacingOccurrences(of: " .", with: ".")
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)

        let words = text.split(whereSeparator: \.isWhitespace).count
        guard words >= 10, text.count >= 60,
              let last = text.last, ".!?\"”’".contains(last) else { return nil }
        return text
    }

    /// Drops chunks that would be unpleasant to listen to: number soup and name lists.
    private static func narratable(_ chunk: SourceChunk) -> Bool {
        guard chunk.wordCount >= minWords else { return false }
        let characters = chunk.text.count
        let digits = chunk.text.filter(\.isNumber).count
        if Double(digits) / Double(max(characters, 1)) > 0.045 { return false }
        let words = chunk.text.split(whereSeparator: \.isWhitespace)
        let capitalized = words.dropFirst().filter { $0.first?.isUppercase == true }.count
        if Double(capitalized) / Double(max(words.count, 1)) > 0.38 { return false }
        return true
    }

    // MARK: Chunking

    private static func build(paragraphs: [String], article: String, heading: String) -> [SourceChunk] {
        var out: [SourceChunk] = []
        var current: [String] = []
        var currentWords = 0

        func flush() {
            guard !current.isEmpty else { return }
            out.append(SourceChunk(article: article, heading: heading, text: current.joined(separator: " ")))
            current = []
            currentWords = 0
        }

        for paragraph in paragraphs {
            for piece in split(paragraph) {
                let count = piece.split(whereSeparator: \.isWhitespace).count
                if currentWords + count > maxWords, currentWords >= minWords { flush() }
                current.append(piece)
                currentWords += count
                if currentWords >= targetWords { flush() }
            }
        }
        // A short tail is better attached to the previous chunk of the same section than dropped.
        if currentWords > 0 {
            if currentWords < minWords, let last = out.last, last.heading == heading,
               last.wordCount + currentWords <= maxWords + 60 {
                out[out.count - 1] = SourceChunk(article: article, heading: heading,
                                                 text: last.text + " " + current.joined(separator: " "))
                current = []
            } else {
                flush()
            }
        }
        return out
    }

    /// Splits a very long paragraph at sentence boundaries so no piece exceeds `maxWords`.
    private static func split(_ paragraph: String) -> [String] {
        let words = paragraph.split(whereSeparator: \.isWhitespace).count
        guard words > maxWords else { return [paragraph] }
        var sentences: [String] = []
        let ns = paragraph as NSString
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: .bySentences) { s, _, _, _ in
            if let s { sentences.append(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
        var pieces: [String] = []
        var current = ""
        for sentence in sentences {
            let joined = current.isEmpty ? sentence : current + " " + sentence
            if joined.split(whereSeparator: \.isWhitespace).count > targetWords, !current.isEmpty {
                pieces.append(current)
                current = sentence
            } else {
                current = joined
            }
        }
        if !current.isEmpty { pieces.append(current) }
        return pieces
    }
}
