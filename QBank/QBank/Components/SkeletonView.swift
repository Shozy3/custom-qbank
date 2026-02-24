import SwiftUI

// MARK: - SkeletonView

/// Animated warm-amber shimmer loading placeholder.
struct SkeletonView: View {
    var width: CGFloat? = nil
    var height: CGFloat = 16
    var cornerRadius: CGFloat = QB.Radius.small

    @State private var phase: CGFloat = -1

    private let shimmerColors: [Color] = [
        QB.Colors.border.opacity(0.25),
        Color(red: 0.992, green: 0.878, blue: 0.722).opacity(0.55),
        QB.Colors.border.opacity(0.25)
    ]

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(
                LinearGradient(
                    stops: [
                        .init(color: shimmerColors[0], location: max(0, phase - 0.3)),
                        .init(color: shimmerColors[1], location: phase),
                        .init(color: shimmerColors[2], location: min(1, phase + 0.3))
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(width: width, height: height)
            .onAppear {
                withAnimation(
                    .linear(duration: 1.4).repeatForever(autoreverses: false)
                ) {
                    phase = 1.3
                }
            }
    }
}
