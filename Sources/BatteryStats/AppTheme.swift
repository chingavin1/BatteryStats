import Foundation

/// Visual themes for the detail panel. `cornerRadius` is shared by the
/// AppKit vibrancy layer and the SwiftUI glass decorations so the rim light
/// always follows the rounded edge.
enum AppTheme: String, CaseIterable, Identifiable {
    case classic
    case liquidGlass

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .classic: return "Classic"
        case .liquidGlass: return "Liquid Glass"
        }
    }

    /// SF Symbol shown on the footer theme toggle.
    var symbolName: String {
        switch self {
        case .classic: return "circle.lefthalf.filled"
        case .liquidGlass: return "sparkles"
        }
    }

    /// Corner rounding (pt) applied to the panel's vibrancy layer and matched
    /// by the SwiftUI glass rim/sheen.
    var cornerRadius: CGFloat {
        switch self {
        case .classic: return 10
        case .liquidGlass: return 18
        }
    }
}
