import AVFAudio
import Foundation
@testable import VerbaCore

enum Fixtures {
    static let directory = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "Fixtures")

    static func url(_ name: String) -> URL {
        directory.appending(path: "\(name).m4a")
    }
}

/// Throwaway folder for test output inside the project (`TestOutput/`,
/// ignored by git), so tests never write to the Desktop or the app's data.
enum TestOutput {
    static let directory = URL(filePath: #filePath)
        .deletingLastPathComponent() // VerbaCoreTests
        .deletingLastPathComponent() // Tests
        .deletingLastPathComponent() // VerbaCore
        .deletingLastPathComponent() // project root
        .appending(path: "TestOutput", directoryHint: .isDirectory)
}

/// A temporary directory that is removed when the value is deinitialised.
final class TemporaryDirectory {
    let url: URL

    init() {
        url = TestOutput.directory
            .appending(path: "VerbaTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}

/// Polls `condition` on the main actor until it is true or the timeout expires.
@MainActor
func waitUntil(timeout: Duration = .seconds(3), _ condition: @MainActor () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        if ContinuousClock.now > deadline { return false }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}

/// A processor returning a fixed result, optionally waiting until released.
final class FakeProcessor: DictationProcessing, @unchecked Sendable {
    let result: Result<ProcessedText, Error>
    private let gate: AsyncStream<Void>?
    private let release: AsyncStream<Void>.Continuation?
    private let lock = NSLock()
    private var _calls = 0
    var calls: Int { lock.withLock { _calls } }

    init(text: String, raw: String? = nil, gated: Bool = false) {
        result = .success(ProcessedText(rawTranscript: raw ?? text, text: text, transcriptionModel: "fake", cleanupModel: "fake-cleaner"))
        if gated {
            let (stream, continuation) = AsyncStream<Void>.makeStream()
            gate = stream
            release = continuation
        } else {
            gate = nil
            release = nil
        }
    }

    init(error: Error) {
        result = .failure(error)
        gate = nil
        release = nil
    }

    func open() { release?.yield(); release?.finish() }

    func process(audioURL: URL, target: DictationTarget) async throws -> ProcessedText {
        lock.withLock { _calls += 1 }
        if let gate {
            for await _ in gate { break }
        }
        return try result.get()
    }
}

final class FakeInserter: TextInserting, @unchecked Sendable {
    private let lock = NSLock()
    private var _inserted: [String] = []
    private var _targets: [DictationTarget] = []
    var error: Error?
    var inserted: [String] { lock.withLock { _inserted } }
    var targets: [DictationTarget] { lock.withLock { _targets } }

    func insert(_ text: String, into target: DictationTarget) async throws {
        if let error { throw error }
        lock.withLock {
            _inserted.append(text)
            _targets.append(target)
        }
    }
}

/// Emits the number of received buffers as preview text.
final class FakeLivePreview: LiveTranscribing, @unchecked Sendable {
    private let lock = NSLock()
    private var onUpdate: (@Sendable (String) -> Void)?
    private(set) var buffers = 0
    private(set) var stopped = false

    func start(onUpdate: @escaping @Sendable (String) -> Void) {
        lock.withLock { self.onUpdate = onUpdate }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        let (count, update) = lock.withLock { () -> (Int, (@Sendable (String) -> Void)?) in
            buffers += 1
            return (buffers, onUpdate)
        }
        update?("preview \(count)")
    }

    func stop() { lock.withLock { stopped = true } }
}

struct TestError: Error, LocalizedError {
    var errorDescription: String? { "boom" }
}
