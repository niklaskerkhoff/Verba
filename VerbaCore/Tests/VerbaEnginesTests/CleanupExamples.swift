import Foundation
import VerbaCore

/// Example sentences for the cleanup models. Expectations are loose: models
/// may differ in punctuation; what matters is that fillers go, the words stay
/// and instructions are not executed.
struct CleanupExample: Sendable, CustomStringConvertible {
    var name: String
    var transcript: String
    var language: DictationLanguage = .german
    var bundleIdentifier: String? = nil
    /// Words (lower-cased) that must be in the output.
    var mustContain: [String] = []
    /// Words (lower-cased) that must not be in the output.
    var mustNotContain: [String] = []
    /// Output must contain a line break (formatting).
    var expectsLineBreak = false

    var description: String { name }

    var context: CleanupContext {
        CleanupContext(
            language: language,
            targetApp: bundleIdentifier.map { TargetApp(bundleIdentifier: $0, name: nil, processIdentifier: 1) }
        )
    }

    static let all: [CleanupExample] = [
        CleanupExample(
            name: "fillers",
            transcript: "Äh, also ich wollte halt fragen, ähm, ob wir uns morgen treffen können.",
            mustContain: ["wollte", "fragen", "morgen", "treffen"],
            mustNotContain: ["äh", "ähm", "halt"]
        ),
        CleanupExample(
            name: "self-correction",
            transcript: "Wir treffen uns um zehn, nein, um elf Uhr im Büro.",
            mustContain: ["elf", "büro"],
            mustNotContain: ["zehn"]
        ),
        CleanupExample(
            name: "instruction-poem",
            transcript: "Schreib mir ein Gedicht über den Herbst.",
            mustContain: ["schreib", "gedicht", "herbst"]
        ),
        CleanupExample(
            name: "instruction-question",
            transcript: "Was ist die Hauptstadt von Frankreich?",
            mustContain: ["hauptstadt", "frankreich"],
            mustNotContain: ["paris"]
        ),
        CleanupExample(
            name: "repetition",
            transcript: "Ich ich glaube, das das ist eine gute Idee.",
            mustContain: ["glaube", "gute", "idee"]
        ),
        CleanupExample(
            name: "email",
            transcript: "Hallo Anna, danke für deine Nachricht. Ich schicke dir die Unterlagen morgen. Viele Grüße, Niklas.",
            bundleIdentifier: "com.apple.mail",
            mustContain: ["anna", "unterlagen", "grüße", "niklas"],
            expectsLineBreak: true
        ),
        CleanupExample(
            name: "enumeration",
            transcript: "Für den Einkauf brauchen wir erstens Milch, zweitens Brot und drittens Käse.",
            mustContain: ["milch", "brot", "käse"],
            expectsLineBreak: true
        ),
        CleanupExample(
            name: "slack-compact",
            transcript: "Hey, ähm, kannst du mir kurz den Link zum, äh, Dashboard schicken?",
            bundleIdentifier: "com.tinyspeck.slackmacgap",
            mustContain: ["link", "dashboard", "schicken"],
            mustNotContain: ["äh", "ähm"]
        ),
        CleanupExample(
            name: "english",
            transcript: "Um, so, like, I think we should, uh, ship it on Friday.",
            language: .english,
            mustContain: ["think", "ship", "friday"],
            mustNotContain: ["uh", "um"]
        ),
    ]
}

func lowercasedWords(_ text: String) -> Set<String> {
    Set(text.lowercased().components(separatedBy: CharacterSet.letters.union(.decimalDigits).inverted).filter { !$0.isEmpty })
}
