import SwiftUI
import VaultKit

struct SettingsView: View {
    @EnvironmentObject var vaults: VaultListModel
    @State private var lastAction: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Sample vault (DEBUG)") {
                    #if DEBUG
                    Button("Reseed sample vault") {
                        SampleVaultSeeder.forceReseed()
                        vaults.reload()
                        lastAction = "Sample vault reseeded and linked."
                    }
                    if let lastAction {
                        Text(lastAction).font(.caption).foregroundStyle(.secondary)
                    }
                    #else
                    Text("Available in DEBUG builds only.").foregroundStyle(.secondary)
                    #endif
                }
                Section("About") {
                    LabeledContent("Bundle", value: Bundle.main.bundleIdentifier ?? "—")
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
                }
            }
            .navigationTitle("Settings")
        }
    }
}
