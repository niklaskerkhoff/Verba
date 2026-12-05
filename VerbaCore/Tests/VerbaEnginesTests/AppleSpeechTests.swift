import Foundation
import Speech
import Testing
import VerbaCore
@testable import VerbaEngines

/// Apple's on-device speech recognition (SpeechAnalyzer). Skipped on Macs
/// where `SpeechTranscriber` is not available.
@Suite(.serialized, .timeLimit(.minutes(3)), .enabled(if: SpeechTranscriber.isAvailable))
struct AppleSpeechTests {
    @Test func transcribesGermanFile() async throws {
        let text = try await AppleSpeechTranscriber().transcribe(audioURL: EngineFixtures.url("de_meeting"), language: .german)
        let result = words(text)
        #expect(result.contains("meeting"), "got: \(text)")
        #expect(result.contains("unterlagen"), "got: \(text)")
    }

    @Test func transcribesEnglishFile() async throws {
        let text = try await AppleSpeechTranscriber().transcribe(audioURL: EngineFixtures.url("en_short"), language: .english)
        #expect(words(text).contains("english"), "got: \(text)")
    }

    @Test func livePreviewStreamsText() async throws {
        let preview = AppleSpeechLivePreview(language: .german)
        let updates = UpdateCollector()
        preview.start { updates.add($0) }

        let temp = FileManager.default.temporaryDirectory.appending(path: "verba-live-\(UUID()).m4a")
        defer { try? FileManager.default.removeItem(at: temp) }
        let sink = try AudioCaptureSink(outputURL: temp, onBuffer: { preview.append($0) })
        try FileAudioSource(url: EngineFixtures.url("de_meeting")).start(into: sink)
        sink.finish()
        preview.stop()

        let deadline = ContinuousClock.now + .seconds(60)
        while !words(updates.last).contains("unterlagen"), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(words(updates.last).contains("unterlagen"), "got: \(updates.last)")
        #expect(updates.count >= 1)
    }

    @Test func appendJoinsWithSpaces() {
        #expect(AppleSpeechLivePreview.append(" Welt ", to: "Hallo") == "Hallo Welt")
        #expect(AppleSpeechLivePreview.append("", to: "Hallo") == "Hallo")
        #expect(AppleSpeechLivePreview.append("Hallo", to: "") == "Hallo")
    }
}

final class UpdateCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String] = []
    func add(_ value: String) { lock.withLock { values.append(value) } }
    var last: String { lock.withLock { values.last ?? "" } }
    var count: Int { lock.withLock { values.count } }
}
