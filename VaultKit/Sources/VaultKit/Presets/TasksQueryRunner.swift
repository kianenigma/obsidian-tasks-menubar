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
