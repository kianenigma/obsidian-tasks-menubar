import SwiftUI
import VaultKit

struct DetectionBadges: View {
    let validation: VaultValidationResult?

    var body: some View {
        if let v = validation {
            HStack(spacing: 6) {
                if v.isVault {
                    badge("Obsidian vault", systemImage: "checkmark.seal.fill", color: .green)
                    switch v.tasksPlugin {
                    case .enabled:
                        badge("Tasks plugin", systemImage: "checkmark.seal.fill", color: .green)
                    case .installed:
                        badge("Tasks installed (off)", systemImage: "exclamationmark.triangle.fill", color: .orange)
                    case .absent:
                        badge("No Tasks plugin", systemImage: "circle", color: .secondary)
                    }
                } else {
                    badge("Plain markdown folder", systemImage: "folder", color: .secondary)
                }
            }
        }
    }

    private func badge(_ text: String, systemImage: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: systemImage)
            Text(text)
        }
        .font(.caption2)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .foregroundStyle(color)
        .background(color.opacity(0.15), in: Capsule())
    }
}
