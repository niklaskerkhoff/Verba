import Foundation
import Observation
import VerbaCore

/// A problem detected by the bar itself (outside the session).
enum BarNotice: Equatable {
    case microphoneDenied
}

/// View state of the bar around the current session.
@MainActor
@Observable
final class BarModel {
    let session: DictationSession
    let services: AppServices
    var notice: BarNotice?
    /// Whether the bar has keyboard focus.
    var isKey = false
    var openSettings: () -> Void = {}

    init(session: DictationSession, services: AppServices) {
        self.session = session
        self.services = services
    }
}
