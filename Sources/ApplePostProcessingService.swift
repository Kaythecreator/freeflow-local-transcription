import Foundation

enum ApplePostProcessingError: LocalizedError {
    case unavailable

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "Apple on-device post-processing is unavailable on this Mac."
        }
    }
}

final class ApplePostProcessingService {
    func postProcess(
        transcript: String,
        context: AppContext,
        customVocabulary: String
    ) async throws -> PostProcessingResult {
        let cleaned = cleanTranscript(transcript)
        let corrected = applyVocabularyCorrections(cleaned, customVocabulary: customVocabulary)

        let promptForDisplay = """
Model: Apple On-Device

[System]
Deterministic on-device cleanup: remove obvious filler words, normalize spacing/punctuation, and preserve meaning.

[Context]
\(context.contextSummary)
"""

        return PostProcessingResult(transcript: corrected, prompt: promptForDisplay)
    }

    private func cleanTranscript(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.isEmpty else { return "" }

        // Remove common filler words when they stand alone
        let fillerPatterns = [
            "\\b[Uu]m\\b",
            "\\b[Uu]h\\b",
            "\\b[Yy]ou know\\b",
            "\\b[Ll]ike\\b"
        ]

        for pattern in fillerPatterns {
            result = result.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }

        // Normalize spacing and punctuation
        result = result.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        result = result.replacingOccurrences(of: "\\s+([,.;:!?])", with: "$1", options: .regularExpression)
        result = result.trimmingCharacters(in: .whitespacesAndNewlines)

        if result.isEmpty { return "" }

        // Capitalize first letter and end with punctuation when missing.
        result = capitalizeFirstLetter(result)
        if let last = result.last, ![".", "!", "?"].contains(last) {
            result += "."
        }

        return result
    }

    private func applyVocabularyCorrections(_ text: String, customVocabulary: String) -> String {
        let terms = customVocabulary
            .split(whereSeparator: { $0 == "\n" || $0 == "," || $0 == ";" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !terms.isEmpty, !text.isEmpty else { return text }

        var words = text.split(separator: " ").map(String.init)
        for i in words.indices {
            let rawToken = words[i]
            let normalized = rawToken
                .trimmingCharacters(in: .punctuationCharacters)
                .lowercased()
            guard !normalized.isEmpty else { continue }

            var best: (term: String, distance: Int)?
            for term in terms {
                let d = levenshtein(normalized, term.lowercased())
                if d <= 2 {
                    if best == nil || d < best!.distance {
                        best = (term, d)
                    }
                }
            }

            if let best {
                let leading = rawToken.prefix { $0.isPunctuation }
                let trailing = rawToken.reversed().prefix { $0.isPunctuation }.reversed()
                words[i] = String(leading) + best.term + String(trailing)
            }
        }

        return words.joined(separator: " ")
    }

    private func capitalizeFirstLetter(_ text: String) -> String {
        guard let first = text.first else { return text }
        return String(first).uppercased() + text.dropFirst()
    }

    private func levenshtein(_ a: String, _ b: String) -> Int {
        if a == b { return 0 }
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }

        let aChars = Array(a)
        let bChars = Array(b)
        var prev = Array(0...bChars.count)
        var curr = Array(repeating: 0, count: bChars.count + 1)

        for i in 1...aChars.count {
            curr[0] = i
            for j in 1...bChars.count {
                let cost = aChars[i - 1] == bChars[j - 1] ? 0 : 1
                curr[j] = min(
                    prev[j] + 1,
                    curr[j - 1] + 1,
                    prev[j - 1] + cost
                )
            }
            swap(&prev, &curr)
        }

        return prev[bChars.count]
    }
}
