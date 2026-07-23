import AppIntents
import WidgetKit

/// What happens when the user taps the widget.
enum WidgetTapAction: String, AppEnum {
    case openObsidian
    case composeInApp

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "When tapped" }
    static var caseDisplayRepresentations: [WidgetTapAction: DisplayRepresentation] {
        [
            .openObsidian: "Open the file in Obsidian",
            .composeInApp: "Add a task in Sidecar"
        ]
    }
}

struct ViewTasksIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "View Tasks" }
    static var description: IntentDescription { "Show the tasks under a chosen file + heading." }

    @Parameter(title: "Vault")
    var vault: VaultEntity?

    @Parameter(title: "File")
    var file: VaultFileEntity?

    @Parameter(title: "Heading (optional)")
    var heading: String?

    @Parameter(title: "Max tasks", default: 6, controlStyle: .field, inclusiveRange: (1, 40))
    var maxTasks: Int

    @Parameter(title: "Show completed", description: "Include done and cancelled tasks.", default: false)
    var showCompleted: Bool

    @Parameter(title: "When tapped", default: .openObsidian)
    var tapAction: WidgetTapAction

    /// The chosen file's vault-relative path, defaulting to the inbox if nothing is selected yet.
    var relativePath: String { file?.id ?? "Inbox.md" }
}
