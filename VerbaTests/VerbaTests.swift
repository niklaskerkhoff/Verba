import Foundation
import Testing
import VerbaCore
@testable import Verba

/// App-level tests. Most logic lives in the VerbaCore package and is tested
/// there with `swift test`.
struct VerbaTests {
    /// Test runs never touch the Desktop or the app's data: everything goes
    /// to `TestOutput/` in the project.
    @Test func testRunsUseTheThrowawayFolder() {
        let paths = AppEnvironment.paths
        let output = AppEnvironment.testOutputDirectory.path
        #expect(paths.root.path.hasPrefix(output))
        #expect(paths.notesDirectory.path.hasPrefix(output))
        #expect(AppEnvironment.logsDirectory.path.hasPrefix(output))
    }

    @Test func projectDirectoryIsThisCheckout() {
        let project = AppEnvironment.projectDirectory.appending(path: "Verba.xcodeproj")
        #expect(FileManager.default.fileExists(atPath: project.path))
    }
}
