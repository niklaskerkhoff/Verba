@preconcurrency import AVFAudio
import Foundation
import Speech
import VerbaCore

public enum AppleSpeechError: Error, LocalizedError {
    case unavailable
    case unsupportedLocale(String)

    public var errorDescription: String? {
        switch self {
        case .unavailable: "Apple speech recognition is not available on this Mac."
        case .unsupportedLocale(let identifier): "Apple speech recognition does not support \(identifier)."
        }
    }
}

enum AppleSpeechSupport {
    /// The supported locale closest to the language setting.
    static func locale(for language: DictationLanguage) async throws -> Locale {
        guard SpeechTranscriber.isAvailable else { throw AppleSpeechError.unavailable }
        let wanted = language.resolvedLocale()
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: wanted) else {
            throw AppleSpeechError.unsupportedLocale(wanted.identifier)
        }
        return locale
    }

    /// Makes sure the on-device speech model for the module's locale is
    /// installed. These are system assets managed by macOS (shared with other
    /// apps), not Verba models.
    static func ensureAssets(for modules: [any SpeechModule]) async throws {
        if await AssetInventory.status(forModules: modules) == .installed { return }
        if let request = try await AssetInventory.assetInstallationRequest(supporting: modules) {
            try await request.downloadAndInstall()
        }
    }

    /// Plain text of a result.
    static func text(_ attributed: AttributedString) -> String {
        String(attributed.characters)
    }
}

/// Converts 16 kHz float buffers to the format SpeechAnalyzer wants.
final class BufferConverter: @unchecked Sendable {
    private let format: AVAudioFormat
    private var converter: AVAudioConverter?

    init(format: AVAudioFormat) {
        self.format = format
    }

    func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if buffer.format == format { return buffer }
        if converter == nil || converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
        }
        guard let converter else { return nil }
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        nonisolated(unsafe) var consumed = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, outStatus in
            if consumed {
                outStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            outStatus.pointee = .haveData
            return buffer
        }
        guard status != .error, error == nil, output.frameLength > 0 else { return nil }
        return output
    }
}
