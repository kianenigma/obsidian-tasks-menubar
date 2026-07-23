import Foundation
import VaultKit

/// DEBUG-only helper: copies the bundled `SampleVault` resource into the app's documents
/// directory on first launch, then creates a `VaultLink` pointing at it. This lets the
/// simulator start with a usable vault so the widgets and composer can be exercised
/// without needing the user to pick a folder via Files.app.
enum SampleVaultSeeder {
    private static let didSeedKey = "io.parity.obsidian-sidecar.sampleVaultSeeded.v1"
    private static let seededVaultIDKey = "io.parity.obsidian-sidecar.seededVaultID.v1"
    private static let folderName = "SampleVault"

    static func seedIfNeeded() {
        let defaults = UserDefaults(suiteName: VaultLinkStore.appGroup) ?? .standard
        guard !defaults.bool(forKey: didSeedKey) else { return }
        seed()
        defaults.set(true, forKey: didSeedKey)
    }

    static func forceReseed() {
        let defaults = UserDefaults(suiteName: VaultLinkStore.appGroup) ?? .standard
        // Remove any existing seeded vault link.
        if let idStr = defaults.string(forKey: seededVaultIDKey), let id = UUID(uuidString: idStr) {
            VaultLinkStore().remove(id: id)
        }
        // Remove the on-disk copy.
        if let dest = destinationURL() {
            try? FileManager.default.removeItem(at: dest)
        }
        seed()
        defaults.set(true, forKey: didSeedKey)
    }

    private static func seed() {
        guard let source = bundledSampleVaultURL(),
              let dest = destinationURL() else { return }
        do {
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: source, to: dest)
        } catch {
            NSLog("SampleVaultSeeder: copy failed — \(error)")
            return
        }

        let result = VaultValidator.validate(folder: dest)
        guard result.isVault else { return }

        do {
            let bookmark = try dest.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            let link = VaultLink(
                displayName: "Sample vault",
                bookmark: bookmark,
                hasTasksPlugin: result.hasTasksPlugin
            )
            VaultLinkStore().upsert(link)
            let defaults = UserDefaults(suiteName: VaultLinkStore.appGroup) ?? .standard
            defaults.set(link.id.uuidString, forKey: seededVaultIDKey)
        } catch {
            NSLog("SampleVaultSeeder: bookmark failed — \(error)")
        }
    }

    private static func bundledSampleVaultURL() -> URL? {
        Bundle.main.url(forResource: folderName, withExtension: nil)
    }

    private static func destinationURL() -> URL? {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        return docs.appendingPathComponent(folderName, isDirectory: true)
    }
}
