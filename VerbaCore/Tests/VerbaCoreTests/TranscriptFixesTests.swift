import Foundation
import Testing
@testable import VerbaCore

struct TranscriptNormalizerTests {
    @Test(arguments: [
        ("Das ist gut .", "Das ist gut."),
        ("Hallo , wie geht's ?", "Hallo, wie geht's?"),
        ("Erstens : Milch ; zweitens Brot !", "Erstens: Milch; zweitens Brot!"),
        ("Ein Satz ( mit Klammer ) hier .", "Ein Satz (mit Klammer) hier."),
        ("Und dann …", "Und dann…"),
        ("Zeile eins .\nZeile zwei .", "Zeile eins.\nZeile zwei."),
        ("Schon richtig. Nichts zu tun!", "Schon richtig. Nichts zu tun!"),
    ])
    func removesSpacesBeforePunctuation(_ input: String, _ expected: String) {
        #expect(TranscriptNormalizer.normalize(input) == expected)
    }

    @Test func keepsLineBreaksAndIndentation() {
        let text = "Hallo Anna,\n\nich schicke dir morgen die Unterlagen.\n\nViele Grüße\nNiklas"
        #expect(TranscriptNormalizer.normalize(text) == text)
    }

    @Test func removesInventedJapaneseAtTheEnd() {
        let text = "Und ich rede noch ein bisschen weiter. ありがとうございました"
        #expect(TranscriptNormalizer.normalize(text) == "Und ich rede noch ein bisschen weiter.")
    }

    @Test func removesOtherForeignScripts() {
        #expect(TranscriptNormalizer.normalize("Привет Das Meeting ist morgen.") == "Das Meeting ist morgen.")
        #expect(TranscriptNormalizer.normalize("Danke。谢谢") == "Danke")
        #expect(TranscriptNormalizer.containsForeignScript("안녕하세요"))
    }

    @Test func keepsLatinGreekSymbolsAndEmoji() {
        let text = "Größe: 5 μm, Preis 3 € – très bien 👍"
        #expect(!TranscriptNormalizer.containsForeignScript(text))
        #expect(TranscriptNormalizer.normalize(text) == text)
    }
}

struct SilenceTrimmerTests {
    /// 16 kHz: `seconds` of a 220 Hz tone at `amplitude`.
    func tone(_ seconds: Double, amplitude: Float) -> [Float] {
        (0..<Int(seconds * 16_000)).map { amplitude * sin(Float($0) * 2 * .pi * 220 / 16_000) }
    }

    func noise(_ seconds: Double, amplitude: Float = 0.0007) -> [Float] {
        var generator = SystemRandomNumberGenerator()
        return (0..<Int(seconds * 16_000)).map { _ in Float.random(in: -amplitude...amplitude, using: &generator) }
    }

    func seconds(_ samples: [Float]) -> Double { Double(samples.count) / 16_000 }

    @Test func cutsLeadingAndTrailingSilence() {
        let samples = noise(3) + tone(2, amplitude: 0.05) + noise(4)
        let kept = seconds(SilenceTrimmer.removingSilence(samples))
        #expect(kept > 2.4 && kept < 2.8, "kept \(kept) s")
    }

    @Test func shortensLongPausesButKeepsShortOnes() {
        let short = tone(1, amplitude: 0.05) + noise(1) + tone(1, amplitude: 0.05)
        #expect(abs(seconds(SilenceTrimmer.removingSilence(short)) - 3.0) < 0.05)
        let long = tone(1, amplitude: 0.05) + noise(20) + tone(1, amplitude: 0.05)
        let kept = seconds(SilenceTrimmer.removingSilence(long))
        #expect(kept > 3 && kept < 4, "kept \(kept) s")
    }

    @Test func keepsQuietSpeech() {
        let samples = tone(2, amplitude: 0.05) + tone(0.6, amplitude: 0.01) + noise(2)
        #expect(seconds(SilenceTrimmer.removingSilence(samples)) >= 2.6)
    }

    @Test func silenceAndClicksBecomeEmpty() {
        #expect(SilenceTrimmer.removingSilence(noise(3)).isEmpty)
        #expect(SilenceTrimmer.removingSilence([Float](repeating: 0, count: 16_000)).isEmpty)
        // A key click: 60 ms loud, rest background.
        let click = noise(2) + tone(0.06, amplitude: 0.1) + noise(2)
        #expect(SilenceTrimmer.removingSilence(click).isEmpty)
    }
}

struct WhisperSegmentFilterTests {
    @Test(arguments: [
        "Untertitel im Auftrag des ZDF, 2021",
        "Untertitel der Amara.org-Community",
        "Untertitelung des ZDF für funk, 2017",
        "...",
        " *coughs*",
        " * Blöken *",
        " [Musik]",
        "(Lachen)",
    ])
    func dropsCreditsAndEmptySegments(_ text: String) {
        #expect(WhisperSegmentFilter.keep([text]).isEmpty)
    }

    @Test func keepsSpeech() {
        #expect(WhisperSegmentFilter.keep([" Das Meeting beginnt um zehn."]) == [" Das Meeting beginnt um zehn."])
    }
}

struct AppFrameworkTests {
    @Test func detectsElectronAndChromium() {
        #expect(AppFramework.detect(frameworkNames: ["Electron Framework.framework", "Squirrel.framework"]) == .electron)
        #expect(AppFramework.detect(frameworkNames: ["Google Chrome Framework.framework"]) == .chromium)
        #expect(AppFramework.detect(frameworkNames: ["Chromium Embedded Framework.framework"]) == .cef)
        #expect(AppFramework.detect(frameworkNames: ["Sparkle.framework"]) == .other)
        #expect(AppFramework.detect(bundleURL: URL(filePath: "/System/Applications/TextEdit.app")) == .other)
    }
}

struct PipelineNormalizationTests {
    struct FixedTranscriber: Transcriber {
        let text: String
        func transcribe(audioURL: URL, language: DictationLanguage) async throws -> String { text }
    }

    struct EchoCleaner: Cleaner {
        let suffix: String
        func clean(_ transcript: String, context: CleanupContext) async throws -> String { transcript + suffix }
    }

    let target = DictationTarget(app: nil, focusedElement: nil, accessibilityTrusted: true)

    @Test func normalizesRawTranscriptWithoutCleanup() async throws {
        let pipeline = DictationPipeline(transcriber: FixedTranscriber(text: " Hallo , Welt . ありがとうございました "))
        let result = try await pipeline.process(audioURL: URL(filePath: "/dev/null"), target: target)
        #expect(result.rawTranscript == "Hallo, Welt.")
        #expect(result.text == "Hallo, Welt.")
    }

    @Test func normalizesCleanupOutput() async throws {
        let pipeline = DictationPipeline(
            transcriber: FixedTranscriber(text: "Hallo Welt"),
            cleaner: EchoCleaner(suffix: " ! 谢谢")
        )
        let result = try await pipeline.process(audioURL: URL(filePath: "/dev/null"), target: target)
        #expect(result.text == "Hallo Welt!")
    }
}
