@preconcurrency import AVFAudio
import Foundation

/// Produces audio and pushes it into an `AudioCaptureSink`.
public protocol AudioSource: AnyObject, Sendable {
    func start(into sink: AudioCaptureSink) throws
    func stop()
}

/// Records from the default input device.
public final class MicrophoneSource: AudioSource, @unchecked Sendable {
    private let engine = AVAudioEngine()
    private var running = false

    public init() {}

    public func start(into sink: AudioCaptureSink) throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw AudioSourceError.noInputDevice
        }
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            sink.append(buffer)
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw error
        }
        running = true
    }

    public func stop() {
        guard running else { return }
        running = false
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
    }
}

/// Plays an audio file into the sink, optionally paced in real time.
/// Used by tests and the UI test mode instead of the microphone.
public final class FileAudioSource: AudioSource, @unchecked Sendable {
    private let url: URL
    private let realtime: Bool
    private var task: Task<Void, Never>?

    public init(url: URL, realtime: Bool = false) {
        self.url = url
        self.realtime = realtime
    }

    public func start(into sink: AudioCaptureSink) throws {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let chunk: AVAudioFrameCount = 4096
        if !realtime {
            try Self.pump(file: file, format: format, chunk: chunk, into: sink)
            return
        }
        task = Task.detached {
            while !Task.isCancelled {
                guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk),
                      (try? file.read(into: buffer, frameCount: chunk)) != nil,
                      buffer.frameLength > 0 else { return }
                sink.append(buffer)
                let seconds = Double(buffer.frameLength) / format.sampleRate
                try? await Task.sleep(for: .seconds(seconds))
            }
        }
    }

    private static func pump(file: AVAudioFile, format: AVAudioFormat, chunk: AVAudioFrameCount, into sink: AudioCaptureSink) throws {
        while file.framePosition < file.length {
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { return }
            try file.read(into: buffer, frameCount: chunk)
            if buffer.frameLength == 0 { return }
            sink.append(buffer)
        }
    }

    public func stop() {
        task?.cancel()
        task = nil
    }
}

public enum AudioSourceError: Error, LocalizedError {
    case noInputDevice

    public var errorDescription: String? {
        switch self {
        case .noInputDevice: "No microphone is available."
        }
    }
}
