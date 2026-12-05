@preconcurrency import AVFAudio
import Foundation
import Observation

/// Problems shown in the bar.
public enum DictationIssue: Equatable, Sendable {
    /// Accessibility access is missing, so Verba can neither detect the text
    /// field nor paste into it.
    case accessibilityRequired
    case recordingFailed(String)
    case processingFailed(String)
    case insertFailed(String)
    case saveFailed(String)
}

/// One run of the dictation bar: from opening (recording starts immediately)
/// until the text is inserted, saved as a note or the bar is cancelled.
///
/// Keyboard flow:
/// - Enter while recording: stop, transcribe and clean up, then review.
/// - Enter in review: insert into the previous text field, or save as a note
///   if there is no text field (the bar shows a hint).
/// - Cmd-Shift-Enter at any time: save as note (while recording or
///   processing: without review).
/// - Esc at any time: cancel.
///
/// The session always leaves a history entry behind, also when cancelled.
@MainActor
@Observable
public final class DictationSession {
    public enum Phase: Equatable, Sendable {
        case idle
        case recording
        case processing
        case review
        case inserting
        case finished(HistoryEntry.Status)
        case failed
    }

    /// What happens when processing finishes.
    enum PendingAction: Equatable {
        case review
        case saveNote
    }

    public let id = UUID()
    /// Where the text goes. Updated when the user comes back to the bar after
    /// clicking into another field (see `updateTarget(_:)`).
    public private(set) var target: DictationTarget
    public private(set) var phase: Phase = .idle
    public private(set) var issue: DictationIssue?
    /// Current input level, 0…1.
    public private(set) var level: Float = 0
    /// Recent levels for the waveform, oldest first.
    public private(set) var levelHistory: [Float] = Array(repeating: 0, count: DictationSession.levelHistoryCount)
    /// The text shown in the bar: live preview while recording/processing, the
    /// result (editable) in review.
    public var text: String = ""
    /// URL of the note, once saved.
    public private(set) var noteURL: URL?

    /// Called once when the session has finished (the bar should close).
    public var onFinish: (@MainActor (DictationSession) -> Void)?

    public static let levelHistoryCount = 32

    private let audioSource: AudioSource
    private let history: HistoryStore
    private let processor: @MainActor () -> any DictationProcessing
    private let inserter: any TextInserting
    private let noteWriter: NoteWriter
    private let liveTranscriber: (any LiveTranscribing)?
    private var sink: AudioCaptureSink?
    private let startDate: Date
    private var recordedDuration: TimeInterval?
    private var processed: ProcessedText?
    private var pendingAction: PendingAction = .review
    private var processingTask: Task<Void, Never>?

    public init(
        target: DictationTarget,
        audioSource: AudioSource,
        history: HistoryStore,
        processor: @escaping @MainActor () -> any DictationProcessing,
        inserter: any TextInserting,
        noteWriter: NoteWriter,
        liveTranscriber: (any LiveTranscribing)? = nil,
        now: Date = Date()
    ) {
        self.target = target
        self.audioSource = audioSource
        self.history = history
        self.processor = processor
        self.inserter = inserter
        self.noteWriter = noteWriter
        self.liveTranscriber = liveTranscriber
        self.startDate = now
    }

    public var isRecording: Bool { phase == .recording }

    public var isFinished: Bool {
        if case .finished = phase { return true }
        return false
    }

    /// Whether Enter in review inserts (`true`) or saves a note (`false`).
    public var insertsOnEnter: Bool { target.isTextField }

    // MARK: - Recording

