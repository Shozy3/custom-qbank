import SwiftUI

// MARK: - HealthBar

/// Animated warm health bar — amber→sage gradient keyed on mastery value.
struct HealthBar: View {
    let value: Double  // 0.0 (struggling) → 1.0 (mastered)
    var height: CGFloat = 10
    var animateOnAppear: Bool = true

    @State private var displayValue: Double = 0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                // Track
                RoundedRectangle(cornerRadius: height / 2, style: .continuous)
                    .fill(QB.Colors.border.opacity(0.35))

                // Filled portion with gradient
                RoundedRectangle(cornerRadius: height / 2, style: .continuous)
                    .fill(barGradient)
                    .frame(width: max(height, geo.size.width * min(max(displayValue, 0), 1)))
                    .animation(QB.Motion.spring, value: displayValue)

                // Shine overlay
                RoundedRectangle(cornerRadius: height / 2, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [.white.opacity(0.22), .clear],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
                    .frame(width: max(height, geo.size.width * min(max(displayValue, 0), 1)))
                    .animation(QB.Motion.spring, value: displayValue)
            }
        }
        .frame(height: height)
        .onAppear {
            if animateOnAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    withAnimation(QB.Motion.spring) { displayValue = value }
                }
            } else {
                displayValue = value
            }
        }
        .onChange(of: value) { newVal in
            withAnimation(QB.Motion.spring) { displayValue = newVal }
        }
    }

    private var barGradient: LinearGradient {
        let startColor: Color
        let endColor: Color
        if displayValue >= 0.7 {
            startColor = Color(red: 0.45, green: 0.72, blue: 0.40)  // sage
            endColor   = QB.Colors.success
        } else if displayValue >= 0.4 {
            startColor = QB.Colors.accent
            endColor   = QB.Colors.warning
        } else {
            startColor = QB.Colors.error
            endColor   = Color(red: 0.85, green: 0.38, blue: 0.25)
        }
        return LinearGradient(colors: [startColor, endColor], startPoint: .leading, endPoint: .trailing)
    }
}
