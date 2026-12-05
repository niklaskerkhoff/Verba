import Foundation

/// Removes silence from a recording before Whisper sees it.
///
/// The bar keeps recording while the user pauses, thinks or clicks around,
/// so recordings contain long stretches of background noise. Whisper fills
/// those with invented phrases learned from video subtitles ("Vielen Dank.",
/// "Thank you.", "Untertitel …", or text in another language), and a silent
/// start makes its language detection guess wrong. Measured on real
/// dictations: speech frames are above 0.005 RMS, the background below 0.001.
public enum SilenceTrimmer {
    /// Samples per second of the recordings (16 kHz mono).
    public static let sampleRate = 16_000

    /// Settings, in seconds and RMS levels.
    public struct Options: Sendable {
        /// Absolute minimum level of speech.
        public var minimumLevel: Float = 0.004
        /// Speech must also be this many times louder than the background.
        public var noiseFactor: Float = 4
        /// Pauses shorter than this stay inside one speech region.
        public var mergeGap: Double = 0.5
        /// A region needs at least this much sound above the threshold
        /// (filters clicks and short noises).
        public var minimumRegionSound: Double = 0.2
        /// Without at least this much speech the recording counts as silent.
        public var minimumTotalSound: Double = 0.4
        /// Audio kept before and after each region.
        public var padding: Double = 0.3
        /// Pauses longer than this are shortened to `shortenedPause`.
        public var longPause: Double = 1.5
        public var shortenedPause: Double = 0.6

        public init() {}
    }

    /// Returns the speech parts of `samples`: leading and trailing silence
    /// removed, long pauses shortened, isolated noises dropped. Returns an
    /// empty array if the recording contains no speech.
    public static func removingSilence(
        _ samples: [Float],
        sampleRate: Int = SilenceTrimmer.sampleRate,
        options: Options = Options()
    ) -> [Float] {
        let frameLength = sampleRate / 50 // 20 ms
        let frameDuration = 0.02
        guard samples.count >= frameLength else { return [] }

        let frameCount = samples.count / frameLength
        var levels = [Float](repeating: 0, count: frameCount)
        for frame in 0..<frameCount {
            var sum: Float = 0
            let start = frame * frameLength
            for index in start..<(start + frameLength) {
                sum += samples[index] * samples[index]
            }
            levels[frame] = (sum / Float(frameLength)).squareRoot()
        }
        let noiseFloor = levels.sorted()[frameCount / 10]
        let threshold = max(options.minimumLevel, noiseFloor * options.noiseFactor)

        // Regions of active frames, merged across short pauses.
        var regions: [(start: Int, end: Int, active: Int)] = []
        let mergeFrames = Int(options.mergeGap / frameDuration)
        for frame in 0..<frameCount where levels[frame] >= threshold {
            if let last = regions.last, frame - last.end <= mergeFrames {
                regions[regions.count - 1].end = frame + 1
                regions[regions.count - 1].active += 1
            } else {
                regions.append((frame, frame + 1, 1))
            }
        }
        let minimumActive = Int(options.minimumRegionSound / frameDuration)
        regions = regions.filter { $0.active >= minimumActive }
        let totalActive = regions.reduce(0) { $0 + $1.active }
        guard totalActive >= Int(options.minimumTotalSound / frameDuration) else { return [] }

        // Padded sample ranges; overlapping ones merge.
        let padding = Int(options.padding * Double(sampleRate))
        var ranges: [Range<Int>] = []
        for region in regions {
            let range = max(0, region.start * frameLength - padding)..<min(samples.count, region.end * frameLength + padding)
            if let last = ranges.last, range.lowerBound <= last.upperBound {
                ranges[ranges.count - 1] = last.lowerBound..<max(last.upperBound, range.upperBound)
            } else {
                ranges.append(range)
            }
        }

        // Join, keeping short pauses as they are and shortening long ones.
        let longPause = Int(options.longPause * Double(sampleRate))
        let shortenedHalf = Int(options.shortenedPause * Double(sampleRate)) / 2
        var output: [Float] = []
        output.reserveCapacity(ranges.reduce(0) { $0 + $1.count })
        for (index, range) in ranges.enumerated() {
            if index > 0 {
                let previous = ranges[index - 1]
                let gap = range.lowerBound - previous.upperBound
                if gap <= longPause {
                    output.append(contentsOf: samples[previous.upperBound..<range.lowerBound])
                } else {
                    output.append(contentsOf: samples[previous.upperBound..<(previous.upperBound + shortenedHalf)])
                    output.append(contentsOf: samples[(range.lowerBound - shortenedHalf)..<range.lowerBound])
                }
            }
            output.append(contentsOf: samples[range])
        }
        return output
    }
}

/// Drops Whisper output that is certainly not speech.
public enum WhisperSegmentFilter {
    /// Subtitle credits Whisper learned from video subtitles and produces in
    /// silence; nobody dictates them.
    static let creditPatterns = [
        #"(?i)untertitel(ung)? (im auftrag|des|der|von|by)"#,
        #"(?i)amara\.org"#,
        #"(?i)^\W*subtitles by"#,
        #"(?i)^\W*copyright \w+ \d{4}\W*$"#,
    ]

    /// Sound descriptions from subtitles: "*coughs*", "[Musik]", "(Lachen)".
    static let soundDescription = #"^\W*[\*\[\(♪][^\*\]\)♪]*[\*\]\)♪]\W*$"#

    /// Keeps segments unless they are a subtitle credit, a sound description
    /// or only punctuation.
    public static func keep(_ segments: [String]) -> [String] {
        segments.filter { text in
            guard text.contains(where: { $0.isLetter || $0.isNumber }) else { return false }
            if text.range(of: soundDescription, options: .regularExpression) != nil { return false }
            return !creditPatterns.contains { text.range(of: $0, options: .regularExpression) != nil }
        }
    }
}
