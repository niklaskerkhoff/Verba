import Foundation
import Testing
@testable import VerbaCore

@MainActor
final class DictationSessionTests {
    let temp = TemporaryDirectory()
    let history: HistoryStore
    let inserter = FakeInserter()
    var notesDirectory: URL { temp.url.appending(path: "Notes") }

    init() {
        history = HistoryStore(directory: temp.url.appending(path: "History"))
    }

    static let textEdit = TargetApp(bundleIdentifier: "com.apple.TextEdit", name: "TextEdit", processIdentifier: 1)
    static let textFieldTarget = DictationTarget(
        app: textEdit, focusedElement: FocusedElementInfo(role: "AXTextArea", isValueSettable: true), accessibilityTrusted: true
    )
    static let noTextFieldTarget = DictationTarget(
        app: TargetApp(bundleIdentifier: "com.apple.finder", name: "Finder", processIdentifier: 2),
        focusedElement: FocusedElementInfo(role: "AXList"), accessibilityTrusted: true
    )

    func makeSession(
        target: DictationTarget = textFieldTarget,
        processor: FakeProcessor = FakeProcessor(text: "Hallo Welt."),
        live: FakeLivePreview? = nil
    ) -> DictationSession {
        DictationSession(
            target: target,
            audioSource: FileAudioSource(url: Fixtures.url("de_short")),
            history: history,
            processor: { processor },
            inserter: inserter,
            noteWriter: NoteWriter(directory: notesDirectory),
            liveTranscriber: live
        )
    }

    @Test func livePreviewIsShownWhileRecordingAndReplacedByResult() async {
        let live = FakeLivePreview()
        let processor = FakeProcessor(text: "Endgültiger Text.", gated: true)
        let session = makeSession(processor: processor, live: live)
        session.start()
        #expect(await waitUntil { session.text.hasPrefix("preview") })
        #expect(live.buffers > 0)
        session.handleEnter()
        #expect(live.stopped)
        #expect(session.phase == .processing)
        #expect(session.text.hasPrefix("preview"), "preview stays visible while processing")
        processor.open()
        #expect(await waitUntil { session.phase == .review })
        #expect(session.text == "Endgültiger Text.")
    }

    var notes: [URL] {
        (try? FileManager.default.contentsOfDirectory(at: notesDirectory, includingPropertiesForKeys: nil)) ?? []
    }

    @Test func startRecordsIntoHistoryFolder() {
        let session = makeSession()
        session.start()
        #expect(session.phase == .recording)
        #expect(FileManager.default.fileExists(atPath: history.audioURL(for: session.id).path))
    }

    @Test func enterStopsProcessesAndShowsReview() async {
        let session = makeSession()
        session.start()
        session.handleEnter()
        #expect(session.phase == .processing)
        #expect(await waitUntil { session.phase == .review })
        #expect(session.text == "Hallo Welt.")
    }

    @Test func secondEnterInsertsEditedText() async throws {
        let session = makeSession()
        session.start()
        session.handleEnter()
        #expect(await waitUntil { session.phase == .review })
        session.text = "Hallo schöne Welt."
        session.handleEnter()
        #expect(await waitUntil { session.isFinished })

        #expect(inserter.inserted == ["Hallo schöne Welt."])
        let entry = try #require(history.entry(id: session.id))
        #expect(entry.status == .inserted)
        #expect(entry.rawTranscript == "Hallo Welt.")
        #expect(entry.cleanedText == "Hallo schöne Welt.")
        #expect(entry.transcriptionModel == "fake")
        #expect(notes.isEmpty)
    }

    @Test func withoutTextFieldEnterSavesNote() async throws {
        let session = makeSession(target: Self.noTextFieldTarget)
        #expect(!session.insertsOnEnter)
        session.start()
        session.handleEnter()
        #expect(await waitUntil { session.phase == .review })
        session.handleEnter()

        #expect(session.phase == .finished(.saved))
        #expect(inserter.inserted.isEmpty)
        let note = try #require(notes.first)
        #expect(try String(contentsOf: note, encoding: .utf8) == "Hallo Welt.\n")
        #expect(history.entry(id: session.id)?.noteFileName == note.lastPathComponent)
    }

    @Test func textGoesToTheFieldFocusedLast() async throws {
        // Opened without a text field, then the user clicked into one.
        let session = makeSession(target: Self.noTextFieldTarget)
        session.start()
        session.handleEnter()
        #expect(await waitUntil { session.phase == .review })
        #expect(!session.insertsOnEnter)

        session.updateTarget(Self.textFieldTarget)
        #expect(session.insertsOnEnter)
        session.handleEnter()
        #expect(await waitUntil { session.isFinished })

        #expect(inserter.targets == [Self.textFieldTarget])
        #expect(history.entry(id: session.id)?.targetApp == Self.textEdit)
        #expect(notes.isEmpty)
    }

    @Test func targetIsFixedOnceFinished() async {
        let session = makeSession()
        session.start()
        session.cancel()
        session.updateTarget(Self.noTextFieldTarget)
        #expect(session.target == Self.textFieldTarget)
    }

