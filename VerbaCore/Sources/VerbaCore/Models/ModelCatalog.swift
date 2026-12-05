import Foundation

/// The curated speech-to-text models. Users cannot add their own.
public enum TranscriptionModelID: String, Codable, Sendable, CaseIterable, Identifiable {
    case whisperLargeV3Turbo
    case whisperSmall
    case appleSpeech

    public var id: String { rawValue }

    /// Used when no downloadable model is installed: works from the first launch.
    public static let builtInDefault: TranscriptionModelID = .appleSpeech
    public static let recommended: TranscriptionModelID = .whisperLargeV3Turbo

    public var displayName: String {
        switch self {
        case .whisperLargeV3Turbo: "Whisper Large v3 Turbo"
        case .whisperSmall: "Whisper Small"
        case .appleSpeech: "Apple Speech"
        }
    }

    /// WhisperKit variant name (folder `openai_whisper-<variant>` in
    /// argmaxinc/whisperkit-coreml), `nil` for built-in models.
    public var whisperVariant: String? {
        switch self {
        case .whisperLargeV3Turbo: "large-v3-v20240930_turbo"
        case .whisperSmall: "small"
        case .appleSpeech: nil
        }
    }

    /// Approximate download size in bytes, `nil` for built-in models.
    public var downloadSize: Int64? {
        switch self {
        case .whisperLargeV3Turbo: 1_638_000_000
        case .whisperSmall: 486_000_000
        case .appleSpeech: nil
        }
    }

    public var isBuiltIn: Bool { whisperVariant == nil }
}

/// The curated cleanup models.
public enum CleanupModelID: String, Codable, Sendable, CaseIterable, Identifiable {
    case appleIntelligence
    case qwen3_4B
    case off

    public var id: String { rawValue }

    public static let builtInDefault: CleanupModelID = .appleIntelligence

    public var displayName: String {
        switch self {
        case .appleIntelligence: "Apple Intelligence"
        case .qwen3_4B: "Qwen3 4B"
        case .off: "Off"
        }
    }

    /// Hugging Face location of the GGUF file, `nil` for built-in options.
    public var ggufSource: (repository: String, file: String, sha256: String)? {
        switch self {
        case .qwen3_4B:
            (
                "unsloth/Qwen3-4B-Instruct-2507-GGUF",
                "Qwen3-4B-Instruct-2507-Q4_K_M.gguf",
                "3605803b982cb64aead44f6c1b2ae36e3acdb41d8e46c8a94c6533bc4c67e597"
            )
        case .appleIntelligence, .off:
            nil
        }
    }

    public var downloadSize: Int64? {
        switch self {
        case .qwen3_4B: 2_497_000_000
        case .appleIntelligence, .off: nil
        }
    }

    public var isBuiltIn: Bool { ggufSource == nil }
}
