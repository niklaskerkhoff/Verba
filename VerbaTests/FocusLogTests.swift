import Foundation
import Testing
import VerbaCore
@testable import Verba

@MainActor
struct FocusLogTests {
    let directory = AppEnvironment.testOutputDirectory.appending(path: "verba-focuslog-\(UUID())")

    func lines() async throws -> [[String: Any]] {
        let file = directory.appending(path: "focus-detection.jsonl")
        let deadline = ContinuousClock.now + .seconds(3)
        while !FileManager.default.fileExists(atPath: file.path), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try await Task.sleep(for: .milliseconds(100))
        let text = try String(contentsOf: file, encoding: .utf8)
        return try text.split(separator: "\n").map {
            try #require(JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any])
        }
    }

    @Test func writesOneJSONLinePerDetection() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let log = FocusLog(directory: directory)
        let session = UUID()
        _ = log.captureTarget(trigger: .hotkey, session: session)
        let records = try await lines()
        let first = try #require(records.first)
        #expect(first["event"] as? String == "detect")
        #expect(first["trigger"] as? String == "hotkey")
        #expect(first["session"] as? String == String(session.uuidString.prefix(8)))
        #expect(first["isTextField"] is Bool)
    }
}
