import AVFAudio
import Foundation
import Testing
@testable import VerbaCore

struct AudioCaptureTests {
    let temp = TemporaryDirectory()

    @Test func convertsFileTo16kMonoM4A() throws {
        let output = temp.url.appending(path: "audio.m4a")
        let levels = LevelCollector()
        let sink = try AudioCaptureSink(outputURL: output, onLevel: { levels.add($0) })
        let source = FileAudioSource(url: Fixtures.url("de_short"))
        try source.start(into: sink)
        sink.finish()

        let file = try AVAudioFile(forReading: output)
        #expect(file.fileFormat.sampleRate == 16_000)
        #expect(file.fileFormat.channelCount == 1)
        let seconds = Double(file.length) / file.fileFormat.sampleRate
        #expect(abs(seconds - 2.93) < 0.3)
        #expect(abs(sink.duration - 2.93) < 0.3)
        #expect(levels.values.contains { $0 > 0.3 }, "speech should produce a visible level")
    }

    @Test func levelMeterMapsDecibels() {
        #expect(LevelMeter.normalized(rms: 0) == 0)
        #expect(LevelMeter.normalized(rms: 1) == 1)
        #expect(abs(LevelMeter.normalized(rms: 0.0316) - 0.4) < 0.01) // -30 dBFS
        #expect(LevelMeter.normalized(rms: 0.0001) == 0) // -80 dBFS, below floor
    }
}

final class LevelCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Float] = []
    func add(_ value: Float) { lock.withLock { storage.append(value) } }
    var values: [Float] { lock.withLock { storage } }
}
