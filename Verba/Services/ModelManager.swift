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
    let whisperStore: WhisperModelStore
    private var tasks: [String: Task<Void, Never>] = [:]
    private var transcribers: [TranscriptionModelID: WhisperTranscriber] = [:]

    init(paths: VerbaPaths) {
        whisperStore = WhisperModelStore(paths: paths)
        refresh()
    }

    func refresh() {
        for model in TranscriptionModelID.allCases where !model.isBuiltIn {
            if transcriptionStates[model]?.isBusy == true { continue }
            transcriptionStates[model] = isInstalled(model) ? .installed : .notInstalled
        }
    }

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
