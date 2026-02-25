import SwiftUI

// MARK: - RatingButtonRow

/// FSRS rating button row: Again / Hard / Good / Easy.
/// Full-width 4-column grid with animated bounce on tap.
struct RatingButtonRow: View {
    let intervalPreviews: [(FSRSRating, String)]
    let suggestedRating: FSRSRating?
    let onRate: (FSRSRating) -> Void

    init(
        intervalPreviews: [(FSRSRating, String)] = [],
        suggestedRating: FSRSRating? = nil,
        onRate: @escaping (FSRSRating) -> Void
    ) {
        self.intervalPreviews = intervalPreviews
        self.suggestedRating = suggestedRating
        self.onRate = onRate
    }

    var body: some View {
        HStack(spacing: QB.Spacing.sm) {
            ForEach(FSRSRating.allCases, id: \.rawValue) { rating in
                let interval = intervalPreviews.first(where: { $0.0 == rating })?.1
                RatingButton(
                    rating: rating,
                    intervalText: interval,
                    isSuggested: suggestedRating == rating
                ) { onRate(rating) }
            }
        }
    }
}

// MARK: - RatingButton

/// Individual FSRS rating button — tall card with icon, label, subtle gradient.
struct RatingButton: View {
    let rating: FSRSRating
    var intervalText: String? = nil
    var isSuggested: Bool = false
    let action: () -> Void

    @State private var isHovered = false
    @State private var isPressed = false

    var body: some View {
        Button(action: {
            withAnimation(QB.Motion.bouncy) { isPressed = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                withAnimation(QB.Motion.bouncy) { isPressed = false }
            }
            action()
        }) {
            VStack(spacing: QB.Spacing.sm) {
                ZStack {
                    Circle()
                        .fill(ratingColor.opacity(isHovered ? 0.22 : 0.14))
                        .frame(width: 44, height: 44)
                    Image(systemName: iconName)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(ratingColor)
                }
                Text(rating.name)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(ratingColor)
                if let interval = intervalText, !interval.isEmpty {
                    Text(interval)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundColor(ratingColor.opacity(0.8))
                } else {
                    Text(ratingSubtitle)
                        .font(.system(size: 10, weight: .regular))
                        .foregroundColor(QB.Colors.textSecondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, QB.Spacing.lg)
            .background(
                RoundedRectangle(cornerRadius: QB.Radius.card, style: .continuous)
                    .fill(ratingColor.opacity(isHovered ? 0.10 : (isSuggested ? 0.12 : 0.06)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: QB.Radius.card, style: .continuous)
                    .strokeBorder(ratingColor.opacity(isHovered ? 0.35 : (isSuggested ? 0.5 : 0.18)), lineWidth: isSuggested ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .scaleEffect(isPressed ? 0.93 : 1.0)
        .animation(QB.Motion.bouncy, value: isPressed)
        .animation(QB.Motion.snappy, value: isHovered)
        .onHover { over in isHovered = over }
    }

    private var ratingColor: Color {
        switch rating {
        case .again: return QB.Colors.again
        case .hard:  return QB.Colors.hard
        case .good:  return QB.Colors.good
        case .easy:  return QB.Colors.easy
        }
    }

    private var iconName: String {
        switch rating {
        case .again: return "arrow.counterclockwise"
        case .hard:  return "tortoise.fill"
        case .good:  return "checkmark.circle.fill"
        case .easy:  return "hare.fill"
        }
    }

    private var ratingSubtitle: String {
        switch rating {
        case .again: return "Forgot"
        case .hard:  return "Partial"
        case .good:  return "As expected"
        case .easy:  return "Too easy"
        }
    }
}
