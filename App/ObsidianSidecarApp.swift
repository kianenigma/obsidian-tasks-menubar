import SwiftUI
import VaultKit

@main
struct ObsidianSidecarApp: App {
    @StateObject private var vaults = VaultListModel()
    @StateObject private var router = AppRouter()

    init() {
        #if DEBUG
        SampleVaultSeeder.seedIfNeeded()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(vaults)
                .environmentObject(router)
                .onOpenURL { router.handle(url: $0) }
                .sheet(item: $router.pendingCompose) { request in
                    TaskComposerView(request: request)
                        .environmentObject(vaults)
                        .environmentObject(router)
                }
        }
    }
}

struct RootTabView: View {
    var body: some View {
        TabView {
            VaultListView()
                .tabItem { Label("Vaults", systemImage: "tray.full") }
            WidgetCatalogView()
                .tabItem { Label("Widgets", systemImage: "square.grid.2x2") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}
