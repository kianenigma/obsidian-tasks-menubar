import SwiftUI
import UniformTypeIdentifiers
import VaultKit

struct VaultListView: View {
    @EnvironmentObject var vaults: VaultListModel
    @Environment(\.openURL) private var openURL
    @State private var pickerPresented = false

    var body: some View {
        NavigationStack {
            List {
                if vaults.links.isEmpty {
                    ContentUnavailableView(
                        "No vaults linked",
                        systemImage: "tray",
                        description: Text("Tap + to choose your vault folder. iOS will ask you to pick it via the Files app.")
                    )
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(vaults.links) { link in
                        VaultRow(link: link)
                            .contentShape(Rectangle())
                            .onTapGesture { open(link) }
                            .swipeActions(edge: .leading) {
                                Button { open(link) } label: { Label("Obsidian", systemImage: "arrow.up.forward.app") }
                                    .tint(.purple)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { vaults.unlink(link) } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .contextMenu {
                                Button { open(link) } label: { Label("Open in Obsidian", systemImage: "arrow.up.forward.app") }
                                Button(role: .destructive) { vaults.unlink(link) } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                }

                if let err = vaults.lastError {
                    Section { Text(err).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Vaults")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { pickerPresented = true } label: { Label("Link vault", systemImage: "plus") }
                }
            }
            .fileImporter(
                isPresented: $pickerPresented,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first { vaults.link(folderURL: url) }
                case .failure(let err):
                    vaults.lastError = err.localizedDescription
                }
            }
        }
    }

    private func open(_ link: VaultLink) {
        openURL(ObsidianURL.openVault(named: link.displayName))
    }
}

private struct VaultRow: View {
    let link: VaultLink

    var body: some View {
        HStack {
            Image(systemName: "folder.fill").foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(link.displayName).font(.headline)
                if link.hasTasksPlugin {
                    Label("Tasks plugin enabled", systemImage: "checkmark.seal.fill")
                        .font(.caption).foregroundStyle(.green)
                } else {
                    Label("Tasks plugin not enabled", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Image(systemName: "arrow.up.forward.app").foregroundStyle(.tertiary)
        }
    }
}
