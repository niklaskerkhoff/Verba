import Foundation

/// One dictation, stored as `History/<id>/entry.json` next to `audio.m4a`.
public struct HistoryEntry: Codable, Sendable, Identifiable, Equatable {
    public enum Status: String, Codable, Sendable, CaseIterable {
        /// The text was inserted into a text field.
        case inserted
        /// The text was saved as a note.
        case saved
        /// The dictation was cancelled with Esc.
        case cancelled
    }

    public var id: UUID
    public var date: Date
    public var rawTranscript: String?
    public var cleanedText: String?
    public var targetApp: TargetApp?
    public var status: Status
    public var duration: TimeInterval?
    public var transcriptionModel: String?
    public var cleanupModel: String?
    /// File name of the note, for entries with status `saved`.
    public var noteFileName: String?

    public init(
        id: UUID = UUID(),
        date: Date = Date(),
        rawTranscript: String? = nil,
        cleanedText: String? = nil,
        targetApp: TargetApp? = nil,
        status: Status,
        duration: TimeInterval? = nil,
        transcriptionModel: String? = nil,
        cleanupModel: String? = nil,
        noteFileName: String? = nil
    ) {
        self.id = id
        self.date = date
        self.rawTranscript = rawTranscript
        self.cleanedText = cleanedText
        self.targetApp = targetApp
        self.status = status
        self.duration = duration
        self.transcriptionModel = transcriptionModel
        self.cleanupModel = cleanupModel
        self.noteFileName = noteFileName
    }

    /// The best text available: the cleaned text, else the raw transcript.
    public var text: String {
        if let cleanedText, !cleanedText.isEmpty { return cleanedText }
        return rawTranscript ?? ""
    }
}

/// How long history entries (including audio) are kept.
public enum HistoryRetention: String, Codable, Sendable, CaseIterable, Identifiable {
    case tenMinutes
    case oneHour
    case fourHours
    case oneDay

    public static let `default`: HistoryRetention = .fourHours

    public var id: String { rawValue }

    public var interval: TimeInterval {
        switch self {
        case .tenMinutes: 10 * 60
        case .oneHour: 60 * 60
        case .fourHours: 4 * 60 * 60
        case .oneDay: 24 * 60 * 60
        }
    }
}
