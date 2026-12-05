import SwiftUI

/// A compact waveform made of the most recent input levels.
struct LevelMeterView: View {
    var levels: [Float]
    var isActive: Bool
    /// The bars that fit the indicator slot (13 × 2.5 pt + 12 × 2 pt = 56.5 pt).
    var maximumBars = 13

    var body: some View {
        let visible = Array(levels.suffix(maximumBars))
        HStack(alignment: .center, spacing: 2) {
            ForEach(visible.indices, id: \.self) { index in
                Capsule()
                    .fill(isActive ? Color.accentColor : Color.secondary.opacity(0.5))
                    .frame(width: 2.5, height: max(3, CGFloat(visible[index]) * 28))
            }
        }
        .frame(height: 30)
        .animation(.easeOut(duration: 0.08), value: levels)
        .accessibilityLabel(Text("Input level"))
    }
}

#Preview {
    LevelMeterView(levels: (0..<32).map { _ in Float.random(in: 0...1) }, isActive: true)
        .padding()
}
