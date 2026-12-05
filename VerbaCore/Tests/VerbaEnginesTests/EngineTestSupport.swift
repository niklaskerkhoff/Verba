import Foundation
import Testing
@testable import VerbaEngines

enum EngineFixtures {
    static let directory = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "Fixtures")

    static func url(_ name: String) -> URL {
        directory.appending(path: "\(name).m4a")
    }

    /// Throwaway folder for test output inside the project (`TestOutput/`,
    /// ignored by git).
    static let outputDirectory: URL = {
        let url = URL(filePath: #filePath)
            .deletingLastPathComponent() // VerbaEnginesTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // VerbaCore
            .deletingLastPathComponent() // project root
            .appending(path: "TestOutput", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    /// Models for tests are cached outside the app's data: ~/Library/Caches/Verba-Tests.
    static let cacheDirectory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appending(path: "Verba-Tests", directoryHint: .isDirectory)

    static let whisperStore = WhisperModelStore(baseDirectory: cacheDirectory.appending(path: "WhisperKit"))
}

/// Lower-cased words without punctuation, for fuzzy comparisons of transcripts.
func words(_ text: String) -> [String] {
    text.lowercased()
        .components(separatedBy: CharacterSet.letters.union(.decimalDigits).inverted)
        .filter { !$0.isEmpty }
}
