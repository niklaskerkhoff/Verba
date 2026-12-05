import Foundation
import FoundationModels
import VerbaCore

public enum CleanerError: Error, LocalizedError, Equatable {
    case unavailable(String)

    public var errorDescription: String? {
        switch self {
        case .unavailable(let reason): "The cleanup model is not available: \(reason)"
        }
    }
}

/// Cleanup with the on-device Apple Intelligence model (FoundationModels).
public struct FoundationModelsCleaner: Cleaner {
    public init() {}

    /// Whether Apple Intelligence can be used right now, with a reason if not.
    public static var availability: (isAvailable: Bool, reason: String?) {
        switch SystemLanguageModel.default.availability {
        case .available:
            return (true, nil)
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible: return (false, "This Mac does not support Apple Intelligence.")
            case .appleIntelligenceNotEnabled: return (false, "Apple Intelligence is turned off in System Settings.")
            case .modelNotReady: return (false, "The Apple Intelligence model is still downloading.")
            @unknown default: return (false, "Apple Intelligence is not available.")
            }
        }
    }

    public func clean(_ transcript: String, context: CleanupContext) async throws -> String {
        let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
        guard case .available = model.availability else {
            throw CleanerError.unavailable(Self.availability.reason ?? "unknown")
        }
        let session = LanguageModelSession(model: model, instructions: CleanupPrompt.instructions(for: context))
        let words = transcript.split(whereSeparator: \.isWhitespace).count
        let options = GenerationOptions(
            samplingMode: .greedy,
            maximumResponseTokens: max(64, words * 4 + 32)
        )
        let response = try await session.respond(to: CleanupPrompt.prompt(for: transcript), options: options)
        return response.content
    }
}
