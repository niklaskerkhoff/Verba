import Foundation
import Testing
import VerbaCore
@testable import VerbaEngines

/// Uses the smallest Whisper model ("tiny", ~77 MB), downloaded once into
/// ~/Library/Caches/Verba-Tests.
@Suite(.serialized, .timeLimit(.minutes(10)))
struct WhisperTranscriberTests {
    static let variant = "tiny"

    static func installedStore() async throws -> WhisperModelStore {
        let store = EngineFixtures.whisperStore
        if !store.isInstalled(variant: variant) {
            try await store.install(variant: variant, progress: { _ in })
        }
        return store
    }

    @Test func installsAndTranscribesGerman() async throws {
        let store = try await Self.installedStore()
        #expect(store.isInstalled(variant: Self.variant))

        let transcriber = WhisperTranscriber(variant: Self.variant, store: store)
        let text = try await transcriber.transcribe(audioURL: EngineFixtures.url("de_meeting"), language: .german)
        let result = words(text)
        #expect(result.contains("meeting"), "got: \(text)")
        #expect(result.contains("beginnt"), "got: \(text)")
        #expect(result.contains("unterlagen"), "got: \(text)")
        await transcriber.unload()
    }

    @Test func detectsLanguageAutomatically() async throws {
        let store = try await Self.installedStore()
        let transcriber = WhisperTranscriber(variant: Self.variant, store: store)
        let english = words(try await transcriber.transcribe(audioURL: EngineFixtures.url("en_short"), language: .automatic))
        #expect(english.contains("english"), "got: \(english)")
        #expect(english.contains("test"), "got: \(english)")
        await transcriber.unload()
    }

    @Test func missingModelThrows() async {
        let store = WhisperModelStore(baseDirectory: FileManager.default.temporaryDirectory.appending(path: "verba-missing-\(UUID())"))
        let transcriber = WhisperTranscriber(variant: "tiny", store: store)
        await #expect(throws: WhisperTranscriberError.self) {
            _ = try await transcriber.transcribe(audioURL: EngineFixtures.url("de_short"), language: .german)
        }
    }

    @Test func joinedRemovesSpecialTokens() {
        #expect(WhisperTranscriber.joined(["<|startoftranscript|><|de|> Hallo Welt.", "  Zweiter Satz. "]) == "Hallo Welt. Zweiter Satz.")
    }
}
