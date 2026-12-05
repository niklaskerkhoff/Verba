import Foundation
import VerbaCore
@preconcurrency import WhisperKit

public enum WhisperTranscriberError: Error, LocalizedError {
    case modelNotInstalled(String)

    public var errorDescription: String? {
        switch self {
        case .modelNotInstalled(let name):
            "The model \(name) is not downloaded."
        }
    }
}

/// Transcribes recordings with a locally installed WhisperKit model.
///
/// Loading a large model takes a few seconds, so the loaded pipeline is kept
/// and unloaded after a period of inactivity.
public actor WhisperTranscriber: Transcriber {
    public let variant: String
    private let store: WhisperModelStore
    private let idleUnloadDelay: Duration
    private var pipe: PipeBox?
    private var loading: Task<PipeBox, Error>?
    private var unloadTask: Task<Void, Never>?

    public init(variant: String, store: WhisperModelStore, idleUnloadDelay: Duration = .seconds(15 * 60)) {
        self.variant = variant
        self.store = store
        self.idleUnloadDelay = idleUnloadDelay
    }

    /// Loads the model in the background (call when the bar opens).
    public func prepare() async {
        _ = try? await loadedPipe()
    }

    public func transcribe(audioURL: URL, language: DictationLanguage) async throws -> String {
        let pipe = try await loadedPipe().pipe
        unloadTask?.cancel()
        defer { scheduleUnload() }

        let audio = try AudioProcessor.loadAudioAsFloatArray(fromPath: audioURL.path)
        // Whisper invents phrases in silent stretches, so it only gets the
        // parts with speech (see `SilenceTrimmer`).
        let samples = SilenceTrimmer.removingSilence(audio)
        guard !samples.isEmpty else { return "" }

        // With automatic language detection, WhisperKit detects the language
        // of every chunk separately; a quiet chunk then easily comes out in
        // another language. Detect it once, on speech only, and keep it to
        // German or English.
        let code = try await languageCode(for: language, samples: samples, pipe: pipe)
        var options = DecodingOptions(
            verbose: false,
            task: .transcribe,
            language: code,
            temperature: 0,
            usePrefillPrompt: true,
            detectLanguage: false,
            skipSpecialTokens: true,
            withoutTimestamps: true,
            chunkingStrategy: .vad
        )
        options.promptTokens = Self.stylePromptTokens(language: code, pipe: pipe)
        let text = try await transcribe(samples, options: options, pipe: pipe)
        if !text.isEmpty { return text }
        // Speech that really repeats itself ("und dann rede ich weiter" five
        // times) looks like a decoding loop to Whisper's compression check;
        // after all temperature fallbacks it can end up empty. There is
        // speech, so decode once more without the quality checks.
        options.temperatureFallbackCount = 0
        options.compressionRatioThreshold = nil
        options.logProbThreshold = nil
        options.firstTokenLogProbThreshold = nil
        return try await transcribe(samples, options: options, pipe: pipe)
    }

    private func transcribe(_ samples: [Float], options: DecodingOptions, pipe: WhisperKit) async throws -> String {
        let results = try await pipe.transcribe(audioArray: samples, decodeOptions: options)
        return Self.joined(WhisperSegmentFilter.keep(results.flatMap { $0.segments.map(\.text) }))
    }

    /// A short punctuated sentence as the decoder prompt. Without it Whisper
    /// sometimes writes long German dictations in lower case without any
    /// punctuation; with it, it keeps sentences and commas. (A place for a
    /// custom vocabulary later.)
    static func stylePrompt(language: String) -> String {
        language == "de"
            ? " Okay, also: Das ist ein ganz normaler Satz, mit Punkt und Komma."
            : " Okay, so: This is a perfectly normal sentence, with periods and commas."
    }

    private static func stylePromptTokens(language: String, pipe: WhisperKit) -> [Int]? {
        guard let tokenizer = pipe.tokenizer else { return nil }
        let special = tokenizer.specialTokens.specialTokenBegin
        return tokenizer.encode(text: stylePrompt(language: language)).filter { $0 < special }
    }

    /// The language to decode in: the configured one, or for "Automatic" the
    /// detected one if it is German or English, else the system's.
    private func languageCode(for language: DictationLanguage, samples: [Float], pipe: WhisperKit) async throws -> String {
        if let code = language.code { return code }
        let fallback = language.resolvedLocale().language.languageCode?.identifier ?? "en"
        guard let detected = try? await pipe.detectLangauge(audioArray: samples).language else { return fallback }
        return ["de", "en"].contains(detected) ? detected : fallback
    }

    /// Joins segment texts and removes leftover special tokens.
    static func joined(_ segments: [String]) -> String {
        segments
            .map { $0.replacingOccurrences(of: #"<\|[^|]*\|>"#, with: "", options: .regularExpression) }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// WhisperKit is not `Sendable`; the actor serialises all access to it.
    final class PipeBox: @unchecked Sendable {
        let pipe: WhisperKit
        init(_ pipe: WhisperKit) { self.pipe = pipe }
    }

    private func loadedPipe() async throws -> PipeBox {
        if let pipe { return pipe }
        if let loading { return try await loading.value }
        guard store.isInstalled(variant: variant) else {
            throw WhisperTranscriberError.modelNotInstalled(variant)
        }
        let store = store
        let variant = variant
        let task = Task {
            let config = WhisperKitConfig(
                downloadBase: store.baseDirectory,
                modelFolder: store.modelFolder(variant: variant).path,
                tokenizerFolder: store.baseDirectory,
                verbose: false,
                logLevel: .error,
                prewarm: false,
                load: true,
                download: false
            )
            return PipeBox(try await WhisperKit(config))
        }
        loading = task
        do {
            let pipe = try await task.value
            self.pipe = pipe
            loading = nil
            scheduleUnload()
            return pipe
        } catch {
            loading = nil
            throw error
        }
    }

    private func scheduleUnload() {
        unloadTask?.cancel()
        let delay = idleUnloadDelay
        unloadTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await self?.unload()
        }
    }

    public func unload() async {
        unloadTask?.cancel()
        unloadTask = nil
        if let pipe {
            await pipe.pipe.unloadModels()
        }
        pipe = nil
    }
}