    /// Starts recording into the history folder of this session.
    public func start() {
        guard phase == .idle else { return }
        do {
            let url = try history.prepareAudioURL(for: id)
            let live = liveTranscriber
            var onBuffer: (@Sendable (AVAudioPCMBuffer) -> Void)?
            if let live {
                onBuffer = { buffer in live.append(buffer) }
            }
            let onLevel: @Sendable (Float) -> Void = { [weak self] level in
                Task { @MainActor in self?.receive(level: level) }
            }
            let sink = try AudioCaptureSink(outputURL: url, onLevel: onLevel, onBuffer: onBuffer)
            self.sink = sink
            if let live {
                live.start { [weak self] preview in
                    Task { @MainActor in self?.receive(preview: preview) }
                }
            }
            try audioSource.start(into: sink)
            phase = .recording
        } catch {
            sink?.finish()
            sink = nil
            liveTranscriber?.stop()
            issue = .recordingFailed(error.localizedDescription)
            phase = .failed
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
        liveTranscriber?.stop()
        level = 0
        levelHistory = Array(repeating: 0, count: Self.levelHistoryCount)
        return recordedDuration
    }

    /// Replaces the target with the field that is focused now.
    ///
    /// The bar does not activate Verba, so while it is open the user can click
    /// into another text field (in any app). When they return to the bar, the
    /// field they clicked last is where the text should go. Ignored once
    /// insertion has started.
    public func updateTarget(_ newTarget: DictationTarget) {
        switch phase {
        case .idle, .recording, .processing, .review, .failed:
            target = newTarget
        case .inserting, .finished:
            break
        }
    }

    // MARK: - Commands

    /// Enter.
    public func handleEnter() {
        switch phase {
        case .recording:
            stopAndProcess(then: .review)
        case .review:
            if insertsOnEnter {
                insert()
            } else {
                saveNote()
            }
        case .idle, .processing, .inserting, .finished, .failed:
            break
        }
    }

    /// Cmd-Shift-Enter: save as note at any time.
    public func handleSaveNote() {
        switch phase {
        case .recording:
            stopAndProcess(then: .saveNote)
        case .processing:
            pendingAction = .saveNote
        case .review:
            saveNote()
        case .idle, .inserting, .finished, .failed:
            break
        }
    }

    /// "Insert anyway": insert even though no text field was detected.
    public func insertAnyway() {
        guard phase == .review else { return }
        insert()
    }

    /// Esc: stops everything and keeps audio and transcript in the history.
    public func cancel() {
        guard !isFinished else { return }
        processingTask?.cancel()
        processingTask = nil
        stopRecording()
        finish(status: .cancelled)
    }

    // MARK: - Processing

    private func stopAndProcess(then action: PendingAction) {
        stopRecording()
        pendingAction = action
        phase = .processing
        let audioURL = history.audioURL(for: id)
        let processor = processor()
        let target = target
        processingTask = Task { [weak self] in
            do {
                let result = try await processor.process(audioURL: audioURL, target: target)
                self?.processingFinished(result)
            } catch is CancellationError {
                return
            } catch {
                self?.processingFailed(error)
            }
        }
    }

    private func processingFinished(_ result: ProcessedText) {
        guard phase == .processing else { return }
        processingTask = nil
        processed = result
        text = result.text
        switch pendingAction {
        case .review:
            phase = .review
        case .saveNote:
            phase = .review
            saveNote()
        }
    }

    private func processingFailed(_ error: Error) {
        guard phase == .processing else { return }
        processingTask = nil
        issue = .processingFailed(error.localizedDescription)
        // Keep the live preview (if any) so it can still be saved or copied.
        phase = .review
    }

    // MARK: - Output

    private func insert() {
        let text = text
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            cancel()
            return
        }
        guard target.accessibilityTrusted else {
            issue = .accessibilityRequired
            return
        }
        phase = .inserting
        issue = nil
        Task {
            do {
                try await inserter.insert(text, into: target)
                finish(status: .inserted)
            } catch InsertionError.accessibilityRequired {
                issue = .accessibilityRequired
                phase = .review
            } catch {
                issue = .insertFailed(error.localizedDescription)
                phase = .review
            }
        }
    }

    private func saveNote() {
        let text = text
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            cancel()
            return
        }
        do {
            let url = try noteWriter.write(text, date: Date())
            noteURL = url
            finish(status: .saved, noteFileName: url.lastPathComponent)
        } catch {
            issue = .saveFailed(error.localizedDescription)
            phase = .review
        }
    }

    func finish(status: HistoryEntry.Status, noteFileName: String? = nil) {
        guard !isFinished else { return }
        let finalText = text.isEmpty ? nil : text
        let entry = HistoryEntry(
            id: id,
            date: startDate,
            rawTranscript: processed?.rawTranscript ?? finalText,
            cleanedText: processed == nil ? nil : finalText,
            targetApp: target.app,
            status: status,
            duration: recordedDuration,
            transcriptionModel: processed?.transcriptionModel,
            cleanupModel: processed?.cleanupModel,
            noteFileName: noteFileName
        )
        try? history.save(entry)
        phase = .finished(status)
        onFinish?(self)
    }

    // MARK: - Updates

    private func receive(level: Float) {
        guard phase == .recording else { return }
        self.level = level
        levelHistory.removeFirst()
        levelHistory.append(level)
    }

    private func receive(preview: String) {
        guard phase == .recording || phase == .processing else { return }
        text = preview
    }
}

/// Streams a live preview while recording (e.g. Apple SpeechAnalyzer).
public protocol LiveTranscribing: AnyObject, Sendable {
    /// Starts a new preview; `onUpdate` receives the full preview text so far.
    func start(onUpdate: @escaping @Sendable (String) -> Void)
    /// Feeds 16 kHz mono float buffers (called on the audio thread).
    func append(_ buffer: AVAudioPCMBuffer)
    func stop()
}
