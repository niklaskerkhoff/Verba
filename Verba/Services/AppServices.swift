import AppKit
import Foundation
import os
import VerbaCore
import VerbaEngines

/// Creates the components of a dictation from the current settings.
@MainActor
final class AppServices {
    let paths: VerbaPaths
    let preferences: Preferences
    let history: HistoryStore
    let models: ModelManager
    let noteWriter: NoteWriter

    init(paths: VerbaPaths = AppEnvironment.paths, preferences: Preferences = Preferences()) {
        self.paths = paths
        self.preferences = preferences
        history = HistoryStore(directory: paths.historyDirectory)
        models = ModelManager(paths: paths)
        noteWriter = NoteWriter(directory: paths.notesDirectory)
        // A model the user just downloaded is the one they want to use.
        models.onTranscriptionModelInstalled = { [preferences] model in
            preferences.transcriptionModel = model
        }
        models.onCleanupModelInstalled = { [preferences] model in
            preferences.cleanupModel = model
        }
    }

    var transcriptionModel: TranscriptionModelID {
        ModelSelection.transcription(preferred: preferences.transcriptionModel, isInstalled: models.isInstalled)
    }

    var cleanupModel: CleanupModelID {
        ModelSelection.cleanup(preferred: preferences.cleanupModel, isInstalled: models.isInstalled)
    }

    /// Deletes history entries older than the retention setting.
    func purgeHistory() {
        history.purge(olderThan: preferences.retention.interval)
    }

    /// Purges now and then every minute (the shortest retention is 10 minutes).
    func startHistoryMaintenance() {
        purgeHistory()
        historyTimer?.invalidate()
        historyTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.purgeHistory() }
        }
    }

    private var historyTimer: Timer?

    func makeAudioSource() -> AudioSource {
        if let url = AppEnvironment.uiTestAudioURL {
            return FileAudioSource(url: url, realtime: true)
        }
        return MicrophoneSource()
    }

    /// The processor is created when Enter is pressed, so it uses the models
    /// selected at that moment.
    func makeProcessor() -> any DictationProcessing {
        if let text = AppEnvironment.uiTestTranscript {
            return FixedTextProcessor(text: text)
        }
        let model = transcriptionModel
        let cleanup = cleanupModel
        let cleaner = cleaner(for: cleanup).map { GuardedCleaner(base: $0, onOutcome: Self.log) }
        return DictationPipeline(
            transcriber: transcriber(for: model),
            cleaner: cleaner,
            language: preferences.language,
            transcriptionModelName: model.displayName,
            cleanupModelName: cleaner == nil ? nil : cleanup.displayName
        )
    }

    /// The cleaner for a cleanup model, `nil` for "Off" or if unavailable
    /// (then the raw transcript is used).
    func cleaner(for model: CleanupModelID) -> (any Cleaner)? {
        switch model {
        case .off:
            return nil
        case .appleIntelligence:
            return FoundationModelsCleaner.availability.isAvailable ? FoundationModelsCleaner() : nil
        case .qwen3_4B, .gemma4_E4B, .gemma4_E2B, .ministral3_8B, .ministral3_3B, .llama3_2_3B:
            return models.llamaCleaner(for: model)
        }
    }

    nonisolated private static let logger = Logger(subsystem: "de.niklaskerkhoff.Verba", category: "Cleanup")

    nonisolated private static let log: @Sendable (GuardedCleaner.Outcome) -> Void = { outcome in
        switch outcome {
        case .cleaned: break
        case .rejectedBySafetyNet: logger.info("Cleanup rejected by the safety net; using the raw transcript.")
        case .failed(let message): logger.error("Cleanup failed: \(message, privacy: .public)")
        }
    }

    func transcriber(for model: TranscriptionModelID) -> any Transcriber {
        if model == .appleSpeech {
            return AppleSpeechTranscriber()
        }
        if let whisper = models.whisperTranscriber(for: model) {
            return whisper
        }
        return UnavailableTranscriber(model: model)
    }

    /// Live preview while recording (Apple SpeechAnalyzer, independent of the
    /// model used for the final transcription).
    func makeLivePreview() -> (any LiveTranscribing)? {
        guard !AppEnvironment.isUITesting else { return nil }
        return AppleSpeechLivePreview(language: preferences.language)
    }

    /// Starts loading the selected models while the user is still speaking.
    func prepareModels() {
        guard !AppEnvironment.isUITesting else { return }
        if let whisper = models.whisperTranscriber(for: transcriptionModel) {
            Task.detached(priority: .utility) { await whisper.prepare() }
        }
        if let llama = models.llamaCleaner(for: cleanupModel) {
            Task.detached(priority: .utility) { await llama.prepare() }
        }
    }
}

/// Used by the UI tests: returns a fixed text instead of transcribing.
struct FixedTextProcessor: DictationProcessing {
    let text: String

    func process(audioURL: URL, target: DictationTarget) async throws -> ProcessedText {
        try await Task.sleep(for: .milliseconds(300))
        return ProcessedText(rawTranscript: text, text: text, transcriptionModel: "UI test")
    }
}

/// Placeholder for a model that cannot be used (yet).
struct UnavailableTranscriber: Transcriber {
    let model: TranscriptionModelID

    struct NotAvailable: LocalizedError {
        let model: TranscriptionModelID
        var errorDescription: String? {
            String(localized: "\(model.displayName) is not available. Download a model in Settings → Models.")
        }
    }

    func transcribe(audioURL: URL, language: DictationLanguage) async throws -> String {
        throw NotAvailable(model: model)
    }
}