    @Test func insertAnywayInsertsWithoutTextField() async {
        let session = makeSession(target: Self.noTextFieldTarget)
        session.start()
        session.handleEnter()
        #expect(await waitUntil { session.phase == .review })
        session.insertAnyway()
        #expect(await waitUntil { session.isFinished })
        #expect(inserter.inserted == ["Hallo Welt."])
    }

    @Test func saveNoteWhileRecordingSkipsReview() async {
        let session = makeSession()
        session.start()
        session.handleSaveNote()
        #expect(await waitUntil { session.isFinished })
        #expect(session.phase == .finished(.saved))
        #expect(notes.count == 1)
        #expect(inserter.inserted.isEmpty)
    }

    @Test func saveNoteWhileProcessingSavesWhenDone() async {
        let processor = FakeProcessor(text: "Notiz.", gated: true)
        let session = makeSession(processor: processor)
        session.start()
        session.handleEnter()
        #expect(session.phase == .processing)
        session.handleSaveNote()
        processor.open()
        #expect(await waitUntil { session.isFinished })
        #expect(session.phase == .finished(.saved))
        #expect(notes.count == 1)
    }

    @Test func saveNoteInReview() async {
        let session = makeSession()
        session.start()
        session.handleEnter()
        #expect(await waitUntil { session.phase == .review })
        session.handleSaveNote()
        #expect(session.phase == .finished(.saved))
    }

    @Test func cancelKeepsAudioAndTranscriptInHistory() throws {
        let session = makeSession()
        var finished = false
        session.onFinish = { _ in finished = true }
        session.start()
        session.text = "Hallo das ist"
        session.cancel()

        #expect(finished)
        #expect(session.phase == .finished(.cancelled))
        let entry = try #require(history.entry(id: session.id))
        #expect(entry.status == .cancelled)
        #expect(entry.rawTranscript == "Hallo das ist")
        #expect(entry.targetApp?.name == "TextEdit")
        #expect(history.hasAudio(id: session.id))
        #expect((entry.duration ?? 0) > 2)
    }

    @Test func cancelDuringProcessingStopsAndSavesHistory() async throws {
        let processor = FakeProcessor(text: "never", gated: true)
        let session = makeSession(processor: processor)
        session.start()
        session.handleEnter()
        session.cancel()
        processor.open()
        try await Task.sleep(for: .milliseconds(50))
        #expect(session.phase == .finished(.cancelled))
        #expect(history.entry(id: session.id)?.status == .cancelled)
    }

    @Test func cancelInReviewKeepsResult() async throws {
        let session = makeSession()
        session.start()
        session.handleEnter()
        #expect(await waitUntil { session.phase == .review })
        session.cancel()
        let entry = try #require(history.entry(id: session.id))
        #expect(entry.status == .cancelled)
        #expect(entry.text == "Hallo Welt.")
    }

    @Test func cancelTwiceIsHarmless() {
        let session = makeSession()
        var count = 0
        session.onFinish = { _ in count += 1 }
        session.start()
        session.cancel()
        session.cancel()
        #expect(count == 1)
    }

    @Test func processingErrorShowsIssueAndAllowsSaving() async {
        let session = makeSession(processor: FakeProcessor(error: TestError()))
        session.start()
        session.handleEnter()
        #expect(await waitUntil { session.phase == .review })
        #expect(session.issue == .processingFailed("boom"))
    }

    @Test func insertWithoutAccessibilityShowsIssue() async {
        let target = DictationTarget(app: Self.textEdit, focusedElement: nil, accessibilityTrusted: false)
        let session = makeSession(target: target)
        session.start()
        session.handleEnter()
        #expect(await waitUntil { session.phase == .review })
        session.insertAnyway()
        #expect(session.issue == .accessibilityRequired)
        #expect(session.phase == .review)
        // Enter saves as a note instead.
        session.handleEnter()
        #expect(session.phase == .finished(.saved))
    }

    @Test func insertFailureStaysInReview() async {
        inserter.error = TestError()
        let session = makeSession()
        session.start()
        session.handleEnter()
        #expect(await waitUntil { session.phase == .review })
        session.handleEnter()
        #expect(await waitUntil { session.issue != nil })
        #expect(session.issue == .insertFailed("boom"))
        #expect(session.phase == .review)
    }

    @Test func emptyResultCancelsInsteadOfInsertingNothing() async {
        let session = makeSession(processor: FakeProcessor(text: ""))
        session.start()
        session.handleEnter()
        #expect(await waitUntil { session.phase == .review })
        session.handleEnter()
        #expect(session.phase == .finished(.cancelled))
        #expect(inserter.inserted.isEmpty)
    }

    @Test func enterDuringProcessingIsIgnored() async {
        let processor = FakeProcessor(text: "x", gated: true)
        let session = makeSession(processor: processor)
        session.start()
        session.handleEnter()
        session.handleEnter()
        #expect(processor.calls <= 1)
        processor.open()
        #expect(await waitUntil { session.phase == .review })
        #expect(inserter.inserted.isEmpty)
    }
}
