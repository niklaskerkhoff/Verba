import AppKit
import SwiftUI
import Testing
import VerbaCore
@testable import Verba

/// Renders the bar in different phases to PNG files for a visual check.
/// Only runs when `VERBA_RENDER_SNAPSHOTS` names an output directory
/// (with xcodebuild: `TEST_RUNNER_VERBA_RENDER_SNAPSHOTS=<dir>`).
/// Liquid Glass is not rendered by `ImageRenderer`; this checks layout only.
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["VERBA_RENDER_SNAPSHOTS"] != nil))
struct BarSnapshotTests {
    let output = URL(filePath: ProcessInfo.processInfo.environment["VERBA_RENDER_SNAPSHOTS"] ?? AppEnvironment.testOutputDirectory.appending(path: "Snapshots").path)
    let temp = AppEnvironment.testOutputDirectory.appending(path: "verba-snapshots-\(UUID())")

    struct Processor: DictationProcessing {
        let text: String
        func process(audioURL: URL, target: DictationTarget) async throws -> ProcessedText {
            ProcessedText(rawTranscript: text, text: text)
        }
    }

    struct NoInsert: TextInserting {
        func insert(_ text: String, into target: DictationTarget) async throws {}
    }

    func makeModel(textField: Bool) -> BarModel {
        let paths = VerbaPaths.temporary(in: temp)
        let services = AppServices(paths: paths, preferences: Preferences(defaults: TestDefaults.make("verba-snapshots")))
        let target = DictationTarget(
            app: TargetApp(bundleIdentifier: "com.apple.TextEdit", name: "TextEdit", processIdentifier: 1),
            focusedElement: textField ? FocusedElementInfo(role: "AXTextArea", isValueSettable: true) : nil,
            accessibilityTrusted: true
        )
        let session = DictationSession(
            target: target,
            audioSource: FileAudioSource(url: URL(filePath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent()
                .appending(path: "VerbaCore/Tests/Fixtures/de_short.m4a")),
            history: services.history,
            processor: { Processor(text: "Das Meeting morgen beginnt um zehn Uhr. Bitte bring die Unterlagen mit.") },
            inserter: NoInsert(),
            noteWriter: services.noteWriter
        )
        let model = BarModel(session: session, services: services)
        model.isKey = true
        return model
    }

    func waitForReview(_ model: BarModel) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while model.session.phase != .review, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(model.session.phase == .review)
    }

    func render(_ model: BarModel, name: String) throws {
        try render(
            BarView(model: model)
                .padding(20)
                .background(Color(white: 0.8)),
            name: name
        )
    }

    func render(_ view: some View, size: NSSize? = nil, name: String) throws {
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size ?? hosting.fittingSize)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = hosting
        // Offscreen windows count as occluded once the screen is unlocked, and
        // SwiftUI stops drawing them. An invisible (alpha 0) window on screen
        // still draws, without showing anything to the user.
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.setFrameOrigin(NSScreen.main?.visibleFrame.origin ?? .zero)
        window.orderFrontRegardless()
        hosting.layoutSubtreeIfNeeded()
        hosting.display()
        // Let SwiftUI and Core Animation commit the first frame.
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        defer { window.orderOut(nil) }
        let rep = try #require(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        let data = try #require(rep.representation(using: .png, properties: [:]))
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try data.write(to: output.appending(path: "\(name).png"))
    }

    @Test func renderPhases() async throws {
        defer { try? FileManager.default.removeItem(at: temp) }
        let listening = makeModel(textField: true)
        try render(listening, name: "1-idle")

        let preview = makeModel(textField: true)
        preview.session.text = "Das Meeting morgen beginnt um zehn"
        try render(preview, name: "2-preview")

        let review = makeModel(textField: false)
        review.session.start()
        review.session.handleEnter()
        try await waitForReview(review)
        try render(review, name: "3-review-no-text-field")

        let reviewField = makeModel(textField: true)
        reviewField.session.start()
        reviewField.session.handleEnter()
        try await waitForReview(reviewField)
        try render(reviewField, name: "4-review")

        let mic = makeModel(textField: true)
        mic.notice = .microphoneDenied
        try render(mic, name: "5-microphone")
    }

    @Test func renderFocusStates() async throws {
        defer { try? FileManager.default.removeItem(at: temp) }
        for focused in [true, false] {
            let recording = makeModel(textField: true)
            recording.session.text = "Das Meeting morgen beginnt um zehn Uhr, und danach gehen wir gemeinsam essen."
            recording.isKey = focused
            try render(recording, name: "focus-recording-\(focused ? "focused" : "unfocused")")

            let review = makeModel(textField: true)
            review.session.start()
            review.session.handleEnter()
            try await waitForReview(review)
            review.isKey = focused
            try render(review, name: "focus-review-\(focused ? "focused" : "unfocused")")
        }
    }

    @Test func renderSettings() async throws {
        defer { try? FileManager.default.removeItem(at: temp) }
        let services = AppServices(
            paths: VerbaPaths.temporary(in: temp),
            preferences: Preferences(defaults: TestDefaults.make("verba-snapshots"))
        )
        let now = Date()
        try services.history.save(HistoryEntry(
            date: now.addingTimeInterval(-90),
            rawTranscript: "äh also das Meeting morgen beginnt um zehn Uhr",
            cleanedText: "Das Meeting morgen beginnt um zehn Uhr.",
            targetApp: TargetApp(bundleIdentifier: "com.apple.mail", name: "Mail", processIdentifier: 1),
            status: .inserted,
            duration: 4.2
        ))
        try services.history.save(HistoryEntry(
            date: now.addingTimeInterval(-600),
            rawTranscript: "Einkaufsliste: Milch, Brot, Eier",
            targetApp: TargetApp(bundleIdentifier: "com.apple.finder", name: "Finder", processIdentifier: 2),
            status: .saved,
            duration: 3
        ))
        let size = NSSize(width: 600, height: 520)
        try render(GeneralSettingsView(services: services), size: size, name: "6-settings-general")
        try render(ModelsSettingsView(services: services), size: size, name: "7-settings-models")
        try render(HistorySettingsView(services: services), size: size, name: "8-settings-history")
    }
}
