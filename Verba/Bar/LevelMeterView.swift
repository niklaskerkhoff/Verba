import SwiftUI

/// A compact waveform made of the most recent input levels.
struct LevelMeterView: View {
    var levels: [Float]
    var isActive: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(levels.indices, id: \.self) { index in
                Capsule()
                    .fill(isActive ? Color.accentColor : Color.secondary.opacity(0.5))
                    .frame(width: 2.5, height: max(3, CGFloat(levels[index]) * 28))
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
