import Foundation

/// Owns the Tasks plugin engine and builds task lists off the main thread. The first build after
/// a vault change re-parses every task (about a second for 10,000 tasks), so the UI awaits this
/// instead of blocking.
public actor TasksQueryRunner {
    private var engine: TasksPluginEngine?
    private var engineError: String?

    public init() {}

    /// Builds the rows for one note (optionally one heading of it).
    public func build(
        content: String,
        filePath: String,
        vault: VaultIndex,
        onlyHeading: String?,
        allowJavaScript: Bool
    ) -> (items: [TaskListItem], count: Int) {
        let engine = loadEngine()
        engine?.enableJavaScript = allowJavaScript
        return TaskListBuilder.build(
            content: content,
            filePath: filePath,
            vault: vault,
            onlyHeading: onlyHeading,
            engine: engine,
            engineError: engineError
        )
    }

    /// Builds the rows for a tab: its note (and heading), or its query against the whole vault.
    /// `noteContent` is the note's markdown; it is only read for note tabs.
    public func build(
        preset: Preset,
        noteContent: String?,
        vault: VaultIndex,
        allowJavaScript: Bool
    ) -> (items: [TaskListItem], count: Int) {
        if preset.isDueTab {
            return TaskListBuilder.buildDueTab(vault: vault)
        }
        switch preset.kind {
        case .note:
            return build(
                content: noteContent ?? "",
                filePath: preset.file,
                vault: vault,
                onlyHeading: preset.heading.isEmpty ? nil : preset.heading,
                allowJavaScript: allowJavaScript
            )
        case .query:
            let engine = loadEngine()
            engine?.enableJavaScript = allowJavaScript
            return TaskListBuilder.build(query: preset.query, vault: vault, engine: engine, engineError: engineError)
        }
    }

    /// What a query tab's editor shows while typing: the plugin's error for an invalid query, or
    /// how many tasks it matches.
    public func check(query: String, vault: VaultIndex, allowJavaScript: Bool) -> QueryCheck {
        guard let engine = loadEngine() else {
            return .invalid("The Tasks query engine failed to load: \(engineError ?? "unknown error")")
        }
        engine.enableJavaScript = allowJavaScript
        do {
            let result = try engine.run(query: query, queryFilePath: TaskListBuilder.queryTabFilePath, vault: vault)
            if let error = result.error { return .invalid(error) }
            return .valid(taskCount: result.taskCount, explanation: result.explanation)
        } catch {
            return .invalid(String(describing: error))
        }
    }

    private func loadEngine() -> TasksPluginEngine? {
        if engine == nil, engineError == nil {
            do {
                engine = try TasksPluginEngine()
            } catch {
                engineError = String(describing: error)
            }
        }
        return engine
    }
}

/// The outcome of checking a query tab's query (see `TasksQueryRunner.check`).
public enum QueryCheck: Equatable, Sendable {
    case valid(taskCount: Int, explanation: String)
    case invalid(String)
}
