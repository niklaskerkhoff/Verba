import Foundation
import Testing
@testable import VerbaCore

struct VerbaPathsTests {
    @Test func debugLayoutKeepsDataApartButWritesNotesToTheDesktop() {
        let paths = VerbaPaths.debug
        #expect(paths.root.lastPathComponent == "Verba-Debug")
        #expect(paths.notesDirectory == VerbaPaths.production.notesDirectory)
        #expect(paths.modelsDirectory.lastPathComponent == "Models")
        #expect(paths.historyDirectory.lastPathComponent == "History")
    }

    @Test func temporaryLayoutIsSelfContained() {
        let dir = TestOutput.directory.appending(path: "paths")
        let paths = VerbaPaths.temporary(in: dir)
        #expect(paths.notesDirectory.path.hasPrefix(dir.path))
        #expect(paths.historyDirectory.path.hasPrefix(dir.path))
    }
}
