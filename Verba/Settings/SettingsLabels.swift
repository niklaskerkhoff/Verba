import Foundation
import VerbaCore

extension DictationLanguage {
    var title: String {
        switch self {
        case .automatic: String(localized: "Automatic")
        case .german: String(localized: "German")
        case .english: String(localized: "English")
        }
    }
}

extension HistoryRetention {
    var title: String {
        switch self {
        case .tenMinutes: String(localized: "10 minutes")
        case .oneHour: String(localized: "1 hour")
        case .fourHours: String(localized: "4 hours")
        case .oneDay: String(localized: "1 day")
        }
    }
}

extension HistoryEntry.Status {
    var title: String {
        switch self {
        case .inserted: String(localized: "Inserted")
        case .saved: String(localized: "Saved as note")
        case .cancelled: String(localized: "Cancelled")
        }
    }
}
