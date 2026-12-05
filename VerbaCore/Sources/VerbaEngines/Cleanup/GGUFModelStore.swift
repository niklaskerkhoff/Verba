import CryptoKit
import Foundation
import VerbaCore

public enum DownloadError: Error, LocalizedError {
    case httpStatus(Int)
    case checksumMismatch

    public var errorDescription: String? {
        switch self {
        case .httpStatus(let code): "The download failed (HTTP \(code))."
        case .checksumMismatch: "The downloaded file is damaged (checksum mismatch)."
        }
    }
}

/// Downloads and stores single-file GGUF models from Hugging Face.
public struct GGUFModelStore: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public init(paths: VerbaPaths) {
        self.init(directory: paths.modelsDirectory.appending(path: "GGUF", directoryHint: .isDirectory))
    }

    public func fileURL(fileName: String) -> URL {
        directory.appending(path: fileName)
    }

    public func isInstalled(fileName: String) -> Bool {
        FileManager.default.fileExists(atPath: fileURL(fileName: fileName).path)
    }

    public static func downloadURL(repository: String, fileName: String) -> URL {
        URL(string: "https://huggingface.co/\(repository)/resolve/main/\(fileName)")!
    }

    /// Downloads the file, verifies its SHA-256 and moves it into place.
    public func install(
        repository: String,
        fileName: String,
        sha256: String,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        try await install(
            from: Self.downloadURL(repository: repository, fileName: fileName),
            fileName: fileName,
            sha256: sha256,
            progress: progress
        )
    }

    /// Downloads `url`, verifies its SHA-256 and stores it as `fileName`.
    public func install(
        from url: URL,
        fileName: String,
        sha256: String,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let temporary = try await FileDownloader.download(url, progress: progress)
        defer { try? FileManager.default.removeItem(at: temporary) }
        try Task.checkCancellation()
        guard try Self.sha256(of: temporary) == sha256.lowercased() else {
            throw DownloadError.checksumMismatch
        }
        let destination = fileURL(fileName: fileName)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: temporary, to: destination)
    }

    public func remove(fileName: String) throws {
        let url = fileURL(fileName: fileName)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 8 * 1024 * 1024), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// URLSession download with progress reporting and cancellation.
final class FileDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let progress: @Sendable (Double) -> Void
    private var continuation: CheckedContinuation<URL, Error>?
    private let lock = NSLock()

    private init(progress: @escaping @Sendable (Double) -> Void) {
        self.progress = progress
    }

    /// Downloads `url` to a temporary file and returns its location.
    static func download(_ url: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let downloader = FileDownloader(progress: progress)
        let session = URLSession(configuration: .default, delegate: downloader, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.downloadTask(with: url)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                downloader.lock.withLock { downloader.continuation = continuation }
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    private func resume(with result: Result<URL, Error>) {
        let continuation = lock.withLock {
            let continuation = self.continuation
            self.continuation = nil
            return continuation
        }
        continuation?.resume(with: result)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        progress(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        if let response = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(response.statusCode) {
            resume(with: .failure(DownloadError.httpStatus(response.statusCode)))
            return
        }
        // The file at `location` is deleted when this method returns: move it.
        let destination = FileManager.default.temporaryDirectory.appending(path: "verba-download-\(UUID().uuidString)")
        do {
            try FileManager.default.moveItem(at: location, to: destination)
            resume(with: .success(destination))
        } catch {
            resume(with: .failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            let nsError = error as NSError
            if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled {
                resume(with: .failure(CancellationError()))
            } else {
                resume(with: .failure(error))
            }
        }
    }
}
