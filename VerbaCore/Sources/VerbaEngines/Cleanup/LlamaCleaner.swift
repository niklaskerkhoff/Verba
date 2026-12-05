import Foundation
import LlamaSwift
import VerbaCore

public enum LlamaError: Error, LocalizedError {
    case modelNotFound(String)
    case loadFailed(String)
    case contextFailed
    case tokenizeFailed
    case decodeFailed(Int32)
    case promptTooLong

    public var errorDescription: String? {
        switch self {
        case .modelNotFound(let path): "Model file not found: \(path)"
        case .loadFailed(let path): "Could not load the model at \(path)."
        case .contextFailed: "Could not create the llama.cpp context."
        case .tokenizeFailed: "Could not tokenize the prompt."
        case .decodeFailed(let code): "llama.cpp decoding failed (\(code))."
        case .promptTooLong: "The text is too long for the cleanup model."
        }
    }
}

/// A loaded GGUF model and context. Not thread-safe: used from the
/// `LlamaCleaner` actor only.
final class LlamaModel: @unchecked Sendable {
    private let model: OpaquePointer
    private let context: OpaquePointer
    private let vocab: OpaquePointer
    let contextSize: Int32

    private static let backendOnce: Void = { llama_backend_init() }()

    init(path: String, contextSize: Int32 = 4096) throws {
        _ = Self.backendOnce
        guard FileManager.default.fileExists(atPath: path) else { throw LlamaError.modelNotFound(path) }

        var modelParams = llama_model_default_params()
        modelParams.n_gpu_layers = 999 // everything on Metal
        guard let model = llama_model_load_from_file(path, modelParams) else {
            throw LlamaError.loadFailed(path)
        }
        var contextParams = llama_context_default_params()
        contextParams.n_ctx = UInt32(contextSize)
        contextParams.n_batch = UInt32(contextSize)
        let threads = Int32(max(1, min(8, ProcessInfo.processInfo.activeProcessorCount - 2)))
        contextParams.n_threads = threads
        contextParams.n_threads_batch = threads
        guard let context = llama_init_from_model(model, contextParams) else {
            llama_model_free(model)
            throw LlamaError.contextFailed
        }
        self.model = model
        self.context = context
        self.vocab = llama_model_get_vocab(model)
        self.contextSize = contextSize
    }

    deinit {
        llama_free(context)
        llama_model_free(model)
    }

