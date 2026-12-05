import SwiftUI

/// Sweeps a highlight through its content: a gradient mask moving from left
/// to right, used while the transcript is being processed.
struct Shimmer: ViewModifier {
    var isActive: Bool
    var duration: Double = 1.6

    func body(content: Content) -> some View {
        if isActive {
            TimelineView(.animation) { timeline in
                let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: duration) / duration
                content.mask {
                    GeometryReader { proxy in
                        let width = proxy.size.width
                        LinearGradient(
                            stops: [
                                .init(color: .black.opacity(0.35), location: 0),
                                .init(color: .black, location: 0.5),
                                .init(color: .black.opacity(0.35), location: 1),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: width * 0.8)
                        .offset(x: -width * 0.8 + (width * 1.8) * phase)
                        .frame(width: width, alignment: .leading)
                        .background(Color.black.opacity(0.35))
                    }
                }
            }
        } else {
            content
        }
    }
}

extension View {
    func shimmer(_ isActive: Bool = true) -> some View {
        modifier(Shimmer(isActive: isActive))
    }
}

#Preview {
    Text(verbatim: "Das Meeting morgen beginnt um zehn Uhr. Bitte bring die Unterlagen mit.")
        .font(.system(size: 15))
        .shimmer()
        .padding()
}
