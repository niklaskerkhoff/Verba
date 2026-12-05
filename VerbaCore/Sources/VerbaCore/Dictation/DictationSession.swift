import Foundation
import Observation

/// One run of the dictation bar: from opening (recording starts immediately)
/// until the text is inserted, saved as a note or the bar is cancelled.
///
/// The session owns the recording and always leaves a history entry behind,
/// also when it is cancelled.
@MainActor
@Observable
public final class DictationSession {
    public enum Phase: Equatable, Sendable {
        case idle
        case recording
        case finished(HistoryEntry.Status)
        case failed(String)
    }

    public let id = UUID()
    public let target: DictationTarget
    public private(set) var phase: Phase = .idle
    /// Current input level, 0…1.
    public private(set) var level: Float = 0
    /// Recent levels for the waveform, oldest first.
    public private(set) var levelHistory: [Float] = Array(repeating: 0, count: DictationSession.levelHistoryCount)
    /// The text shown in the bar.
    public var text: String = ""

    /// Called once when the session has finished (bar should close).
    public var onFinish: (@MainActor (DictationSession) -> Void)?

    public static let levelHistoryCount = 32

    private let audioSource: AudioSource
    private let history: HistoryStore
    private var sink: AudioCaptureSink?
    private let startDate = Date()
    private var recordedDuration: TimeInterval?

    public init(target: DictationTarget, audioSource: AudioSource, history: HistoryStore) {
        self.target = target
        self.audioSource = audioSource
        self.history = history
    }

    public var isRecording: Bool { phase == .recording }

    public var isFinished: Bool {
        if case .finished = phase { return true }
        return false
    }

    /// Starts recording into the history folder of this session.
    public func start() {
        guard phase == .idle else { return }
        do {
            let url = try history.prepareAudioURL(for: id)
            let sink = try AudioCaptureSink(outputURL: url, onLevel: { [weak self] level in
                Task { @MainActor in self?.receive(level: level) }
            })
            self.sink = sink
            try audioSource.start(into: sink)
            phase = .recording
        } catch {
            sink?.finish()
            phase = .failed(error.localizedDescription)
        }
    }

    /// Stops the recording (if running) and returns the recorded duration.
    @discardableResult
    func stopRecording() -> TimeInterval? {
        guard let sink else { return recordedDuration }
        audioSource.stop()
        sink.finish()
        recordedDuration = sink.duration
        self.sink = nil
        level = 0
        return recordedDuration
    }

    /// Esc: stops everything and keeps audio and transcript in the history.
    public func cancel() {
        guard !isFinished else { return }
        stopRecording()
        finish(status: .cancelled)
    }

    func finish(status: HistoryEntry.Status, rawTranscript: String? = nil, cleanedText: String? = nil, noteFileName: String? = nil) {
        let transcript = rawTranscript ?? (text.isEmpty ? nil : text)
        let entry = HistoryEntry(
            id: id,
            date: startDate,
            rawTranscript: transcript,
            cleanedText: cleanedText,
            targetApp: target.app,
            status: status,
            duration: recordedDuration,
            noteFileName: noteFileName
        )
        try? history.save(entry)
        phase = .finished(status)
        onFinish?(self)
    }

    private func receive(level: Float) {
        guard phase == .recording else { return }
        self.level = level
        levelHistory.removeFirst()
        levelHistory.append(level)
    }
}
