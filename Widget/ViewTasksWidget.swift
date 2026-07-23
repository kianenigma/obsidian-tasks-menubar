import WidgetKit
import SwiftUI
import VaultKit

struct ViewTasksEntry: TimelineEntry {
    let date: Date
    let configuration: ViewTasksIntent
    let tasks: [TaskItem]
    let placeholderMessage: String?
}

struct ViewTasksProvider: AppIntentTimelineProvider {
    typealias Entry = ViewTasksEntry
    typealias Intent = ViewTasksIntent

    func placeholder(in context: Context) -> ViewTasksEntry {
        ViewTasksEntry(date: Date(), configuration: ViewTasksIntent(), tasks: sampleTasks, placeholderMessage: nil)
    }

    func snapshot(for configuration: ViewTasksIntent, in context: Context) async -> ViewTasksEntry {
        await loadEntry(for: configuration)
    }

    func timeline(for configuration: ViewTasksIntent, in context: Context) async -> Timeline<ViewTasksEntry> {
        let entry = await loadEntry(for: configuration)
        // Refresh hourly — tasks only change when the user adds/edits.
        let next = Calendar.current.date(byAdding: .minute, value: 60, to: Date()) ?? Date().addingTimeInterval(3600)
        return Timeline(entries: [entry], policy: .after(next))
    }

    private func loadEntry(for configuration: ViewTasksIntent) async -> ViewTasksEntry {
        guard let vaultEntity = configuration.vault,
              let link = VaultLinkStore().load().first(where: { $0.id == vaultEntity.id }) else {
            return ViewTasksEntry(
                date: Date(),
                configuration: configuration,
                tasks: [],
                placeholderMessage: "Open the app and link a vault."
            )
        }
        do {
            let located = try await VaultStore().tasks(
                in: link,
                relativePath: configuration.relativePath,
                underHeading: configuration.heading
            )
            // Hide done/cancelled tasks unless the widget is configured to show them.
            let visible = configuration.showCompleted ? located : located.filter { $0.task.isActionable }
            let prefix = Array(visible.prefix(max(1, configuration.maxTasks)))
            return ViewTasksEntry(
                date: Date(),
                configuration: configuration,
                tasks: prefix.map(\.task),
                placeholderMessage: prefix.isEmpty ? "No tasks here yet." : nil
            )
        } catch {
            return ViewTasksEntry(
                date: Date(),
                configuration: configuration,
                tasks: [],
                placeholderMessage: error.localizedDescription
            )
        }
    }

    private var sampleTasks: [TaskItem] {
        [
            TaskItem(description: "Review weekly plan", priority: .high, dueDate: Date()),
            TaskItem(description: "Reply to Maya", priority: .high),
            TaskItem(description: "Pick up groceries", priority: .medium, tags: ["errand"])
        ]
    }
}

struct ViewTasksWidget: Widget {
    let kind: String = "ObsidianSidecar.ViewTasks"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: ViewTasksIntent.self,
            provider: ViewTasksProvider()
        ) { entry in
            TaskListWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(Self.tapURL(for: entry))
        }
        .configurationDisplayName("View Tasks")
        .description("Render tasks under a file + optional heading.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }

    /// Destination for a tap on the widget, per the configured `tapAction`.
    /// Returns nil (no-op tap) until a vault is selected.
    static func tapURL(for entry: ViewTasksEntry) -> URL? {
        guard let vault = entry.configuration.vault else { return nil }
        let file = entry.configuration.relativePath
        let heading = entry.configuration.heading
        switch entry.configuration.tapAction {
        case .openObsidian:
            // Resolve the current folder name from the shared store rather than trusting the
            // entity's cached `name` — this is the same value the in-app "Open in Obsidian" uses.
            let vaultName = VaultLinkStore().load().first { $0.id == vault.id }?.displayName ?? vault.name
            // With a file selected, open that note; otherwise just open the vault (the form we know works).
            if let selected = entry.configuration.file?.id {
                return ObsidianURL.open(vaultName: vaultName, file: selected, heading: heading)
            }
            return ObsidianURL.openVault(named: vaultName)
        case .composeInApp:
            return DeeplinkURL.compose(vaultID: vault.id, relativePath: file, heading: heading)
        }
    }
}
