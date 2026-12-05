import AppKit
import Foundation
import VerbaCore

/// Writes one JSON line per text-field detection to
/// `Logs/focus-detection.jsonl` (see `AppEnvironment.logsDirectory`).
///
/// Purpose: find out why detection in Electron apps (e.g. Claude) works only
/// sometimes. Logging only; it does not change what Verba detects or does.
/// Text content is never logged, only roles, timings and results.
@MainActor
final class FocusLog {
    static let shared = FocusLog(directory: AppEnvironment.logsDirectory)

    enum Trigger: String, Encodable {
        /// The hotkey opened the bar.
        case hotkey
        /// The bar appeared and got keyboard focus (target re-read).
        case barShown
        /// The user clicked back into the bar (target re-read).
        case clickBack
        /// A later look at the same app, only for the log.
        case followUp
    }

    /// One line in the log.
    struct Record: Encodable {
        var time: String
        var event: String
        var session: String
        var trigger: Trigger?
        /// For follow-ups: milliseconds after the detection they follow.
        var delayMilliseconds: Int?
        var app: String?
        var bundleIdentifier: String?
        var processIdentifier: Int32?
        var framework: AppFramework?
        var accessibilityTrusted: Bool?
        /// The decision: does Enter insert (`true`) or save a note (`false`)?
        var isTextField: Bool?
        /// Milliseconds since Verba last queried this app (any session).
        var millisecondsSinceLastQuery: Int?
        /// Milliseconds since this app became the active app, if seen.
        var millisecondsSinceAppActivated: Int?
        var diagnostics: FocusDiagnostics?
        /// Outcome records: how the dictation ended.
        var outcome: String?
        var insertedAnyway: Bool?
    }

    /// Follow-up looks at Electron and Chromium apps after a failed detection,
    /// to see whether the tree shows a text field a little later.
    static let followUpDelays: [Int] = [150, 500, 1500]

    private let fileURL: URL
    private let queue = DispatchQueue(label: "Verba.FocusLog")
    private var lastQuery: [pid_t: ContinuousClock.Instant] = [:]
    private var activated: [pid_t: ContinuousClock.Instant] = [:]
    private var frameworks: [String: AppFramework] = [:]
    private var observer: NSObjectProtocol?
    /// Sessions in which "Insert anyway" was clicked.
    private var insertedAnyway: Set<UUID> = []

    init(directory: URL) {
        fileURL = directory.appending(path: "focus-detection.jsonl")
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let pid = app?.processIdentifier else { return }
            let now = ContinuousClock.now
            MainActor.assumeIsolated { self?.activated[pid] = now }
        }
    }

    /// Captures the target and logs what the detection saw.
    func captureTarget(trigger: Trigger, session: UUID) -> DictationTarget {
        let (target, diagnostics) = FocusReader.captureTargetWithDiagnostics()
        log(target: target, diagnostics: diagnostics, trigger: trigger, session: session)
        if let app = target.app, !target.isTextField, target.accessibilityTrusted,
           framework(of: app) != .other {
            scheduleFollowUps(for: app, session: session)
        }
        return target
    }

    func noteInsertAnyway(session: UUID) {
        insertedAnyway.insert(session)
    }

    /// Logs how a dictation ended, to match detections with what the user did.
    func logOutcome(session: DictationSession, logID: UUID) {
        guard case .finished(let status) = session.phase else { return }
        var record = Record(time: Self.timestamp(), event: "outcome", session: Self.shortID(logID))
        record.app = session.target.app?.name
        record.bundleIdentifier = session.target.app?.bundleIdentifier
        record.isTextField = session.target.isTextField
        record.outcome = status.rawValue
        record.insertedAnyway = insertedAnyway.remove(logID) != nil
        write(record)
    }

    private func log(target: DictationTarget, diagnostics: FocusDiagnostics?, trigger: Trigger,
                     session: UUID, delay: Int? = nil) {
        let now = ContinuousClock.now
        var record = Record(time: Self.timestamp(), event: "detect", session: Self.shortID(session))
        record.trigger = trigger
        record.delayMilliseconds = delay
        record.accessibilityTrusted = target.accessibilityTrusted
        record.isTextField = target.isTextField
        record.diagnostics = diagnostics
        if let app = target.app {
            let pid = app.processIdentifier
            record.app = app.name
            record.bundleIdentifier = app.bundleIdentifier
            record.processIdentifier = pid
            record.framework = framework(of: app)
            record.millisecondsSinceLastQuery = lastQuery[pid].map { Self.milliseconds(now - $0) }
            record.millisecondsSinceAppActivated = activated[pid].map { Self.milliseconds(now - $0) }
            lastQuery[pid] = now
        }
        write(record)
    }

    private func scheduleFollowUps(for app: TargetApp, session: UUID) {
        let pid = app.processIdentifier
        Task { @MainActor [weak self] in
            var elapsed = 0
            for delay in Self.followUpDelays {
                try? await Task.sleep(for: .milliseconds(delay - elapsed))
                elapsed = delay
                guard let self else { return }
                // Only while the same app is still in front; otherwise the
                // result would describe something else.
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return }
                let diagnostics = FocusReader.diagnose(pid: pid)
                let target = DictationTarget(app: app, focusedElement: diagnostics.element, accessibilityTrusted: true)
                self.log(target: target, diagnostics: diagnostics, trigger: .followUp, session: session, delay: delay)
                if target.isTextField { return }
            }
        }
    }

    private func framework(of app: TargetApp) -> AppFramework {
        let key = app.bundleIdentifier ?? "pid-\(app.processIdentifier)"
        if let known = frameworks[key] { return known }
        let url = NSRunningApplication(processIdentifier: app.processIdentifier)?.bundleURL
        let framework = AppFramework.detect(bundleURL: url)
        frameworks[key] = framework
        return framework
    }

    private func write(_ record: Record) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard var data = try? encoder.encode(record) else { return }
        data.append(0x0A)
        let url = fileURL
        queue.async {
            Self.append(data, to: url)
        }
    }

    /// Appends a line; keeps one older file once the log passes 5 MB.
    nonisolated private static func append(_ data: Data, to url: URL) {
        let manager = FileManager.default
        try? manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let size = (try? manager.attributesOfItem(atPath: url.path))?[.size] as? Int, size > 5_000_000 {
            let old = url.deletingPathExtension().appendingPathExtension("1.jsonl")
            try? manager.removeItem(at: old)
            try? manager.moveItem(at: url, to: old)
        }
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: url)
        }
    }

    private static func timestamp() -> String {
        Date().formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true, timeZone: .current))
    }

    private static func shortID(_ id: UUID) -> String {
        String(id.uuidString.prefix(8))
    }

    private static func milliseconds(_ duration: Duration) -> Int {
        Int((duration / .milliseconds(1)).rounded())
    }
}
