import Foundation
import Testing
import VerbaCore
@testable import VerbaEngines

/// Compares all cleanup models that are in the test cache
/// (~/Library/Caches/Verba-Tests/GGUF) on the example sentences and, if
/// present, real dictations copied to `TestOutput/RealDictations` (history
/// entry folders). Writes `TestOutput/Eval/cleanup-comparison.md`.
///
/// Opt-in, it takes a while: `VERBA_EVAL_CLEANUP=1 swift test --filter CleanupComparison`.
/// `VERBA_EVAL_MODELS=gemma4_E2B,qwen3_4B` limits the models.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["VERBA_EVAL_CLEANUP"] != nil))
struct CleanupComparison {
    struct Case {
        var name: String
        var transcript: String
        var context: CleanupContext
        var example: CleanupExample?
    }

    struct Row {
        var model: CleanupModelID
        var caseName: String
        var milliseconds: Int
        var output: String
        var accepted: Bool
        var checksPassed: Bool?
        var added: Int
        var removed: Int
        var originalWords: Int
    }

    static var models: [CleanupModelID] {
        let filter = ProcessInfo.processInfo.environment["VERBA_EVAL_MODELS"]?
            .split(separator: ",").map(String.init)
        return CleanupModelID.allCases.filter { model in
            guard let source = model.ggufSource else { return false }
            if let filter, !filter.contains(model.rawValue) { return false }
            return FileManager.default.fileExists(atPath: Self.url(source.file).path)
        }
    }

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    static func url(_ file: String) -> URL {
        EngineFixtures.cacheDirectory.appending(path: "GGUF").appending(path: file)
    }

    /// Real dictations: raw transcripts of history entries with at least
    /// eight words, normalized like the app does before cleanup.
    static func realDictations() -> [Case] {
        let directory = EngineFixtures.outputDirectory.appending(path: "RealDictations")
        let folders = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        var seen = Set<String>()
        var cases: [(Date, Case)] = []
        for folder in folders {
            guard let data = try? Data(contentsOf: folder.appending(path: "entry.json")),
                  let entry = try? Self.decoder.decode(HistoryEntry.self, from: data),
                  let raw = entry.rawTranscript.map(TranscriptNormalizer.normalize),
                  raw.split(separator: " ").count >= 8, seen.insert(raw).inserted else { continue }
            let context = CleanupContext(language: .automatic, targetApp: nil)
            cases.append((entry.date, Case(name: "real", transcript: raw, context: context)))
        }
        return cases.sorted { $0.0 < $1.0 }.enumerated().map { index, item in
            var c = item.1
            c.name = "real-\(index + 1)"
            return c
        }
    }

    static var cases: [Case] {
        CleanupExample.extended.map { Case(name: $0.name, transcript: $0.transcript, context: $0.context, example: $0) }
            + realDictations()
    }

    @Test func compareModels() async throws {
        let models = Self.models
        try #require(!models.isEmpty, "no cleanup models in the test cache")
        let cases = Self.cases
        var rows: [Row] = []
        var loadTimes: [CleanupModelID: Int] = [:]
        let safetyNet = SafetyNet()

        for model in models {
            let cleaner = LlamaCleaner(modelURL: Self.url(model.ggufSource!.file))
            let loadStart = ContinuousClock.now
            await cleaner.prepare()
            loadTimes[model] = Int((ContinuousClock.now - loadStart) / .milliseconds(1))
            // Warm-up (Metal shaders), not measured.
            _ = try? await cleaner.clean("Hallo, das ist ein Test.", context: CleanupContext(language: .german, targetApp: nil))

            for item in cases {
                let start = ContinuousClock.now
                let raw = (try? await cleaner.clean(item.transcript, context: item.context)) ?? "<error>"
                let ms = Int((ContinuousClock.now - start) / .milliseconds(1))
                let output = TranscriptNormalizer.normalize(CleanupPrompt.postprocess(raw))
                let report = safetyNet.compare(original: item.transcript, cleaned: output)
                var checks: Bool?
                if let example = item.example {
                    let words = lowercasedWords(output)
                    checks = example.mustContain.allSatisfy(words.contains)
                        && !example.mustNotContain.contains(where: words.contains)
                        && (!example.expectsLineBreak || output.contains("\n"))
                }
                let row = Row(
                    model: model, caseName: item.name, milliseconds: ms, output: output,
                    accepted: safetyNet.accepts(original: item.transcript, cleaned: output),
                    checksPassed: checks, added: report.added, removed: report.removed,
                    originalWords: report.originalWords
                )
                rows.append(row)
                print("[\(model.rawValue)] [\(item.name)] \(ms) ms \(row.accepted ? "ok" : "REJECTED") \(checks.map { $0 ? "pass" : "FAIL" } ?? "-") \(output.replacingOccurrences(of: "\n", with: "⏎"))")
            }
            await cleaner.unload()
        }
        try write(report(rows: rows, cases: cases, models: models, loadTimes: loadTimes))
    }

    func report(rows: [Row], cases: [Case], models: [CleanupModelID], loadTimes: [CleanupModelID: Int]) -> String {
        var lines = ["# Cleanup model comparison", "", "Generated \(Date().formatted(.iso8601)).", ""]
        lines.append("| Model | Size | Load | Median | Checks passed | Safety net rejections | Words added / removed |")
        lines.append("|---|---|---|---|---|---|---|")
        for model in models {
            let own = rows.filter { $0.model == model }
            let times = own.map(\.milliseconds).sorted()
            let median = times.isEmpty ? 0 : times[times.count / 2]
            let checked = own.compactMap(\.checksPassed)
            let size = model.downloadSize.map { String(format: "%.1f GB", Double($0) / 1e9) } ?? "–"
            lines.append("| \(model.displayName) | \(size) | \(loadTimes[model] ?? 0) ms | \(median) ms | \(checked.filter { $0 }.count)/\(checked.count) | \(own.filter { !$0.accepted }.count)/\(own.count) | \(own.map(\.added).reduce(0, +)) / \(own.map(\.removed).reduce(0, +)) |")
        }
        lines.append("")
        for item in cases {
            lines.append("## \(item.name)")
            lines.append("")
            lines.append("> " + item.transcript.replacingOccurrences(of: "\n", with: "\n> "))
            lines.append("")
            for row in rows where row.caseName == item.name {
                let flags = [row.accepted ? nil : "rejected by safety net",
                             row.checksPassed == false ? "checks failed" : nil].compactMap { $0 }
                lines.append("**\(row.model.displayName)** (\(row.milliseconds) ms, +\(row.added)/−\(row.removed) words\(flags.isEmpty ? "" : ", " + flags.joined(separator: ", ")))")
                lines.append("")
                lines.append(row.output.isEmpty ? "_(empty)_" : row.output)
                lines.append("")
            }
        }
        return lines.joined(separator: "\n")
    }

    func write(_ markdown: String) throws {
        let directory = EngineFixtures.outputDirectory.appending(path: "Eval")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try markdown.write(to: directory.appending(path: "cleanup-comparison.md"), atomically: true, encoding: .utf8)
    }
}
