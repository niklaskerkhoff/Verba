import Foundation
import Testing
@testable import VerbaCore

struct HistoryReprocessingTests {
    let temp = TemporaryDirectory()

    private func makeStore() -> HistoryStore {
        HistoryStore(directory: temp.url.appending(path: "History"))
    }

    @Test func replacesTextAndModelsButKeepsTheRest() async throws {
        let store = makeStore()
        let app = TargetApp(bundleIdentifier: "com.apple.mail", name: "Mail", processIdentifier: 1)
        let entry = HistoryEntry(
            date: Date(timeIntervalSince1970: 1_800_000_000),
            rawTranscript: "alt", cleanedText: "Alt.", targetApp: app, status: .inserted,
            duration: 3, transcriptionModel: "old", cleanupModel: nil
        )
        try FileManager.default.copyItem(at: Fixtures.url("de_short"), to: store.prepareAudioURL(for: entry.id))
        try store.save(entry)

        let processor = FakeProcessor(text: "Neu.", raw: "äh neu")
        let updated = try await HistoryReprocessing.reprocess(id: entry.id, in: store, with: processor)

        #expect(updated.rawTranscript == "äh neu")
        #expect(updated.cleanedText == "Neu.")
        #expect(updated.transcriptionModel == "fake")
        #expect(updated.cleanupModel == "fake-cleaner")
        #expect(updated.status == .inserted)
        #expect(updated.date == entry.date)
        #expect(updated.targetApp == app)
        #expect(store.entry(id: entry.id) == updated)
    }

    @Test func failsWithoutAudio() async throws {
        let store = makeStore()
        let entry = HistoryEntry(rawTranscript: "x", status: .cancelled)
        try store.save(entry)
        await #expect(throws: HistoryReprocessing.Failure.audioMissing) {
            try await HistoryReprocessing.reprocess(id: entry.id, in: store, with: FakeProcessor(text: "y"))
        }
        #expect(store.entry(id: entry.id)?.text == "x")
    }

    @Test func failsForUnknownEntry() async throws {
        await #expect(throws: HistoryReprocessing.Failure.entryMissing) {
            try await HistoryReprocessing.reprocess(id: UUID(), in: makeStore(), with: FakeProcessor(text: "y"))
        }
    }

    @Test func storePostsChangeNotifications() async throws {
        let store = makeStore()
        let counter = NotificationCounter(name: HistoryStore.didChangeNotification, object: store)
        let entry = HistoryEntry(rawTranscript: "x", status: .saved)
        try store.save(entry)
        try store.delete(id: entry.id)
        store.purge(olderThan: 60) // nothing to remove: no notification
        #expect(counter.count == 2)
    }
}

/// Counts notifications posted synchronously on the current thread.
final class NotificationCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var _count = 0
    private var token: NSObjectProtocol?
    var count: Int { lock.withLock { _count } }

    init(name: Notification.Name, object: AnyObject) {
        token = NotificationCenter.default.addObserver(forName: name, object: object, queue: nil) { [weak self] _ in
            guard let self else { return }
            self.lock.withLock { self._count += 1 }
        }
    }

    deinit {
        if let token { NotificationCenter.default.removeObserver(token) }
    }
}
