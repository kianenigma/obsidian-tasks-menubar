import Foundation

/// Where the automatic due tab (`Preset.dueTab`) sits among the tabs.
public enum DueTabPosition: String, CaseIterable, Identifiable, Sendable {
    case first
    case last

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .first: return "First"
        case .last: return "Last"
        }
    }
}
