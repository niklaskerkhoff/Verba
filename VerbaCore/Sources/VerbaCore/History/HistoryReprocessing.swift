import Foundation

/// Runs a stored recording through the current models again.
public enum HistoryReprocessing {
    public enum Failure: Error, Equatable, LocalizedError {
        case entryMissing
        case audioMissing

        public var errorDescription: String? {
            switch self {
            case .entryMissing: "The dictation no longer exists."
            case .audioMissing: "The recording of this dictation is no longer available."
            }
        }
    }

    /// Transcribes (and cleans up) the entry's audio again and stores the new
    /// text in the entry. Status, date and target app stay unchanged; the
    /// target app still decides the cleanup style.
    @discardableResult
    public static func reprocess(
        id: UUID,
        in store: HistoryStore,
        with processor: any DictationProcessing
    ) async throws -> HistoryEntry {
        guard var entry = store.entry(id: id) else { throw Failure.entryMissing }
        guard store.hasAudio(id: id) else { throw Failure.audioMissing }
        let target = DictationTarget(app: entry.targetApp, focusedElement: nil, accessibilityTrusted: false)
        let result = try await processor.process(audioURL: store.audioURL(for: id), target: target)
        entry.rawTranscript = result.rawTranscript
        entry.cleanedText = result.text
        entry.transcriptionModel = result.transcriptionModel
        entry.cleanupModel = result.cleanupModel
        try store.save(entry)
        return entry
    }
}
