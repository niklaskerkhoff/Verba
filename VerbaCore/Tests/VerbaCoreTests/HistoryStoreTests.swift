import Foundation
import Testing
@testable import VerbaCore

struct HistoryStoreTests {
    let temp = TemporaryDirectory()
    var store: HistoryStore { HistoryStore(directory: temp.url.appending(path: "History")) }

    @Test func savesAndLoadsEntries() throws {
        let store = store
        let entry = HistoryEntry(
            date: Date(timeIntervalSince1970: 1_800_000_000),
            rawTranscript: "äh hallo welt",
            cleanedText: "Hallo Welt.",
            targetApp: TargetApp(bundleIdentifier: "com.apple.mail", name: "Mail", processIdentifier: 42),
            status: .inserted,
            duration: 2.5
        )
        try store.save(entry)
        #expect(store.entries() == [entry])
        #expect(store.entry(id: entry.id) == entry)
    }

    @Test func entryJSONIsReadable() throws {
        let store = store
        let entry = HistoryEntry(date: Date(timeIntervalSince1970: 1_800_000_000), rawTranscript: "Test", status: .cancelled)
        try store.save(entry)
        let json = try String(contentsOf: store.entryDirectory(for: entry.id).appending(path: "entry.json"), encoding: .utf8)
        #expect(json.contains("\"status\" : \"cancelled\""))
        #expect(json.contains("2027-01-15T08:00:00Z"))
    }

    @Test func entriesAreSortedNewestFirst() throws {
        let store = store
        let old = HistoryEntry(date: Date(timeIntervalSince1970: 1_000), status: .saved)
        let new = HistoryEntry(date: Date(timeIntervalSince1970: 2_000), status: .saved)
        try store.save(old)
        try store.save(new)
        #expect(store.entries().map(\.id) == [new.id, old.id])
    }

    @Test func purgeRemovesOldEntriesIncludingAudio() throws {
        let store = store
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let old = HistoryEntry(date: now.addingTimeInterval(-5 * 3600), status: .inserted)
        let recent = HistoryEntry(date: now.addingTimeInterval(-3 * 3600), status: .cancelled)
        for entry in [old, recent] {
            let audio = try store.prepareAudioURL(for: entry.id)
            try Data([1, 2, 3]).write(to: audio)
            try store.save(entry)
        }

        let removed = store.purge(olderThan: HistoryRetention.fourHours.interval, now: now)

        #expect(removed == [old.id])
        #expect(store.entries().map(\.id) == [recent.id])
        #expect(!FileManager.default.fileExists(atPath: store.entryDirectory(for: old.id).path))
        #expect(store.hasAudio(id: recent.id))
    }

    @Test func purgeRemovesOrphanedRecordingsByCreationDate() throws {
        let store = store
        let id = UUID()
        _ = try store.prepareAudioURL(for: id)
        // Orphan folder created "now": kept for a cutoff in the past, removed for one in the future.
        #expect(store.purge(olderThan: 60).isEmpty)
        #expect(store.purge(olderThan: 60, now: Date().addingTimeInterval(120)) == [id])
    }

    @Test func purgeIgnoresForeignFolders() throws {
        let store = store
        let foreign = store.directory.appending(path: "not-an-entry")
        try FileManager.default.createDirectory(at: foreign, withIntermediateDirectories: true)
        store.purge(olderThan: 0, now: Date().addingTimeInterval(3600))
        #expect(FileManager.default.fileExists(atPath: foreign.path))
    }

    @Test func deleteRemovesEntry() throws {
        let store = store
        let entry = HistoryEntry(status: .saved)
        try store.save(entry)
        try store.delete(id: entry.id)
        #expect(store.entries().isEmpty)
    }

    @Test(arguments: HistoryRetention.allCases)
    func retentionIntervals(retention: HistoryRetention) {
        let expected: [HistoryRetention: TimeInterval] = [.tenMinutes: 600, .oneHour: 3600, .fourHours: 14_400, .oneDay: 86_400]
        #expect(retention.interval == expected[retention])
        #expect(HistoryRetention.default == .fourHours)
    }

    @Test func textPrefersCleanedText() {
        #expect(HistoryEntry(rawTranscript: "raw", cleanedText: "clean", status: .saved).text == "clean")
        #expect(HistoryEntry(rawTranscript: "raw", cleanedText: "", status: .saved).text == "raw")
        #expect(HistoryEntry(status: .cancelled).text == "")
    }
}
