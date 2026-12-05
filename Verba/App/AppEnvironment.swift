import Foundation
import VerbaCore

/// Build-configuration dependent settings.
nonisolated enum AppEnvironment {
    /// Debug builds keep all data (models, history, notes) in
    /// `~/Library/Application Support/Verba-Debug` so that development never
    /// touches the production data or the Desktop.
    static var paths: VerbaPaths {
        #if DEBUG
        return .debug
        #else
        return .production
        #endif
    }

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
