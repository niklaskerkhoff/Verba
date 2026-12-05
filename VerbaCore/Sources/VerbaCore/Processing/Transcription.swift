import Foundation

/// Spoken language setting.
public enum DictationLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case automatic
    case german
    case english

    public static let `default`: DictationLanguage = .automatic

    public var id: String { rawValue }

    /// ISO 639-1 code, `nil` for automatic detection.
    public var code: String? {
        switch self {
        case .automatic: nil
        case .german: "de"
        case .english: "en"
        }
    }

    /// The locale to use for engines that cannot detect the language
    /// (Apple Speech): the configured language, else the system language if it
    /// is German or English, else English.
    public func resolvedLocale(preferredLanguages: [String] = Locale.preferredLanguages) -> Locale {
        switch self {
        case .german: return Locale(identifier: "de-DE")
        case .english: return Locale(identifier: "en-US")
        case .automatic:
            for identifier in preferredLanguages {
                let language = Locale(identifier: identifier).language.languageCode?.identifier
                if language == "de" { return Locale(identifier: identifier.contains("-") ? identifier : "de-DE") }
                if language == "en" { return Locale(identifier: identifier.contains("-") ? identifier : "en-US") }
            }
            return Locale(identifier: "en-US")
        }
    }
}

/// Turns recorded audio into text.
///
/// Implementations: WhisperKit and Apple Speech. Cloud providers (OpenAI, …)
/// can be added later by implementing this protocol.
public protocol Transcriber: Sendable {
    func transcribe(audioURL: URL, language: DictationLanguage) async throws -> String
}

/// Context for the cleanup step.
public struct CleanupContext: Sendable, Equatable {
    public var language: DictationLanguage
    public var targetApp: TargetApp?

    public init(language: DictationLanguage, targetApp: TargetApp?) {
        self.language = language
        self.targetApp = targetApp
    }
}

/// Cleans up a raw transcript (fillers, grammar, punctuation, formatting).
///
/// Implementations: Apple Intelligence (FoundationModels) and llama.cpp.
/// Cloud providers can be added later by implementing this protocol.
public protocol Cleaner: Sendable {
    func clean(_ transcript: String, context: CleanupContext) async throws -> String
}

/// Result of processing a recording.
public struct ProcessedText: Sendable, Equatable {
    public var rawTranscript: String
    public var text: String
    public var transcriptionModel: String?
    public var cleanupModel: String?

    public init(rawTranscript: String, text: String, transcriptionModel: String? = nil, cleanupModel: String? = nil) {
        self.rawTranscript = rawTranscript
        self.text = text
        self.transcriptionModel = transcriptionModel
        self.cleanupModel = cleanupModel
    }
}

/// Turns a finished recording into the text shown for review.
public protocol DictationProcessing: Sendable {
    func process(audioURL: URL, target: DictationTarget) async throws -> ProcessedText
}

/// Transcribes and (optionally) cleans up.
public struct DictationPipeline: DictationProcessing {
    public var transcriber: any Transcriber
    public var cleaner: (any Cleaner)?
    public var language: DictationLanguage
    public var transcriptionModelName: String?
    public var cleanupModelName: String?

    public init(
        transcriber: any Transcriber,
        cleaner: (any Cleaner)? = nil,
        language: DictationLanguage = .automatic,
        transcriptionModelName: String? = nil,
        cleanupModelName: String? = nil
    ) {
        self.transcriber = transcriber
        self.cleaner = cleaner
        self.language = language
        self.transcriptionModelName = transcriptionModelName
        self.cleanupModelName = cleanupModelName
    }

    public func process(audioURL: URL, target: DictationTarget) async throws -> ProcessedText {
        let raw = TranscriptNormalizer.normalize(
            try await transcriber.transcribe(audioURL: audioURL, language: language)
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        try Task.checkCancellation()
        guard let cleaner, !raw.isEmpty else {
            return ProcessedText(rawTranscript: raw, text: raw, transcriptionModel: transcriptionModelName)
        }
        let context = CleanupContext(language: language, targetApp: target.app)
        // The raw transcript has no foreign script left, so any in the
        // result was added by the cleanup model and goes as well.
        let cleaned = TranscriptNormalizer.normalize(try await cleaner.clean(raw, context: context))
        return ProcessedText(
            rawTranscript: raw,
            text: cleaned,
            transcriptionModel: transcriptionModelName,
            cleanupModel: cleanupModelName
        )
    }
}
