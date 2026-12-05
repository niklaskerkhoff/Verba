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

        let options = DecodingOptions(
            verbose: false,
            task: .transcribe,
            language: language.code,
            temperature: 0,
            usePrefillPrompt: language.code != nil,
            detectLanguage: language.code == nil,
            skipSpecialTokens: true,
            withoutTimestamps: true,
            chunkingStrategy: .vad
        )
        let results = try await pipe.transcribe(audioPath: audioURL.path, decodeOptions: options)
        return Self.joined(results.map(\.text))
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
