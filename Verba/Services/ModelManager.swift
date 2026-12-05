import Foundation
import Observation
import VerbaCore
import VerbaEngines

/// Install state of a downloadable model.
enum ModelInstallState: Equatable {
    case notInstalled
    case downloading(Double)
    /// Downloaded; loading once so Core ML can specialise it for this Mac.
    case preparing
    case installed
    case failed(String)

    var isBusy: Bool {
        switch self {
        case .downloading, .preparing: true
        default: false
        }
    }
}

/// Downloads, deletes and tracks the curated models. Nothing is downloaded
/// without an explicit user action.
@MainActor
@Observable
final class ModelManager {
    private(set) var transcriptionStates: [TranscriptionModelID: ModelInstallState] = [:]
    private(set) var cleanupStates: [CleanupModelID: ModelInstallState] = [:]
    let whisperStore: WhisperModelStore
    let ggufStore: GGUFModelStore
    private var tasks: [String: Task<Void, Never>] = [:]
    private var transcribers: [TranscriptionModelID: WhisperTranscriber] = [:]
    private var llamaCleaners: [CleanupModelID: LlamaCleaner] = [:]
    /// Called when a download finished successfully (to select the model).
    var onTranscriptionModelInstalled: (TranscriptionModelID) -> Void = { _ in }
    var onCleanupModelInstalled: (CleanupModelID) -> Void = { _ in }

    init(paths: VerbaPaths) {
        whisperStore = WhisperModelStore(paths: paths)
        ggufStore = GGUFModelStore(paths: paths)
        refresh()
    }

    func refresh() {
        for model in TranscriptionModelID.allCases where !model.isBuiltIn {
            if transcriptionStates[model]?.isBusy == true { continue }
            transcriptionStates[model] = isInstalled(model) ? .installed : .notInstalled
        }
        for model in CleanupModelID.allCases where !model.isBuiltIn {
            if cleanupStates[model]?.isBusy == true { continue }
            cleanupStates[model] = isInstalled(model) ? .installed : .notInstalled
        }
    }

    /// Frees loaded models (llama.cpp must release its Metal resources
    /// before the process exits).
    func unloadAll() async {
        for cleaner in llamaCleaners.values {
            await cleaner.unload()
        }
        for transcriber in transcribers.values {
            await transcriber.unload()
        }
    }

    // MARK: - Cleanup models

    func state(of model: CleanupModelID) -> ModelInstallState {
        model.isBuiltIn ? .installed : (cleanupStates[model] ?? .notInstalled)
    }

    func isInstalled(_ model: CleanupModelID) -> Bool {
        guard let source = model.ggufSource else { return true }
        return ggufStore.isInstalled(fileName: source.file)
    }

    func download(_ model: CleanupModelID) {
        guard let source = model.ggufSource, !state(of: model).isBusy else { return }
        cleanupStates[model] = .downloading(0)
        let store = ggufStore
        let key = "cleanup." + model.rawValue
        tasks[key] = Task { [weak self] in
            do {
                try await store.install(repository: source.repository, fileName: source.file, sha256: source.sha256) { fraction in
                    Task { @MainActor in
                        guard let self, case .downloading = self.cleanupStates[model] else { return }
                        self.cleanupStates[model] = fraction >= 1 ? .preparing : .downloading(fraction)
                    }
                }
                self?.cleanupStates[model] = .installed
                self?.onCleanupModelInstalled(model)
            } catch {
                let cancelled = error is CancellationError || Task.isCancelled
                self?.cleanupStates[model] = cancelled ? .notInstalled : .failed(error.localizedDescription)
            }
            self?.tasks[key] = nil
        }
    }

    func cancelDownload(_ model: CleanupModelID) {
        tasks["cleanup." + model.rawValue]?.cancel()
    }

    func delete(_ model: CleanupModelID) {
        guard let source = model.ggufSource else { return }
        cancelDownload(model)
        if let cleaner = llamaCleaners.removeValue(forKey: model) {
            Task { await cleaner.unload() }
        }
        try? ggufStore.remove(fileName: source.file)
        cleanupStates[model] = .notInstalled
    }

    /// A shared llama.cpp cleaner for an installed GGUF model.
    func llamaCleaner(for model: CleanupModelID) -> LlamaCleaner? {
        guard let source = model.ggufSource, isInstalled(model) else { return nil }
        if let existing = llamaCleaners[model] { return existing }
        // Only one local model stays in memory: switching models (e.g. to
        // compare them) would otherwise keep several gigabytes loaded.
        for (other, cleaner) in llamaCleaners where other != model {
            llamaCleaners[other] = nil
            Task { await cleaner.unload() }
        }
        let cleaner = LlamaCleaner(modelURL: ggufStore.fileURL(fileName: source.file))
        llamaCleaners[model] = cleaner
        return cleaner
    }

    // MARK: - Transcription models

    func state(of model: TranscriptionModelID) -> ModelInstallState {
        model.isBuiltIn ? .installed : (transcriptionStates[model] ?? .notInstalled)
    }

    func isInstalled(_ model: TranscriptionModelID) -> Bool {
        guard let variant = model.whisperVariant else { return true }
        return whisperStore.isInstalled(variant: variant)
    }

    func download(_ model: TranscriptionModelID) {
        guard let variant = model.whisperVariant, !state(of: model).isBusy else { return }
        transcriptionStates[model] = .downloading(0)
        let store = whisperStore
        tasks[model.rawValue] = Task { [weak self] in
            do {
                try await store.install(variant: variant) { fraction in
                    Task { @MainActor in
                        guard let self, case .downloading = self.transcriptionStates[model] else { return }
                        self.transcriptionStates[model] = fraction >= 1 ? .preparing : .downloading(fraction)
                    }
                }
                self?.transcriptionStates[model] = .installed
                self?.onTranscriptionModelInstalled(model)
            } catch is CancellationError {
                try? store.remove(variant: variant)
                self?.transcriptionStates[model] = .notInstalled
            } catch {
                self?.transcriptionStates[model] = Task.isCancelled ? .notInstalled : .failed(error.localizedDescription)
            }
            self?.tasks[model.rawValue] = nil
        }
    }

    func cancelDownload(_ model: TranscriptionModelID) {
        tasks[model.rawValue]?.cancel()
    }

    func delete(_ model: TranscriptionModelID) {
        guard let variant = model.whisperVariant else { return }
        cancelDownload(model)
        if let transcriber = transcribers.removeValue(forKey: model) {
            Task { await transcriber.unload() }
        }
        try? whisperStore.remove(variant: variant)
        transcriptionStates[model] = .notInstalled
    }

    /// A transcriber for an installed Whisper model, shared so the loaded
    /// model is reused between dictations.
    func whisperTranscriber(for model: TranscriptionModelID) -> WhisperTranscriber? {
        guard let variant = model.whisperVariant, isInstalled(model) else { return nil }
        if let existing = transcribers[model] { return existing }
        let transcriber = WhisperTranscriber(variant: variant, store: whisperStore)
        transcribers[model] = transcriber
        return transcriber
    }
}
