import AppKit
import Foundation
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
    }

    var transcriptionModel: TranscriptionModelID {
        ModelSelection.transcription(preferred: preferences.transcriptionModel, isInstalled: models.isInstalled)
    }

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
        return DictationPipeline(
            transcriber: transcriber(for: model),
            cleaner: nil,
            language: preferences.language,
            transcriptionModelName: model.displayName
        )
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

    /// Starts loading the selected model while the user is still speaking.
    func prepareTranscriber() {
        guard AppEnvironment.uiTestTranscript == nil,
              let whisper = models.whisperTranscriber(for: transcriptionModel) else { return }
        Task.detached(priority: .utility) { await whisper.prepare() }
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
