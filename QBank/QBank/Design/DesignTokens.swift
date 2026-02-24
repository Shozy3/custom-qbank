import SwiftUI
import AppKit

// MARK: - Adaptive Color Helper

/// Creates a SwiftUI Color that adapts between light and dark appearances.
private func adaptive(light: Color, dark: Color) -> Color {
    Color(NSColor(name: nil, dynamicProvider: { appearance in
        switch appearance.bestMatch(from: [.aqua, .darkAqua]) {
        case .darkAqua: return NSColor(dark)
        default:        return NSColor(light)
        }
    }))
}

// MARK: - QB Design System

/// Centralised design tokens for QBank.
/// All UI code should reference `QB.` exclusively — no hard-coded values.
enum QB {

    // MARK: - Colors
    enum Colors {
        // ─── Surfaces ───────────────────────────────────────────────────────
        /// Outer window / app chrome background — warm parchment
        static let background = adaptive(
            light: Color(red: 0.980, green: 0.969, blue: 0.949),   // #FAF7F2
            dark:  Color(red: 0.110, green: 0.094, blue: 0.078)    // #1C1814
        )
        /// Card / panel surface — slightly warmer white
        static let surface = adaptive(
            light: Color(red: 1.000, green: 0.992, blue: 0.980),   // #FFFDF9
            dark:  Color(red: 0.145, green: 0.118, blue: 0.094)    // #251E18
        )
        /// Elevated surface — nested cards, popovers
        static let surfaceElevated = adaptive(
            light: Color(red: 0.996, green: 0.984, blue: 0.965),   // #FEFAF7
            dark:  Color(red: 0.176, green: 0.145, blue: 0.118)    // #2D251E
        )
        /// Sidebar — slightly deeper cream
        static let sidebar = adaptive(
            light: Color(red: 0.961, green: 0.945, blue: 0.918),   // #F5F1EA
            dark:  Color(red: 0.125, green: 0.102, blue: 0.082)    // #201A15
        )

        // ─── Text ────────────────────────────────────────────────────────────
        /// Primary text — deep warm ink
        static let textPrimary = adaptive(
            light: Color(red: 0.173, green: 0.094, blue: 0.063),   // #2C1810
            dark:  Color(red: 0.949, green: 0.922, blue: 0.886)    // #F2EBE2
        )
        /// Secondary / caption text — muted warm grey-brown
        static let textSecondary = adaptive(
            light: Color(red: 0.435, green: 0.349, blue: 0.278),   // #6F5947
            dark:  Color(red: 0.600, green: 0.533, blue: 0.467)    // #998877
        )
        /// Tertiary / disabled text
        static let textTertiary = adaptive(
            light: Color(red: 0.635, green: 0.553, blue: 0.482),   // #A28D7B
            dark:  Color(red: 0.400, green: 0.345, blue: 0.290)    // #665849
        )

        // ─── Accent — Amber ──────────────────────────────────────────────────
        /// Primary amber brand color
        static let accent = Color(red: 0.851, green: 0.467, blue: 0.024)       // #D97706
        /// Warm amber for hover / pressed states
        static let accentHover = Color(red: 0.773, green: 0.400, blue: 0.012) // #C56602
        /// Tinted amber background for chips, tags, selected states
        static let accentSubtle = adaptive(
            light: Color(red: 0.996, green: 0.953, blue: 0.878),   // #FEF3E0
            dark:  Color(red: 0.259, green: 0.180, blue: 0.063)    // #422E10
        )
        /// Deep amber for on-accent text
        static let accentDark = Color(red: 0.573, green: 0.251, blue: 0.055)  // #924010

        // ─── Semantic ────────────────────────────────────────────────────────
        /// Success — muted warm sage green
        static let success = Color(red: 0.290, green: 0.490, blue: 0.349)     // #4A7D59
        static let successSubtle = adaptive(
            light: Color(red: 0.906, green: 0.961, blue: 0.918),
            dark:  Color(red: 0.071, green: 0.161, blue: 0.094)
        )
        /// Error — warm terracotta
        static let error = Color(red: 0.753, green: 0.224, blue: 0.169)       // #C0392B
        static let errorSubtle = adaptive(
            light: Color(red: 0.996, green: 0.906, blue: 0.892),
            dark:  Color(red: 0.224, green: 0.071, blue: 0.055)
        )
        /// Warning — deep amber (distinct from accent)
        static let warning = Color(red: 0.706, green: 0.333, blue: 0.055)     // #B45509
        static let warningSubtle = adaptive(
            light: Color(red: 0.996, green: 0.933, blue: 0.863),
            dark:  Color(red: 0.220, green: 0.133, blue: 0.039)
        )

