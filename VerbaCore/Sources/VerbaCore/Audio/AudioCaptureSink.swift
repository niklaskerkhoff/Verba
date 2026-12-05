@preconcurrency import AVFAudio
import Foundation

/// Receives audio buffers in any format, converts them to 16 kHz mono and
/// writes them to an AAC `.m4a` file. It also reports the input level and
/// forwards the converted buffers (for the live preview).
///
/// The sink is fed from the audio tap thread; all state is protected by a lock.
public final class AudioCaptureSink: @unchecked Sendable {
    /// 16 kHz mono float: what Whisper expects and plenty for speech.
    public static let processingFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false
    )!

    public let outputURL: URL
    private let lock = NSLock()
    private var file: AVAudioFile?
    private var converter: AVAudioConverter?
    private var converterInputFormat: AVAudioFormat?
    private var framesWritten: AVAudioFramePosition = 0
    private let onLevel: (@Sendable (Float) -> Void)?
    private let onBuffer: (@Sendable (AVAudioPCMBuffer) -> Void)?

    public init(
        outputURL: URL,
        onLevel: (@Sendable (Float) -> Void)? = nil,
        onBuffer: (@Sendable (AVAudioPCMBuffer) -> Void)? = nil
    ) throws {
        self.outputURL = outputURL
        self.onLevel = onLevel
        self.onBuffer = onBuffer
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
        ]
        file = try AVAudioFile(
            forWriting: outputURL, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false
        )
    }

    /// Duration of the audio written so far, in seconds.
    public var duration: TimeInterval {
        lock.withLock { Double(framesWritten) / Self.processingFormat.sampleRate }
    }

    public func append(_ buffer: AVAudioPCMBuffer) {
        guard let converted = lock.withLock({ () -> AVAudioPCMBuffer? in
            guard let file, let converted = convert(buffer) else { return nil }
            do {
                try file.write(from: converted)
                framesWritten += AVAudioFramePosition(converted.frameLength)
            } catch {
                return nil
            }
            return converted
        }) else { return }

        onLevel?(LevelMeter.level(of: converted))
        onBuffer?(converted)
    }

    /// Closes the file. Further buffers are ignored.
    public func finish() {
        lock.withLock {
            file?.close()
            file = nil
            converter = nil
        }
    }

    private func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let target = Self.processingFormat
        if buffer.format == target { return buffer }

        if converter == nil || converterInputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: target)
            converterInputFormat = buffer.format
        }
        guard let converter else { return nil }

        let ratio = target.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return nil }

        nonisolated(unsafe) var consumed = false
        nonisolated(unsafe) let input = buffer
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, outStatus in
            if consumed {
                outStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            outStatus.pointee = .haveData
            return input
        }
        guard status != .error, error == nil else { return nil }
        return output
    }
}

/// Converts audio buffers to a normalised level for the level meter.
public enum LevelMeter {
    /// Level range shown by the meter, in dBFS.
    static let floor: Float = -50

    /// RMS level of the first channel mapped from -50…0 dBFS to 0…1.
    public static func level(of buffer: AVAudioPCMBuffer) -> Float {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        let count = Int(buffer.frameLength)
        var sum: Float = 0
        for index in 0..<count {
            sum += samples[index] * samples[index]
        }
        return normalized(rms: (sum / Float(count)).squareRoot())
    }

    public static func normalized(rms: Float) -> Float {
        guard rms > 0 else { return 0 }
        let decibels = 20 * log10(rms)
        return min(1, max(0, (decibels - floor) / -floor))
    }
}
