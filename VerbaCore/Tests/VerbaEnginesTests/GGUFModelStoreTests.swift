import Foundation
import Testing
@testable import VerbaEngines

struct GGUFModelStoreTests {
    let directory = FileManager.default.temporaryDirectory.appending(path: "verba-gguf-\(UUID().uuidString)")

    @Test func downloadURL() {
        #expect(GGUFModelStore.downloadURL(repository: "unsloth/Qwen3-4B-Instruct-2507-GGUF", fileName: "a.gguf").absoluteString
            == "https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF/resolve/main/a.gguf")
    }

    @Test func installsVerifiesAndRemoves() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appending(path: "source.bin")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("hello gguf".utf8).write(to: source)
        let store = GGUFModelStore(directory: directory.appending(path: "GGUF"))
        let hash = try GGUFModelStore.sha256(of: source)
        #expect(hash == "1401b495ac16636adac8a011e6ff394a226c1248a6489121667981e5b0b84a8b")

        try await store.install(from: source, fileName: "model.gguf", sha256: hash, progress: { _ in })
        #expect(store.isInstalled(fileName: "model.gguf"))
        try store.remove(fileName: "model.gguf")
        #expect(!store.isInstalled(fileName: "model.gguf"))
    }

    @Test func rejectsChecksumMismatch() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appending(path: "source.bin")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("tampered".utf8).write(to: source)
        let store = GGUFModelStore(directory: directory.appending(path: "GGUF"))
        await #expect(throws: DownloadError.self) {
            try await store.install(from: source, fileName: "model.gguf", sha256: String(repeating: "0", count: 64), progress: { _ in })
        }
        #expect(!store.isInstalled(fileName: "model.gguf"))
    }
}