        // ─── FSRS Rating colors ──────────────────────────────────────────────
        static let again = Color(red: 0.753, green: 0.224, blue: 0.169)       // terracotta
        static let hard  = Color(red: 0.780, green: 0.467, blue: 0.110)       // amber-brown
        static let good  = Color(red: 0.290, green: 0.490, blue: 0.349)       // sage
        static let easy  = Color(red: 0.231, green: 0.439, blue: 0.698)       // slate blue

        // ─── Borders ─────────────────────────────────────────────────────────
        static let border = adaptive(
            light: Color(red: 0.788, green: 0.706, blue: 0.612).opacity(0.45),
            dark:  Color(red: 0.400, green: 0.333, blue: 0.267).opacity(0.45)
        )
        static let borderStrong = adaptive(
            light: Color(red: 0.635, green: 0.533, blue: 0.431).opacity(0.6),
            dark:  Color(red: 0.510, green: 0.420, blue: 0.333).opacity(0.6)
        )

        // ─── Heatmap — amber scale ────────────────────────────────────────────
        static let heatmap0 = adaptive(
            light: Color(red: 0.922, green: 0.902, blue: 0.871),
            dark:  Color(red: 0.188, green: 0.157, blue: 0.125)
        )
        static let heatmap1 = Color(red: 0.996, green: 0.878, blue: 0.698)   // very light amber
        static let heatmap2 = Color(red: 0.992, green: 0.769, blue: 0.467)   // light amber
        static let heatmap3 = Color(red: 0.949, green: 0.600, blue: 0.200)   // medium amber
        static let heatmap4 = Color(red: 0.851, green: 0.467, blue: 0.024)   // full accent amber

        // ─── Shadow ──────────────────────────────────────────────────────────
        static let shadow = Color(red: 0.20, green: 0.10, blue: 0.00).opacity(0.09)
        static let shadowDeep = Color(red: 0.20, green: 0.10, blue: 0.00).opacity(0.16)
    }

    // MARK: - Typography
    enum Typography {
        /// Hero display — session summary titles, major numbers
        static let display   = Font.system(size: 32, weight: .bold,     design: .rounded)
        /// Large section / page titles
        static let title     = Font.system(size: 22, weight: .bold,     design: .default)
        /// Subheadings, card titles, question text
        static let headline  = Font.system(size: 17, weight: .semibold, design: .default)
        /// Body text, form labels
        static let body      = Font.system(size: 14, weight: .regular,  design: .default)
        /// Supporting / meta text
        static let caption   = Font.system(size: 12, weight: .regular,  design: .default)
        /// Timestamp, badge labels
        static let smallCap  = Font.system(size: 10, weight: .medium,   design: .rounded)
        /// Code / JSON monospace
        static let mono      = Font.system(size: 13, weight: .regular,  design: .monospaced)
        // Legacy alias kept for backward compatibility
        static let smallCaption = smallCap
    }

    // MARK: - Spacing
    enum Spacing {
        static let xs:  CGFloat = 4
        static let sm:  CGFloat = 8
        static let md:  CGFloat = 12
        static let lg:  CGFloat = 16
        static let xl:  CGFloat = 24
        static let xxl: CGFloat = 32
        static let xxxl: CGFloat = 48
    }

    // MARK: - Corner Radius
    enum Radius {
        static let small:     CGFloat = 6
        static let tag:       CGFloat = 16
        static let button:    CGFloat = 10
        static let card:      CGFloat = 16
        static let cardLarge: CGFloat = 20
    }

    // MARK: - Animation
    enum Motion {
        /// General UI transitions — buttons, state changes
        static let snappy  = Animation.spring(response: 0.26, dampingFraction: 0.82)
        /// Card reveals, panel slides
        static let spring  = Animation.spring(response: 0.42, dampingFraction: 0.70)
        /// Bouncy delights — rating buttons, confirmations
        static let bouncy  = Animation.spring(response: 0.50, dampingFraction: 0.60)
        /// Subtle fade-in
        static let fade    = Animation.easeInOut(duration: 0.22)
    }
}
