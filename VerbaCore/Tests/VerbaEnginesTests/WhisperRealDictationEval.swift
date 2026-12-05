import Foundation
import Testing
import VerbaCore
@testable import VerbaEngines

/// Transcribes the recordings in `TestOutput/RealDictations` (copied history
/// entries) again with the current Whisper code and writes old and new
/// transcripts side by side to `TestOutput/Eval/whisper-real-dictations.md`.
///
/// Opt-in: `VERBA_EVAL_WHISPER_BASE=<WhisperKit model folder>` (e.g. the
/// app's `Models/WhisperKit`), optionally `VERBA_EVAL_WHISPER_VARIANT`
/// (default Large v3 Turbo). The models are only read.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["VERBA_EVAL_WHISPER_BASE"] != nil))
struct WhisperRealDictationEval {
    @Test func retranscribe() async throws {
        let environment = ProcessInfo.processInfo.environment
        let store = WhisperModelStore(baseDirectory: URL(filePath: environment["VERBA_EVAL_WHISPER_BASE"]!))
        let variant = environment["VERBA_EVAL_WHISPER_VARIANT"] ?? TranscriptionModelID.whisperLargeV3Turbo.whisperVariant!
        try #require(store.isInstalled(variant: variant), "model \(variant) not found")
        let transcriber = WhisperTranscriber(variant: variant, store: store)

        let directory = EngineFixtures.outputDirectory.appending(path: "RealDictations")
        let folders = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var lines = ["# Whisper on real dictations (\(variant), language automatic)", ""]
        for folder in folders.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let audio = folder.appending(path: "audio.m4a")
            guard FileManager.default.fileExists(atPath: audio.path),
                  let data = try? Data(contentsOf: folder.appending(path: "entry.json")),
                  let entry = try? decoder.decode(HistoryEntry.self, from: data),
                  (entry.duration ?? 0) > 1 else { continue }
            let start = ContinuousClock.now
            let raw = try await transcriber.transcribe(audioURL: audio, language: .automatic)
            let new = TranscriptNormalizer.normalize(raw)
            let ms = Int((ContinuousClock.now - start) / .milliseconds(1))
            print("[\(folder.lastPathComponent.prefix(8))] \(ms) ms: \(new)")
            lines += [
                "## \(entry.date.formatted(.iso8601)) · \(String(format: "%.1f", entry.duration ?? 0)) s · \(ms) ms",
                "",
                "Before (\(entry.transcriptionModel ?? "?")): \(entry.rawTranscript ?? "–")",
                "",
                "Now: \(new)",
                "",
            ]
        }
        await transcriber.unload()
        let output = EngineFixtures.outputDirectory.appending(path: "Eval")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try lines.joined(separator: "\n").write(
            to: output.appending(path: "whisper-real-dictations.md"), atomically: true, encoding: .utf8
        )
    }
}
