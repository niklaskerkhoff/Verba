@preconcurrency import AVFAudio
import Foundation
import Speech
import VerbaCore

/// Final transcription with Apple's built-in on-device `SpeechTranscriber`.
///
/// Apple Speech cannot detect the language: "Automatic" uses the system
/// language if it is German or English, else English.
public struct AppleSpeechTranscriber: Transcriber {
    public init() {}

    public func transcribe(audioURL: URL, language: DictationLanguage) async throws -> String {
        let locale = try await AppleSpeechSupport.locale(for: language)
        let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)
        try await AppleSpeechSupport.ensureAssets(for: [transcriber])

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let resultSequence = transcriber.results
        let collector = Task {
            var parts: [String] = []
            for try await result in resultSequence where result.isFinal {
                parts.append(AppleSpeechSupport.text(result.text))
            }
            return parts
        }
        let file = try AVAudioFile(forReading: audioURL)
        if let end = try await analyzer.analyzeSequence(from: file) {
            try await analyzer.finalizeAndFinish(through: end)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await collector.value
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
