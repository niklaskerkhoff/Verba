import Foundation

/// Detects cleanups that changed too much (rephrasing, answering a dictated
/// question, hallucinated content). Compares words only: whitespace,
/// formatting, punctuation, case and filler words are ignored.
public struct SafetyNet: Sendable {
    /// Filler words that a cleanup may remove without counting as a change.
    public static let fillers: Set<String> = [
        "äh", "ähm", "äähm", "öh", "öhm", "eh", "ehm", "hm", "hmm", "mhm", "mmh",
        "also", "halt", "quasi", "sozusagen", "irgendwie", "eben", "ja", "genau", "naja", "na", "nun",
        "uh", "uhm", "um", "umm", "erm", "er", "ah", "like", "basically", "actually", "well", "so",
    ]

    /// Words that may be added without limit (none: added words are suspicious).
    public var maxAddedFraction: Double = 0.25
    public var minAddedAllowance: Int = 4
    public var maxRemovedFraction: Double = 0.4
    public var minRemovedAllowance: Int = 4

    public init() {}

    public struct Report: Equatable, Sendable {
        public var originalWords: Int
        public var added: Int
        public var removed: Int
    }

    public static func normalizedWords(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.letters.union(.decimalDigits).inverted)
            .filter { !$0.isEmpty && !fillers.contains($0) }
    }

    public func compare(original: String, cleaned: String) -> Report {
        let a = Self.normalizedWords(original)
        let b = Self.normalizedWords(cleaned)
        let common = Self.longestCommonSubsequence(a, b)
        return Report(originalWords: a.count, added: b.count - common, removed: a.count - common)
    }

    /// True if the cleaned text is close enough to the original to be used.
    public func accepts(original: String, cleaned: String) -> Bool {
        if cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return Self.normalizedWords(original).isEmpty
        }
        let report = compare(original: original, cleaned: cleaned)
        let addedLimit = max(minAddedAllowance, Int((Double(report.originalWords) * maxAddedFraction).rounded(.down)))
        let removedLimit = max(minRemovedAllowance, Int((Double(report.originalWords) * maxRemovedFraction).rounded(.down)))
        return report.added <= addedLimit && report.removed <= removedLimit
    }

    static func longestCommonSubsequence(_ a: [String], _ b: [String]) -> Int {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        var previous = [Int](repeating: 0, count: b.count + 1)
        var current = previous
        for i in 1...a.count {
            for j in 1...b.count {
                current[j] = a[i - 1] == b[j - 1] ? previous[j - 1] + 1 : max(previous[j], current[j - 1])
            }
            swap(&previous, &current)
        }
        return previous[b.count]
    }
}

/// Wraps a cleaner: post-processes its output, and falls back to the raw
/// transcript if the cleaner fails or the safety net rejects the result.
/// Dictation never fails because of the cleanup step.
public struct GuardedCleaner: Cleaner {
    public enum Outcome: Equatable, Sendable {
        case cleaned
        case rejectedBySafetyNet
        case failed(String)
    }

    public let base: any Cleaner
    public let safetyNet: SafetyNet
    private let onOutcome: (@Sendable (Outcome) -> Void)?

    public init(base: any Cleaner, safetyNet: SafetyNet = SafetyNet(), onOutcome: (@Sendable (Outcome) -> Void)? = nil) {
        self.base = base
        self.safetyNet = safetyNet
        self.onOutcome = onOutcome
    }

    public func clean(_ transcript: String, context: CleanupContext) async throws -> String {
        do {
            let output = CleanupPrompt.postprocess(try await base.clean(transcript, context: context))
            try Task.checkCancellation()
            guard safetyNet.accepts(original: transcript, cleaned: output) else {
                onOutcome?(.rejectedBySafetyNet)
                return transcript
            }
            onOutcome?(.cleaned)
            return output
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            onOutcome?(.failed(error.localizedDescription))
            return transcript
        }
    }
}
