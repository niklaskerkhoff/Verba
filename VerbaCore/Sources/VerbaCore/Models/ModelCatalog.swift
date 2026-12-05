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
///
/// The local models run with llama.cpp (Q4_K_M quantizations from Unsloth on
/// Hugging Face). All of them answer directly, without a thinking phase:
/// Qwen3 2507 Instruct, Ministral 3 Instruct and Llama 3.2 Instruct have none,
/// and Gemma 4 only thinks when the prompt asks for it.
public enum CleanupModelID: String, Codable, Sendable, CaseIterable, Identifiable {
    case appleIntelligence
    case qwen3_4B
    case gemma4_E4B
    case gemma4_E2B
    case ministral3_8B
    case ministral3_3B
    case llama3_2_3B
    case off

    public var id: String { rawValue }

    public static let builtInDefault: CleanupModelID = .appleIntelligence

    public var displayName: String {
        switch self {
        case .appleIntelligence: "Apple Intelligence"
        case .qwen3_4B: "Qwen3 4B"
        case .gemma4_E4B: "Gemma 4 E4B"
        case .gemma4_E2B: "Gemma 4 E2B"
        case .ministral3_8B: "Ministral 3 8B"
        case .ministral3_3B: "Ministral 3 3B"
        case .llama3_2_3B: "Llama 3.2 3B"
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
        case .gemma4_E4B:
            (
                "unsloth/gemma-4-E4B-it-GGUF",
                "gemma-4-E4B-it-Q4_K_M.gguf",
                "85a896a047553e842f25297ee5b031d64ff30147d9c4af17b1e4b394cd1fab87"
            )
        case .gemma4_E2B:
            (
                "unsloth/gemma-4-E2B-it-GGUF",
                "gemma-4-E2B-it-Q4_K_M.gguf",
                "740185b21d22ceb83a11c3aa62ad5842ef32c70f6096d756bbee85a1e4ec34b8"
            )
        case .ministral3_8B:
            (
                "unsloth/Ministral-3-8B-Instruct-2512-GGUF",
                "Ministral-3-8B-Instruct-2512-Q4_K_M.gguf",
                "5dbc3647eb563b9f8d3c70ec3d906cce84b86bb35c5e0b8a36e7df3937ab7174"
            )
        case .ministral3_3B:
            (
                "unsloth/Ministral-3-3B-Instruct-2512-GGUF",
                "Ministral-3-3B-Instruct-2512-Q4_K_M.gguf",
                "fd46fc371ff0509bfa8657ac956b7de8534d7d9baaa4947975c0648c3aa397f4"
            )
        case .llama3_2_3B:
            (
                "unsloth/Llama-3.2-3B-Instruct-GGUF",
                "Llama-3.2-3B-Instruct-Q4_K_M.gguf",
                "6c99cc00ae910f6a532a80022cb4bc1939094527a089c29294b841c0bd87f74d"
            )
        case .appleIntelligence, .off:
            nil
        }
    }

    public var downloadSize: Int64? {
        switch self {
        case .qwen3_4B: 2_497_281_120
        case .gemma4_E4B: 4_977_171_584
        case .gemma4_E2B: 3_106_738_272
        case .ministral3_8B: 5_198_386_720
        case .ministral3_3B: 2_146_497_824
        case .llama3_2_3B: 2_019_377_600
        case .appleIntelligence, .off: nil
        }
    }

    public var isBuiltIn: Bool { ggufSource == nil }
}
