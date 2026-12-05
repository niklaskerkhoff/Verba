import Foundation
import Testing
@testable import VerbaCore

struct VerbaPathsTests {
    @Test func debugLayoutStaysOutOfProductionAndDesktop() {
        let paths = VerbaPaths.debug
        #expect(paths.root.lastPathComponent == "Verba-Debug")
        #expect(paths.notesDirectory.path.hasPrefix(paths.root.path))
        #expect(paths.modelsDirectory.lastPathComponent == "Models")
        #expect(paths.historyDirectory.lastPathComponent == "History")
    }

    @Test func temporaryLayoutIsSelfContained() {
        let dir = URL(filePath: "/tmp/verba-test")
        let paths = VerbaPaths.temporary(in: dir)
        #expect(paths.notesDirectory.path.hasPrefix(dir.path))
        #expect(paths.historyDirectory.path.hasPrefix(dir.path))
    }
}
