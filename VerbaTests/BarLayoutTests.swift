import AppKit
import SwiftUI
import Testing
import VerbaCore
@testable import Verba

/// Losing and regaining focus must not change the layout of the bar: the
/// shrink is a scale transform and the hint is swapped in place. A layout
/// change would resize the panel and make the text jump during the animation.
@MainActor
struct BarLayoutTests {
    let temp = AppEnvironment.testOutputDirectory.appending(path: "verba-layout-\(UUID())")

    struct Processor: DictationProcessing {
        func process(audioURL: URL, target: DictationTarget) async throws -> ProcessedText {
            let text = "Das Meeting morgen beginnt um zehn Uhr. Bitte bring die Unterlagen mit, wir gehen sie gemeinsam durch."
            return ProcessedText(rawTranscript: text, text: text)
        }
    }

    struct NoInsert: TextInserting {
        func insert(_ text: String, into target: DictationTarget) async throws {}
    }

    func makeModel() -> BarModel {
        let services = AppServices(
            paths: VerbaPaths.temporary(in: temp),
            preferences: Preferences(defaults: TestDefaults.make("verba-layout-tests"))
        )
        let target = DictationTarget(
            app: TargetApp(bundleIdentifier: "com.apple.TextEdit", name: "TextEdit", processIdentifier: 1),
            focusedElement: FocusedElementInfo(role: "AXTextArea", isValueSettable: true),
            accessibilityTrusted: true
        )
        let session = DictationSession(
            target: target,
            audioSource: FileAudioSource(url: URL(filePath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent()
                .appending(path: "VerbaCore/Tests/Fixtures/de_short.m4a")),
            history: services.history,
            processor: { Processor() },
            inserter: NoInsert(),
            noteWriter: services.noteWriter
        )
        return BarModel(session: session, services: services)
    }

    func fittingSize(_ model: BarModel) -> NSSize {
        let hosting = NSHostingView(rootView: BarView(model: model))
        hosting.layoutSubtreeIfNeeded()
        return hosting.fittingSize
    }

    @Test func focusDoesNotChangeTheLayout() async throws {
        defer { try? FileManager.default.removeItem(at: temp) }
        let model = makeModel()
        model.session.text = "Das Meeting morgen beginnt um zehn Uhr, und danach gehen wir gemeinsam essen."
        model.isKey = true
        let focused = fittingSize(model)
        model.isKey = false
        #expect(fittingSize(model) == focused)

        model.session.start()
        model.session.handleEnter()
        let deadline = ContinuousClock.now + .seconds(5)
        while model.session.phase != .review, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(model.session.phase == .review)
        model.isKey = true
        let review = fittingSize(model)
        model.isKey = false
        #expect(fittingSize(model) == review)
        model.session.cancel()
    }

    @Test func escapeClosesAnOpenPopoverFirst() {
        defer { try? FileManager.default.removeItem(at: temp) }
        let model = makeModel()
        model.session.start()
        model.openPopover = .cleanup
        model.escape()
        #expect(model.openPopover == nil)
        #expect(model.session.isRecording)
        model.escape()
        #expect(model.session.isFinished)
    }
}
