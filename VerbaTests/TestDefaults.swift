import Foundation
@testable import Verba

/// Preferences for tests, stored as a plist in `TestOutput/Preferences`
/// instead of `~/Library/Preferences` (a suite name that is an absolute path
/// makes UserDefaults use that file).
enum TestDefaults {
    static func make(_ name: String = "verba-tests-\(UUID().uuidString)") -> UserDefaults {
        let directory = AppEnvironment.testOutputDirectory.appending(path: "Preferences", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return UserDefaults(suiteName: directory.appending(path: name).path)!
    }
}
