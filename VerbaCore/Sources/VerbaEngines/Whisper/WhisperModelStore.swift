import Foundation
import VerbaCore
@preconcurrency import WhisperKit

/// Downloads, locates and deletes WhisperKit CoreML models.
///
/// Layout below `baseDirectory` (WhisperKit's Hugging Face hub layout):
///
///     models/argmaxinc/whisperkit-coreml/openai_whisper-<variant>/   model
///     models/openai/whisper-<size>/tokenizer.json                    tokenizer
public struct WhisperModelStore: Sendable {
    public static let repository = "argmaxinc/whisperkit-coreml"
    static let completeMarker = ".verba-complete"

    public let baseDirectory: URL

    public init(baseDirectory: URL) {
        self.baseDirectory = baseDirectory
    }

    public init(paths: VerbaPaths) {
        self.init(baseDirectory: paths.modelsDirectory.appending(path: "WhisperKit", directoryHint: .isDirectory))
    }

    public func modelFolder(variant: String) -> URL {
        baseDirectory
            .appending(path: "models/\(Self.repository)", directoryHint: .isDirectory)
            .appending(path: "openai_whisper-\(variant)", directoryHint: .isDirectory)
    }

    /// True once the model was downloaded completely and loaded once.
    public func isInstalled(variant: String) -> Bool {
        FileManager.default.fileExists(atPath: modelFolder(variant: variant).appending(path: Self.completeMarker).path)
    }

    /// Downloads the model and its tokenizer and loads it once, so that Core ML
    /// specialises it for this Mac. `progress` receives 0…1 for the download.
    public func install(variant: String, progress: @escaping @Sendable (Double) -> Void) async throws {
        try FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        let folder = try await WhisperKit.download(
            variant: variant,
            downloadBase: baseDirectory,
            from: Self.repository,
            progressCallback: { value in progress(value.fractionCompleted) }
        )
        try Task.checkCancellation()
        // Loading fetches the tokenizer and triggers Core ML specialisation.
        let config = WhisperKitConfig(
            downloadBase: baseDirectory,
            modelFolder: folder.path,
            tokenizerFolder: baseDirectory,
            verbose: false,
            logLevel: .error,
            prewarm: true,
            load: true,
            download: false
        )
        let pipe = try await WhisperKit(config)
        await pipe.unloadModels()
        _ = consume pipe
        FileManager.default.createFile(atPath: folder.appending(path: Self.completeMarker).path, contents: Data())
    }

    public func remove(variant: String) throws {
        let folder = modelFolder(variant: variant)
        if FileManager.default.fileExists(atPath: folder.path) {
            try FileManager.default.removeItem(at: folder)
        }
    }
}
