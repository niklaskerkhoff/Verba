import Testing
import VerbaCore
@testable import Verba

/// App-level tests. Most logic lives in the VerbaCore package and is tested
/// there with `swift test`.
struct VerbaTests {
    @Test func debugBuildsUseDebugPaths() {
        #expect(AppEnvironment.paths == VerbaPaths.debug)
    }
}
