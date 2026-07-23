import AppIntents
import Foundation
import VaultKit

/// A markdown file inside a vault, used to give the widget's "File" parameter an autocompleting
/// picker instead of a free-text field. `id` is the vault-relative path (e.g. `Projects/Sidecar.md`).
struct VaultFileEntity: AppEntity, Identifiable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "File" }
    static var defaultQuery = VaultFileEntityQuery()

    var id: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(id)")
    }
}

/// Lists the `.md` files in the *currently selected* vault. The dependency on `ViewTasksIntent.$vault`
/// is what lets the options change as soon as the user picks a vault in the widget editor.
struct VaultFileEntityQuery: EntityStringQuery {
    @IntentParameterDependency<ViewTasksIntent>(\.$vault)
    var context

    private func relativePaths() async -> [String] {
        guard let vault = context?.vault,
              let link = VaultLinkStore().load().first(where: { $0.id == vault.id }) else { return [] }
        let files = (try? await VaultStore().listMarkdownFiles(in: link)) ?? []
        return files.map(\.relativePath)
    }

    func entities(for identifiers: [String]) async throws -> [VaultFileEntity] {
        identifiers.map(VaultFileEntity.init(id:))
    }

    func suggestedEntities() async throws -> [VaultFileEntity] {
        await relativePaths().map(VaultFileEntity.init(id:))
    }

    func entities(matching string: String) async throws -> [VaultFileEntity] {
        await relativePaths()
            .filter { $0.localizedCaseInsensitiveContains(string) }
            .map(VaultFileEntity.init(id:))
    }
}
