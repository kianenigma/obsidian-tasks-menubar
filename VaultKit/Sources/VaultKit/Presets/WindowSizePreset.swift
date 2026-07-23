import CoreGraphics

/// How large the menu-bar panel draws. Width steps up noticeably between presets; height barely
/// changes (the list just gets a touch taller). `compact` is the default and matches the original
/// panel size.
public enum WindowSizePreset: String, CaseIterable, Codable, Sendable, Identifiable {
    case compact
    case normal
    case large

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .compact: return "Compact"
        case .normal: return "Normal"
        case .large: return "Large"
        }
    }

    public var width: CGFloat {
        switch self {
        case .compact: return 400
        case .normal: return 480
        case .large: return 560
        }
    }

    public var height: CGFloat {
        switch self {
        case .compact: return 560
        case .normal: return 580
        case .large: return 600
        }
    }
}
