import Foundation

enum TextTools {
    /// Strips markdown-ish noise and collapses whitespace so TTS reads clean prose.
    static func sanitize(_ raw: String) -> String {
        var s = raw
        for ch in ["*", "#", "_", ">", "`", "•"] {
            s = s.replacingOccurrences(of: ch, with: "")
        }
        s = s.replacingOccurrences(of: "\r", with: "\n")
        s = s.replacingOccurrences(of: "\n", with: " ")
        while s.contains("  ") {
            s = s.replacingOccurrences(of: "  ", with: " ")
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Splits text into sentence-sized chunks that are safe for the TTS model.
    /// Very long sentences are split further at commas.
    static func chunks(from text: String, maxLength: Int = 200) -> [String] {
        let clean = sanitize(text)
        var sentences: [String] = []
        (clean as NSString).enumerateSubstrings(
            in: NSRange(location: 0, length: (clean as NSString).length),
            options: [.bySentences, .substringNotRequired]
        ) { _, range, _, _ in
            let sentence = (clean as NSString).substring(with: range)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !sentence.isEmpty { sentences.append(sentence) }
        }
        if sentences.isEmpty, !clean.isEmpty { sentences = [clean] }

        var result: [String] = []
        for sentence in sentences {
            if sentence.count <= maxLength {
                result.append(sentence)
                continue
            }
            var current = ""
            for piece in sentence.components(separatedBy: ", ") {
                let candidate = current.isEmpty ? piece : current + ", " + piece
                if candidate.count > maxLength, !current.isEmpty {
                    result.append(current)
                    current = piece
                } else {
                    current = candidate
                }
            }
            if !current.isEmpty { result.append(current) }
        }
        return result
    }

    static func tail(of text: String, characters: Int = 300) -> String {
        let clean = sanitize(text)
        if clean.count <= characters { return clean }
        return String(clean.suffix(characters))
    }
}
