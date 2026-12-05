import Foundation
import Testing
import VerbaCore
@testable import VerbaEngines

/// Runs only where Apple Intelligence is available and enabled.
@Suite(.serialized, .timeLimit(.minutes(5)), .enabled(if: FoundationModelsCleaner.availability.isAvailable))
struct FoundationModelsCleanerTests {
    @Test(arguments: CleanupExample.all)
    func cleansExample(_ example: CleanupExample) async throws {
        let guarded = GuardedCleaner(base: FoundationModelsCleaner())
        let output = try await guarded.clean(example.transcript, context: example.context)
        let words = lowercasedWords(output)
        print("[\(example.name)] \(output.replacingOccurrences(of: "\n", with: "⏎"))")
        for word in example.mustContain {
            #expect(words.contains(word), "\(example.name): missing \(word) in \(output)")
        }
        for word in example.mustNotContain {
            #expect(!words.contains(word), "\(example.name): unexpected \(word) in \(output)")
        }
    }
}
