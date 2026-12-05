import Foundation
import Testing
import VerbaCore
@testable import Verba

@MainActor
struct HistoryListModelTests {
    let temp = FileManager.default.temporaryDirectory.appending(path: "verba-history-\(UUID())")

    func makeServices() -> AppServices {
        let suite = "verba-history-tests-\(UUID())"
        return AppServices(
            paths: VerbaPaths.temporary(in: temp),
            preferences: Preferences(defaults: UserDefaults(suiteName: suite)!)
        )
    }

    @Test func followsTheStore() async throws {
        defer { try? FileManager.default.removeItem(at: temp) }
        let services = makeServices()
        let model = HistoryListModel(services: services)
        #expect(model.entries.isEmpty)

        let entry = HistoryEntry(rawTranscript: "Hallo", status: .saved)
        try services.history.save(entry)
        // The notification is delivered on the main queue.
        try await waitFor { model.entries.map(\.id) == [entry.id] }

        model.delete(entry)
        try await waitFor { model.entries.isEmpty }
    }

    @Test func purgeUsesTheRetentionSetting() throws {
        defer { try? FileManager.default.removeItem(at: temp) }
        let services = makeServices()
        services.preferences.retention = .tenMinutes
        let old = HistoryEntry(date: Date().addingTimeInterval(-11 * 60), rawTranscript: "alt", status: .inserted)
        let recent = HistoryEntry(date: Date().addingTimeInterval(-9 * 60), rawTranscript: "neu", status: .inserted)
        try services.history.save(old)
        try services.history.save(recent)

        services.purgeHistory()
        #expect(services.history.entries().map(\.id) == [recent.id])
    }

    @Test func noInsertionTargetForUnknownApps() {
        defer { try? FileManager.default.removeItem(at: temp) }
        let model = HistoryListModel(services: makeServices())
        let entry = HistoryEntry(
            rawTranscript: "x",
            targetApp: TargetApp(bundleIdentifier: "invalid.verba.not-running", name: "Nope", processIdentifier: 1),
            status: .inserted
        )
        #expect(model.insertionTarget(for: entry) == nil)
        #expect(model.insertionTarget(for: HistoryEntry(rawTranscript: "x", status: .saved)) == nil)
    }

    private func waitFor(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(condition())
    }
}
