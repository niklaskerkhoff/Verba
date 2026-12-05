import Foundation
import Observation
import VerbaCore

/// User settings, persisted in UserDefaults.
@MainActor
@Observable
final class Preferences {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        language = defaults.string(forKey: Key.language).flatMap(DictationLanguage.init(rawValue:)) ?? .default
        retention = defaults.string(forKey: Key.retention).flatMap(HistoryRetention.init(rawValue:)) ?? .default
        transcriptionModel = defaults.string(forKey: Key.transcriptionModel).flatMap(TranscriptionModelID.init(rawValue:))
        cleanupModel = defaults.string(forKey: Key.cleanupModel).flatMap(CleanupModelID.init(rawValue:))
    }

    var language: DictationLanguage {
        didSet { defaults.set(language.rawValue, forKey: Key.language) }
    }

    var retention: HistoryRetention {
        didSet { defaults.set(retention.rawValue, forKey: Key.retention) }
    }

    /// The model chosen by the user, `nil` if never chosen.
    var transcriptionModel: TranscriptionModelID? {
        didSet { defaults.set(transcriptionModel?.rawValue, forKey: Key.transcriptionModel) }
    }

    /// The cleanup model chosen by the user, `nil` if never chosen.
    var cleanupModel: CleanupModelID? {
        didSet { defaults.set(cleanupModel?.rawValue, forKey: Key.cleanupModel) }
    }

    private enum Key {
        static let language = "language"
        static let retention = "historyRetention"
        static let transcriptionModel = "transcriptionModel"
        static let cleanupModel = "cleanupModel"
    }
}
