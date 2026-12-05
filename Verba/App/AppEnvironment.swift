import Foundation
import VerbaCore

/// Build-configuration dependent settings.
nonisolated enum AppEnvironment {
    /// Where models, history and notes go.
    ///
    /// - Release: `~/Library/Application Support/Verba`, notes on the Desktop.
    /// - Debug (run from Xcode, used for real dictation as well): models and
    ///   history in `Verba-Debug`, notes on the Desktop.
    /// - Test runs (unit and UI tests, or `-VerbaDataDirectory <folder>`):
    ///   everything in a throwaway folder, by default `TestOutput/` in the
    ///   project, never the Desktop.
    static let paths: VerbaPaths = {
        if let directory = UserDefaults.standard.string(forKey: "VerbaDataDirectory") {
            return .temporary(in: URL(filePath: directory, directoryHint: .isDirectory))
        }
        if isRunningUnitTests || isUITesting {
            return .temporary(in: testOutputDirectory.appending(path: "App", directoryHint: .isDirectory))
        }
        #if DEBUG
        return .debug
        #else
        return .production
        #endif
    }()

    /// The project folder this build was compiled from. Only meaningful on
    /// the development Mac.
    static let projectDirectory = URL(filePath: #filePath)
        .deletingLastPathComponent() // App
        .deletingLastPathComponent() // Verba
        .deletingLastPathComponent()

    /// Throwaway output of test runs (ignored by git).
    static var testOutputDirectory: URL {
        projectDirectory.appending(path: "TestOutput", directoryHint: .isDirectory)
    }

    /// Diagnostic logs. Debug builds write into `Logs/` in the project (ignored
    /// by git) so they can be read during development; release builds (or a
    /// build whose project folder is gone) use `~/Library/Logs/Verba`. Test
    /// runs log into their throwaway folder.
    static let logsDirectory: URL = {
        if UserDefaults.standard.string(forKey: "VerbaDataDirectory") != nil || isRunningUnitTests || isUITesting {
            return paths.root.appending(path: "Logs", directoryHint: .isDirectory)
        }
        #if DEBUG
        if FileManager.default.fileExists(atPath: projectDirectory.appending(path: "Verba.xcodeproj").path) {
            return projectDirectory.appending(path: "Logs", directoryHint: .isDirectory)
        }
        #endif
        return FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appending(path: "Logs/Verba", directoryHint: .isDirectory)
    }()

    /// True while the app runs as the host of the unit tests.
    static var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    /// UI tests: play this audio file instead of recording from the microphone.
    static var uiTestAudioURL: URL? {
        UserDefaults.standard.string(forKey: "VerbaUITestAudio").map { URL(filePath: $0) }
    }

    /// UI tests: skip transcription and return this text.
    static var uiTestTranscript: String? {
        UserDefaults.standard.string(forKey: "VerbaUITestTranscript")
    }

    static var isUITesting: Bool { uiTestTranscript != nil }
}
