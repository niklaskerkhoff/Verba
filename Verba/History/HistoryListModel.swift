import AppKit
import Foundation
import Observation
import VerbaCore

/// The entries shown in Settings → History and the actions on them.
@Observable
final class HistoryListModel {
    private(set) var entries: [HistoryEntry] = []
    /// Entries currently being transcribed again.
    private(set) var reprocessing: Set<UUID> = []
    private(set) var errors: [UUID: String] = [:]

    private let services: AppServices
    @ObservationIgnored private var observer: NotificationObserver?

    init(services: AppServices) {
        self.services = services
        reload()
        observer = NotificationObserver(name: HistoryStore.didChangeNotification, object: services.history) { [weak self] in
            self?.reload()
        }
    }

    func reload() {
        entries = services.history.entries()
    }

    func copy(_ entry: HistoryEntry) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(entry.text, forType: .string)
    }

    /// The app the dictation was meant for, if it is still running.
    ///
    /// Inserting from the history goes to that app (into whatever field is
    /// focused there now), since Settings is in front when the button is
    /// clicked.
    func insertionTarget(for entry: HistoryEntry) -> NSRunningApplication? {
        guard let bundleIdentifier = entry.targetApp?.bundleIdentifier,
              bundleIdentifier != Bundle.main.bundleIdentifier
        else { return nil }
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first
    }

    func insert(_ entry: HistoryEntry) async {
        guard let app = insertionTarget(for: entry) else { return }
        errors[entry.id] = nil
        let target = DictationTarget(
            app: TargetApp(bundleIdentifier: app.bundleIdentifier, name: app.localizedName, processIdentifier: app.processIdentifier),
            focusedElement: nil,
            accessibilityTrusted: Permissions.accessibilityTrusted
        )
        do {
            try await PasteboardTextInserter().insert(entry.text, into: target)
        } catch InsertionError.accessibilityRequired {
            errors[entry.id] = String(localized: "Verba needs Accessibility access to insert text.")
        } catch {
            errors[entry.id] = error.localizedDescription
        }
    }

    /// Transcribes the recording again with the currently selected models.
    func reprocess(_ entry: HistoryEntry) async {
        guard !reprocessing.contains(entry.id) else { return }
        reprocessing.insert(entry.id)
        errors[entry.id] = nil
        defer { reprocessing.remove(entry.id) }
        services.prepareModels()
        do {
            try await HistoryReprocessing.reprocess(id: entry.id, in: services.history, with: services.makeProcessor())
        } catch HistoryReprocessing.Failure.audioMissing {
            errors[entry.id] = String(localized: "The recording of this dictation is no longer available.")
        } catch HistoryReprocessing.Failure.entryMissing {
            errors[entry.id] = String(localized: "The dictation no longer exists.")
        } catch {
            errors[entry.id] = error.localizedDescription
        }
        reload()
    }

    func hasAudio(_ entry: HistoryEntry) -> Bool {
        services.history.hasAudio(id: entry.id)
    }

    func delete(_ entry: HistoryEntry) {
        try? services.history.delete(id: entry.id)
    }
}

/// Observes a notification on the main queue until released.
nonisolated final class NotificationObserver: @unchecked Sendable {
    private let token: NSObjectProtocol

    init(name: Notification.Name, object: AnyObject?, handler: @escaping @MainActor () -> Void) {
        token = NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { _ in
            MainActor.assumeIsolated { handler() }
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(token)
    }
}
