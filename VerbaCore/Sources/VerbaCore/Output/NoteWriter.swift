import Foundation

/// Saves dictations as plain text files, e.g. `Verba 2026-12-05 12.46.txt`.
public struct NoteWriter: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// File name for a note created at `date` (local time).
    public static func fileName(for date: Date, timeZone: TimeZone = .current, suffix: Int? = nil) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let stamp = String(format: "%04d-%02d-%02d %02d.%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
        if let suffix {
            return "Verba \(stamp) (\(suffix)).txt"
        }
        return "Verba \(stamp).txt"
    }

    /// Writes `text` to a new file; never overwrites an existing note.
    @discardableResult
    public func write(_ text: String, date: Date = Date(), timeZone: TimeZone = .current) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var suffix: Int?
        while true {
            let url = directory.appending(path: Self.fileName(for: date, timeZone: timeZone, suffix: suffix))
            let content = text.hasSuffix("\n") ? text : text + "\n"
            do {
                // `withoutOverwriting` makes the existence check and the write atomic.
                try Data(content.utf8).write(to: url, options: [.withoutOverwriting])
                return url
            } catch CocoaError.fileWriteFileExists {
                suffix = (suffix ?? 1) + 1
            }
        }
    }
}
