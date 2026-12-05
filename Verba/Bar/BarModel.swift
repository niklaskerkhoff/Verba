import Foundation
import Observation
import VerbaCore

/// A problem detected by the bar itself (outside the session).
enum BarNotice: Equatable {
    case microphoneDenied
}

/// The popovers of the model chips below the bar.
enum BarPopover: Equatable {
    case transcription
    case cleanup
}

/// View state of the bar around the current session.
@MainActor
@Observable
final class BarModel {
    let session: DictationSession
    let services: AppServices
    /// Identifies this dictation in the focus log.
    let logID: UUID
    var notice: BarNotice?
    /// Whether the bar has keyboard focus.
    var isKey = false
    /// The model popover that is open, if any. Esc closes it first.
    var openPopover: BarPopover?
    /// Whether the bar had keyboard focus before (the first time is when it
    /// appears, later ones are the user clicking back into it).
    @ObservationIgnored var hasBeenKey = false
    var openSettings: () -> Void = {}

    init(session: DictationSession, services: AppServices, logID: UUID = UUID()) {
        self.session = session
        self.services = services
        self.logID = logID
    }

    /// Esc: closes an open model popover first; otherwise cancels.
    func escape() {
        if openPopover != nil {
            openPopover = nil
        } else {
            session.cancel()
        }
    }

    /// "Insert anyway" (mouse only): inserts although no text field was detected.
    func insertAnyway() {
        if !session.insertsOnEnter {
            FocusLog.shared.noteInsertAnyway(session: logID)
        }
        session.insertAnyway()
    }
}
