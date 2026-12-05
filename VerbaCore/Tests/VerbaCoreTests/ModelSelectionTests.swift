import Testing
@testable import VerbaCore

struct ModelSelectionTests {
    @Test func defaultsToBuiltInModelsWhenNothingIsInstalled() {
        #expect(ModelSelection.transcription(preferred: nil, isInstalled: { _ in false }) == .appleSpeech)
        #expect(ModelSelection.cleanup(preferred: nil, isInstalled: { _ in false }) == .appleIntelligence)
    }

    @Test func usesPreferredModelWhenInstalled() {
        #expect(ModelSelection.transcription(preferred: .whisperSmall, isInstalled: { $0 == .whisperSmall }) == .whisperSmall)
        #expect(ModelSelection.cleanup(preferred: .qwen3_4B, isInstalled: { $0 == .qwen3_4B }) == .qwen3_4B)
    }

    @Test func fallsBackWhenPreferredModelIsMissing() {
        #expect(ModelSelection.transcription(preferred: .whisperLargeV3Turbo, isInstalled: { _ in false }) == .appleSpeech)
        #expect(ModelSelection.cleanup(preferred: .qwen3_4B, isInstalled: { _ in false }) == .appleIntelligence)
    }

    @Test func builtInChoicesNeedNoDownload() {
        #expect(ModelSelection.cleanup(preferred: .off, isInstalled: { _ in false }) == .off)
        #expect(ModelSelection.transcription(preferred: .appleSpeech, isInstalled: { _ in false }) == .appleSpeech)
    }

    @Test func catalogIsCurated() {
        #expect(TranscriptionModelID.allCases.map(\.displayName) == ["Whisper Large v3 Turbo", "Whisper Small", "Apple Speech"])
        #expect(TranscriptionModelID.recommended == .whisperLargeV3Turbo)
        #expect(TranscriptionModelID.appleSpeech.isBuiltIn)
        #expect(!TranscriptionModelID.whisperSmall.isBuiltIn)
        #expect(CleanupModelID.off.isBuiltIn && CleanupModelID.appleIntelligence.isBuiltIn)
        #expect(!CleanupModelID.qwen3_4B.isBuiltIn)
    }
}
