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
}
