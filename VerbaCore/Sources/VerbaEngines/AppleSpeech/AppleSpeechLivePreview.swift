@preconcurrency import AVFAudio
import Foundation
import os
import Speech
import VerbaCore

/// Live preview while recording: streams the recorded audio into a
/// `SpeechAnalyzer` with volatile (fast, provisional) results.
///
/// The preview is best effort. If Apple Speech is unavailable for the
/// language, the bar simply shows no preview.
public final class AppleSpeechLivePreview: LiveTranscribing, @unchecked Sendable {
    private let language: DictationLanguage
    private let lock = NSLock()
    private var input: AsyncStream<SendableBuffer>.Continuation?
    private var task: Task<Void, Never>?
    private static let log = Logger(subsystem: "de.niklaskerkhoff.Verba", category: "LivePreview")

    public init(language: DictationLanguage) {
        self.language = language
    }

    public func start(onUpdate: @escaping @Sendable (String) -> Void) {
        let (buffers, continuation) = AsyncStream<SendableBuffer>.makeStream(bufferingPolicy: .bufferingNewest(512))
        lock.withLock { input = continuation }
        let language = language
        task = Task.detached(priority: .userInitiated) {
            do {
                try await Self.run(language: language, buffers: buffers, onUpdate: onUpdate)
            } catch is CancellationError {
            } catch {
                Self.log.info("Live preview unavailable: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    public func append(_ buffer: AVAudioPCMBuffer) {
        _ = lock.withLock { input?.yield(SendableBuffer(buffer: buffer)) }
    }

    public func stop() {
        lock.withLock {
            input?.finish()
            input = nil
        }
        // The analyzer finishes on its own once the input ends; make sure it
        // does not linger.
        let task = task
        Task {
            try? await Task.sleep(for: .seconds(10))
            task?.cancel()
        }
    }

    private static func run(
        language: DictationLanguage,
        buffers: AsyncStream<SendableBuffer>,
        onUpdate: @escaping @Sendable (String) -> Void
    ) async throws {
        let locale = try await AppleSpeechSupport.locale(for: language)
        let transcriber = SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults],
            attributeOptions: []
        )
        try await AppleSpeechSupport.ensureAssets(for: [transcriber])
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw AppleSpeechError.unavailable
        }

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let converter = BufferConverter(format: format)
        let (inputs, inputContinuation) = AsyncStream<AnalyzerInput>.makeStream()
        let pump = Task {
            for await box in buffers {
                if let converted = converter.convert(box.buffer) {
                    inputContinuation.yield(AnalyzerInput(buffer: converted))
                }
            }
            inputContinuation.finish()
        }

        let resultSequence = transcriber.results
        let results = Task {
            var finalized = ""
            var volatile = ""
            for try await result in resultSequence {
                let text = AppleSpeechSupport.text(result.text)
                if result.isFinal {
                    finalized = Self.append(text, to: finalized)
                    volatile = ""
                } else {
                    volatile = text
                }
                onUpdate(Self.append(volatile, to: finalized))
            }
        }

        try await analyzer.start(inputSequence: inputs)
        await pump.value
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        try await results.value
    }

    static func append(_ text: String, to base: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return base }
        guard !base.isEmpty else { return trimmed }
        return base + " " + trimmed
    }
}

/// Audio buffers are not mutated after conversion; passing them on is safe.
struct SendableBuffer: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer
}
