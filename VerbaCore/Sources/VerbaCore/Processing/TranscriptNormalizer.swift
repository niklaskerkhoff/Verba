import Foundation

/// Small, safe text fixes applied to every transcript and cleanup result.
///
/// - Removes spaces before punctuation ("Text ." → "Text."), which Apple
///   Speech produces regularly.
/// - Removes characters of scripts the user does not dictate in (Verba
///   transcribes German and English). Whisper sometimes invents phrases such
///   as "ありがとうございました" in silent stretches; those never are what was
///   said.
public enum TranscriptNormalizer {
    public static func normalize(_ text: String) -> String {
        removingSpacesBeforePunctuation(removingForeignScript(text))
    }

    /// "Text ." → "Text.", "( Klammer )" → "(Klammer)". Line breaks stay.
    public static func removingSpacesBeforePunctuation(_ text: String) -> String {
        var result = text.replacingOccurrences(
            of: #"[ \t\x{00A0}]+([.,;:!?…)\]}])"#,
            with: "$1",
            options: .regularExpression
        )
        result = result.replacingOccurrences(
            of: #"([(\[{])[ \t\x{00A0}]+"#,
            with: "$1",
            options: .regularExpression
        )
        return result
    }

    /// Removes letters of non-Latin scripts (CJK, Cyrillic, Arabic, …) and
    /// tidies the spaces left behind. Latin (incl. umlauts), Greek letters
    /// (used as symbols, e.g. "μm"), digits, punctuation and emoji stay.
    public static func removingForeignScript(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: isForeign) else { return text }
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: text.unicodeScalars.filter { !isForeign($0) })
        return String(scalars)
            .replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"[ \t]+\n"#, with: "\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether `text` contains characters `removingForeignScript` would remove.
    public static func containsForeignScript(_ text: String) -> Bool {
        text.unicodeScalars.contains(where: isForeign)
    }

    private static let foreignRanges: [ClosedRange<UInt32>] = [
        0x0400...0x052F, // Cyrillic
        0x0530...0x058F, // Armenian
        0x0590...0x05FF, // Hebrew
        0x0600...0x06FF, // Arabic
        0x0700...0x08FF, // Syriac, Thaana, N'Ko, Samaritan, Arabic supplements
        0x0900...0x0DFF, // Indic scripts
        0x0E00...0x0FFF, // Thai, Lao, Tibetan
        0x1000...0x109F, // Myanmar
        0x10A0...0x10FF, // Georgian
        0x1100...0x11FF, // Hangul Jamo
        0x1200...0x139F, // Ethiopic
        0x1780...0x17FF, // Khmer
        0x2E80...0x2FDF, // CJK radicals
        0x3000...0x303F, // CJK symbols and punctuation (、。「」)
        0x3040...0x30FF, // Hiragana, Katakana
        0x3100...0x31FF, // Bopomofo, Hangul compatibility, Katakana extensions
        0x3400...0x4DBF, // CJK extension A
        0x4E00...0x9FFF, // CJK unified ideographs
        0xA000...0xA4CF, // Yi
        0xAC00...0xD7AF, // Hangul syllables
        0xF900...0xFAFF, // CJK compatibility ideographs
        0xFB1D...0xFDFF, // Hebrew and Arabic presentation forms
        0xFE70...0xFEFF, // Arabic presentation forms B
        0xFF00...0xFFEF, // Halfwidth and fullwidth forms
        0x20000...0x2FFFF, // CJK extensions B–F
    ]

    private static func isForeign(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        guard value >= 0x0400 else { return false }
        return foreignRanges.contains { $0.contains(value) }
    }
}
