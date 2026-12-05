import Foundation

/// Stores dictations as plain files:
///
///     History/<uuid>/audio.m4a
///     History/<uuid>/entry.json
///
/// No database: entries are small, there are few of them (retention is at
/// most a day) and plain files are easy to inspect and delete.
public final class HistoryStore: @unchecked Sendable {
    public static let audioFileName = "audio.m4a"
    public static let entryFileName = "entry.json"
    /// Posted (with the store as object) after an entry was saved or deleted.
    public static let didChangeNotification = Notification.Name("VerbaHistoryDidChange")

    public let directory: URL
    private let fileManager = FileManager.default
    private let lock = NSLock()

    public init(directory: URL) {
        self.directory = directory
    }

    public func entryDirectory(for id: UUID) -> URL {
        directory.appending(path: id.uuidString, directoryHint: .isDirectory)
    }

    public func audioURL(for id: UUID) -> URL {
        entryDirectory(for: id).appending(path: Self.audioFileName)
    }

    /// Creates the directory for a new entry and returns the URL the audio should be recorded to.
    public func prepareAudioURL(for id: UUID) throws -> URL {
        try fileManager.createDirectory(at: entryDirectory(for: id), withIntermediateDirectories: true)
        return audioURL(for: id)
    }

    public func save(_ entry: HistoryEntry) throws {
        try lock.withLock {
            let folder = entryDirectory(for: entry.id)
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            let data = try Self.encoder.encode(entry)
            try data.write(to: folder.appending(path: Self.entryFileName), options: .atomic)
        }
        postChange()
    }

    public func entry(id: UUID) -> HistoryEntry? {
        let url = entryDirectory(for: id).appending(path: Self.entryFileName)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? Self.decoder.decode(HistoryEntry.self, from: data)
    }

    /// All entries, newest first. Folders without a readable `entry.json` are skipped.
    public func entries() -> [HistoryEntry] {
        lock.lock(); defer { lock.unlock() }
        guard let folders = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
            return []
        }
        return folders.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appending(path: Self.entryFileName)) else { return nil }
            return try? Self.decoder.decode(HistoryEntry.self, from: data)
        }
        .sorted { $0.date > $1.date }
    }

    public func hasAudio(id: UUID) -> Bool {
        fileManager.fileExists(atPath: audioURL(for: id).path)
    }

    public func delete(id: UUID) throws {
        try lock.withLock {
            let folder = entryDirectory(for: id)
            if fileManager.fileExists(atPath: folder.path) {
                try fileManager.removeItem(at: folder)
            }
        }
        postChange()
    }

    /// Deletes entries (and their audio) older than `retention`.
    ///
    /// Folders without `entry.json` (e.g. a recording interrupted by a crash)
    /// are judged by their creation date.
    @discardableResult
    public func purge(olderThan retention: TimeInterval, now: Date = Date()) -> [UUID] {
        let removed = lock.withLock { removeEntries(olderThan: retention, now: now) }
        if !removed.isEmpty { postChange() }
        return removed
    }

    private func removeEntries(olderThan retention: TimeInterval, now: Date) -> [UUID] {
        let cutoff = now.addingTimeInterval(-retention)
        guard let folders = try? fileManager.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.creationDateKey]
        ) else { return [] }

        var removed: [UUID] = []
        for folder in folders {
            guard let id = UUID(uuidString: folder.lastPathComponent) else { continue }
            let date: Date?
            if let data = try? Data(contentsOf: folder.appending(path: Self.entryFileName)),
               let entry = try? Self.decoder.decode(HistoryEntry.self, from: data) {
                date = entry.date
            } else {
                date = (try? folder.resourceValues(forKeys: [.creationDateKey]))?.creationDate
            }
            if let date, date < cutoff {
                try? fileManager.removeItem(at: folder)
                removed.append(id)
            }
        }
        return removed
    }

    private func postChange() {
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
