import AppIntents
import Foundation
import VaultKit

struct VaultEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Vault" }
    static var defaultQuery = VaultEntityQuery()

    var id: UUID
    var name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

struct VaultEntityQuery: EntityQuery {
    func entities(for identifiers: [VaultEntity.ID]) async throws -> [VaultEntity] {
        VaultLinkStore().load()
            .filter { identifiers.contains($0.id) }
            .map { VaultEntity(id: $0.id, name: $0.displayName) }
    }

    func suggestedEntities() async throws -> [VaultEntity] {
        VaultLinkStore().load().map { VaultEntity(id: $0.id, name: $0.displayName) }
    }

    func defaultResult() async -> VaultEntity? {
        try? await suggestedEntities().first
    }
}