    /// Formats a system + user message with the model's chat template.
    func chatPrompt(system: String, user: String, assistantPrefix: String = "") -> String {
        let template = llama_model_chat_template(model, nil)
        // Gemma 4's template is not among llama.cpp's built-in formats. It
        // thinks only when the system turn starts with <|think|>, which is
        // left out here.
        if let template, String(cString: template).contains("<|turn>") {
            return "<|turn>system\n\(system)<turn|>\n<|turn>user\n\(user)<turn|>\n<|turn>model\n" + assistantPrefix
        }
        let roles = [strdup("system"), strdup("user")]
        let contents = [strdup(system), strdup(user)]
        defer {
            roles.forEach { free($0) }
            contents.forEach { free($0) }
        }
        var messages = [
            llama_chat_message(role: roles[0], content: contents[0]),
            llama_chat_message(role: roles[1], content: contents[1]),
        ]
        var buffer = [CChar](repeating: 0, count: (system.utf8.count + user.utf8.count) * 2 + 1024)
        var length = llama_chat_apply_template(template, &messages, messages.count, true, &buffer, Int32(buffer.count))
        if length > buffer.count {
            buffer = [CChar](repeating: 0, count: Int(length) + 1)
            length = llama_chat_apply_template(template, &messages, messages.count, true, &buffer, Int32(buffer.count))
        }
        guard length > 0 else {
            // Fallback: ChatML.
            return "<|im_start|>system\n\(system)<|im_end|>\n<|im_start|>user\n\(user)<|im_end|>\n<|im_start|>assistant\n" + assistantPrefix
        }
        let bytes = buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self) + assistantPrefix
    }

    /// Greedy generation until an end-of-generation token or `maxTokens`.
    func generate(prompt: String, maxTokens: Int) throws -> String {
        llama_memory_clear(llama_get_memory(context), true)

        let tokens = try tokenize(prompt)
        guard tokens.count + maxTokens < Int(contextSize) else { throw LlamaError.promptTooLong }

        let sampler = llama_sampler_chain_init(llama_sampler_chain_default_params())
        defer { llama_sampler_free(sampler) }
        llama_sampler_chain_add(sampler, llama_sampler_init_greedy())

        guard let batch = llama_batch_ext_init(context) else { throw LlamaError.contextFailed }
        defer { llama_batch_ext_free(batch) }

        var position: llama_pos = 0
        try process(tokens, batch: batch, position: &position)

        var output: [UInt8] = []
        for _ in 0..<maxTokens {
            try Task.checkCancellation()
            let token = llama_sampler_sample(sampler, context, -1)
            if llama_vocab_is_eog(vocab, token) { break }
            output.append(contentsOf: piece(token))
            try process([token], batch: batch, position: &position)
        }
        return String(decoding: output, as: UTF8.self)
    }

    /// Feeds tokens to the model; logits are requested for the last one only.
    private func process(_ tokens: [llama_token], batch: OpaquePointer, position: inout llama_pos) throws {
        llama_batch_ext_clear(batch)
        for (offset, token) in tokens.enumerated() {
            let index = llama_batch_ext_add_token(batch, 0, token)
            guard index >= 0 else { throw LlamaError.decodeFailed(index) }
            var pos = position + llama_pos(offset)
            llama_batch_ext_set_pos(batch, index, &pos)
            llama_batch_ext_set_output_logits(batch, index, offset == tokens.count - 1)
        }
        let status = llama_process(context, LLAMA_PROCESS_TYPE_DECODE, batch)
        guard status == 0 else { throw LlamaError.decodeFailed(status) }
        position += llama_pos(tokens.count)
    }

    private func tokenize(_ text: String) throws -> [llama_token] {
        let utf8Count = Int32(text.utf8.count)
        var tokens = [llama_token](repeating: 0, count: Int(utf8Count) + 16)
        var count = llama_tokenize(vocab, text, utf8Count, &tokens, Int32(tokens.count), true, true)
        if count < 0 {
            tokens = [llama_token](repeating: 0, count: Int(-count))
            count = llama_tokenize(vocab, text, utf8Count, &tokens, Int32(tokens.count), true, true)
        }
        guard count >= 0 else { throw LlamaError.tokenizeFailed }
        return Array(tokens.prefix(Int(count)))
    }

    private func piece(_ token: llama_token) -> [UInt8] {
        var buffer = [CChar](repeating: 0, count: 64)
        var length = llama_token_to_piece(vocab, token, &buffer, Int32(buffer.count), 0, false)
        if length < 0 {
            buffer = [CChar](repeating: 0, count: Int(-length))
            length = llama_token_to_piece(vocab, token, &buffer, Int32(buffer.count), 0, false)
        }
        return buffer.prefix(Int(max(0, length))).map { UInt8(bitPattern: $0) }
    }
}

/// Cleanup with a small local GGUF model via llama.cpp.
///
/// The model stays loaded between dictations and is unloaded after a period
/// of inactivity.
public actor LlamaCleaner: Cleaner {
    public let modelURL: URL
    private let idleUnloadDelay: Duration
    private var model: LlamaModel?
    private var unloadTask: Task<Void, Never>?

    public init(modelURL: URL, idleUnloadDelay: Duration = .seconds(10 * 60)) {
        self.modelURL = modelURL
        self.idleUnloadDelay = idleUnloadDelay
    }

    /// Loads the model in the background (call when the bar opens).
    public func prepare() {
        _ = try? loadedModel()
    }

    public func clean(_ transcript: String, context: CleanupContext) async throws -> String {
        let model = try loadedModel()
        unloadTask?.cancel()
        defer { scheduleUnload() }
        let prompt = model.chatPrompt(
            system: CleanupPrompt.instructions(for: context),
            user: CleanupPrompt.prompt(for: transcript)
        )
        let words = transcript.split(whereSeparator: \.isWhitespace).count
        let output = try model.generate(prompt: prompt, maxTokens: max(64, words * 4 + 32))
        return Self.stripThinking(output)
    }

    /// Removes a thinking block in case a model emits one anyway
    /// (`<think>…</think>`, Gemma 4: `<|channel>thought…<channel|>`).
    static func stripThinking(_ text: String) -> String {
        for marker in ["</think>", "<channel|>"] {
            if let end = text.range(of: marker) {
                return String(text[end.upperBound...])
            }
        }
        return text
    }

    private func loadedModel() throws -> LlamaModel {
        if let model { return model }
        let model = try LlamaModel(path: modelURL.path)
        self.model = model
        scheduleUnload()
        return model
    }

    private func scheduleUnload() {
        unloadTask?.cancel()
        let delay = idleUnloadDelay
        unloadTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await self?.unload()
        }
    }

    public func unload() {
        unloadTask?.cancel()
        unloadTask = nil
        model = nil
    }
}
