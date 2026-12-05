import Foundation
import Testing
@testable import VerbaCore

@MainActor
struct DictationSessionTests {
    let temp = TemporaryDirectory()

    func makeSession() -> (DictationSession, HistoryStore) {
        let history = HistoryStore(directory: temp.url.appending(path: "History"))
        let target = DictationTarget(
            app: TargetApp(bundleIdentifier: "com.apple.TextEdit", name: "TextEdit", processIdentifier: 1),
            focusedElement: FocusedElementInfo(role: "AXTextArea", isValueSettable: true),
            accessibilityTrusted: true
        )
        let session = DictationSession(target: target, audioSource: FileAudioSource(url: Fixtures.url("de_short")), history: history)
        return (session, history)
    }

    @Test func startRecordsIntoHistoryFolder() {
        let (session, history) = makeSession()
        session.start()
        #expect(session.phase == .recording)
        #expect(FileManager.default.fileExists(atPath: history.audioURL(for: session.id).path))
    }

    @Test func cancelKeepsAudioAndTranscriptInHistory() throws {
        let (session, history) = makeSession()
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

    @Test func cancelTwiceIsHarmless() {
        let (session, _) = makeSession()
        var count = 0
        session.onFinish = { _ in count += 1 }
        session.start()
        session.cancel()
        session.cancel()
        #expect(count == 1)
    }
}
