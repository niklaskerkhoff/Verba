import Foundation
import Observation
import VerbaCore

/// A problem shown in the bar instead of the transcript.
enum BarNotice: Equatable {
    case microphoneDenied
    case accessibilityMissing
    case error(String)
}

/// View state of the bar around the current session.
@MainActor
@Observable
final class BarModel {
    let session: DictationSession
    var notice: BarNotice?
    var openSettings: () -> Void = {}

    init(session: DictationSession) {
        self.session = session
    }
}
