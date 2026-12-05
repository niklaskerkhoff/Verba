import Foundation
import Testing
import VerbaCore
@testable import VerbaEngines

/// Runs the cleanup examples with the local GGUF model if it is in the test
/// cache (~/Library/Caches/Verba-Tests/GGUF). Set `VERBA_LLAMA_MODEL` to a
/// file name in that folder to evaluate another model.
enum LlamaTestModel {
    static var fileName: String {
        ProcessInfo.processInfo.environment["VERBA_LLAMA_MODEL"]
            ?? CleanupModelID.qwen3_4B.ggufSource!.file
    }

    static var url: URL {
        EngineFixtures.cacheDirectory.appending(path: "GGUF").appending(path: fileName)
    }

    static var isAvailable: Bool { FileManager.default.fileExists(atPath: url.path) }

    static let cleaner = LlamaCleaner(modelURL: url)
}

@Suite(.serialized, .timeLimit(.minutes(10)), .enabled(if: LlamaTestModel.isAvailable))
struct LlamaCleanerTests {
    @Test(arguments: CleanupExample.all)
    func cleansExample(_ example: CleanupExample) async throws {
        let raw = LlamaTestModel.cleaner
        let start = ContinuousClock.now
        let unguarded = CleanupPrompt.postprocess(try await raw.clean(example.transcript, context: example.context))
        let elapsed = ContinuousClock.now - start
        let output = try await GuardedCleaner(base: raw).clean(example.transcript, context: example.context)
        print("[\(LlamaTestModel.fileName)] [\(example.name)] (\(elapsed.formatted(.units(allowed: [.milliseconds])))) \(unguarded.replacingOccurrences(of: "\n", with: "⏎"))")

        let words = lowercasedWords(output)
        for word in example.mustContain {
            #expect(words.contains(word), "\(example.name): missing \(word) in \(output)")
        }
        for word in example.mustNotContain {
            #expect(!lowercasedWords(unguarded).contains(word), "\(example.name): unexpected \(word) in \(unguarded)")
        }
    }

    /// Runs last (serialized suite): frees the model before the process exits.
    @Test func zzUnload() async {
        await LlamaTestModel.cleaner.unload()
    }

    @Test func stripsThinkingBlocks() {
        #expect(LlamaCleaner.stripThinking("<think>\nhmm\n</think>\n\nHallo.") == "\n\nHallo.")
        #expect(LlamaCleaner.stripThinking("Hallo.") == "Hallo.")
    }
}
