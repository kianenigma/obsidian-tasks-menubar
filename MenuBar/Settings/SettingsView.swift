import SwiftUI
import KeyboardShortcuts
import VaultKit

/// The app's Settings window (⌘, or the gear in the panel). The menu-bar panel only shows tasks.
struct SettingsView: View {
    @ObservedObject var model: MenuBarModel
    @StateObject private var loginItem = LoginItem()

    var body: some View {
        TabView {
            GeneralSettings(model: model, loginItem: loginItem)
                .tabItem { Label("General", systemImage: "gearshape") }
            TabsSettings(model: model)
                .tabItem { Label("Tabs", systemImage: "rectangle.stack") }
        }
        .frame(width: 620, height: 500)
    }
}

// MARK: - General

struct GeneralSettings: View {
    @ObservedObject var model: MenuBarModel
    @ObservedObject var loginItem: LoginItem

    var body: some View {
        Form {
            Section("Vault") {
                LabeledContent("Folder") {
                    HStack {
                        Text(model.vaultPath.isEmpty ? "None selected" : model.vaultPath)
                            .lineLimit(1)
                            .truncationMode(.head)
                            .foregroundStyle(model.vaultPath.isEmpty ? Color.secondary : Color.primary)
                            .help(model.vaultPath)
                        Button(model.vaultPath.isEmpty ? "Choose…" : "Change…") {
                            NativePanel.chooseFolder { model.setVault($0) }
                        }
                    }
                }
                DetectionBadges(validation: model.validation)
                if model.isKnownToObsidian == false {
                    Label {
                        Text("Obsidian hasn't opened this folder as a vault, so clicking a task can't open its note there. In Obsidian, choose Open folder as vault and pick this folder (or the vault it's in).")
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                    }
                    .font(.caption)
                    .foregroundStyle(.orange)
                }
                if !model.vaultPath.isEmpty, !model.isWatching, !model.isScanning {
                    Text("macOS couldn't watch this folder for changes. Use Refresh in the panel (⌘R) to pick up edits.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Changing the vault replaces all tabs.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Startup") {
                Toggle("Launch at login", isOn: Binding(
                    get: { loginItem.isOn },
                    set: { loginItem.setEnabled($0) }
                ))
                if loginItem.needsApproval {
                    HStack {
                        Text("Waiting for your approval in System Settings → General → Login Items.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                        Button("Open Login Items") { loginItem.openSystemSettings() }
                            .controlSize(.small)
                    }
                }
                if let error = loginItem.lastError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
                if !loginItem.isInApplicationsFolder {
                    Text("Move the app to the Applications folder first: a login item points at this copy of the app and stops working if it moves.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Keyboard") {
                KeyboardShortcuts.Recorder("Show or hide the panel", name: .togglePanel)
                Text("Works from any app. Inside the panel: ↑ ↓ to move, ↩ to open, ⌘1–9 for tabs, ⌘F to filter, Esc to close.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Menu bar") {
                Toggle(isOn: Binding(
                    get: { model.showsDueCountInMenuBar },
                    set: { model.setShowsDueCountInMenuBar($0) }
                )) {
                    Text("Show overdue and due-today count")
                    Text("The number of open tasks anywhere in the vault that are due today or earlier, next to the menu-bar icon. Hidden when it's zero.")
                }
                Toggle(isOn: Binding(
                    get: { model.showsDueTab },
                    set: { model.setShowsDueTab($0) }
                )) {
                    Text("Show a tab with these tasks")
                    Text("An automatic “Overdue & today” tab in the panel lists the tasks behind the count.")
                }
                .disabled(!model.showsDueCountInMenuBar)
                Picker("Tab position", selection: Binding(
                    get: { model.dueTabPosition },
                    set: { model.setDueTabPosition($0) }
                )) {
                    ForEach(DueTabPosition.allCases) { position in
                        Text(position.label).tag(position)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(!model.showsDueCountInMenuBar || !model.showsDueTab)
            }

            Section("Window") {
                Picker("Panel size", selection: Binding(
                    get: { model.windowSize },
                    set: { model.setWindowSize($0) }
                )) {
                    ForEach(WindowSizePreset.allCases) { size in
                        Text(size.label).tag(size)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("Help") {
                LabeledContent {
                    Button("Show Welcome Guide…") { OnboardingWindow.show(model: model) }
                } label: {
                    Text("Welcome guide")
                    Text("How the app works: notes and queries as tabs, choosing the vault, and the extras.")
                }
            }

            Section("Updates") {
                Toggle(isOn: Binding(
                    get: { model.checksForUpdates },
                    set: { model.setChecksForUpdates($0) }
                )) {
                    Text("Check for new versions")
                    Text("Once a day, asks GitHub for the latest release and shows a note at the bottom of the panel when a newer one is out. This is the app's only network request; nothing about you or your vault is sent. It never downloads or installs anything.")
                }
                LabeledContent {
                    HStack {
                        if let update = model.availableUpdate {
                            Link("Download…", destination: update.url)
                        }
                        Button("Check Now") { model.checkForUpdates() }
                            .disabled(!model.checksForUpdates || model.isCheckingForUpdates)
                    }
                } label: {
                    Text("Version \(model.appVersion)")
                    updateStatus
                }
            }

            Section("Queries") {
                Toggle(isOn: Binding(
                    get: { model.allowJavaScriptQueries },
                    set: { model.setAllowJavaScriptQueries($0) }
                )) {
                    Text("Allow JavaScript in queries")
                    Text("Needed for \"filter by function\", \"sort by function\" and \"group by function\". These run JavaScript written in your notes, so only turn this on if you trust the vault. Same as the Tasks plugin's own setting; off by default, and switched off again when you change the vault.")
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { loginItem.refresh() }
    }

    /// The result of the last update check, under the app's version.
    @ViewBuilder
    private var updateStatus: some View {
        if model.isCheckingForUpdates {
            Text("Checking…")
        } else if let update = model.availableUpdate {
            Text("Version \(update.version?.description ?? update.tag) is out.")
        } else if !model.checksForUpdates {
            Text("Not checking for new versions.")
        } else if let error = model.updateCheckError {
            Text("Couldn't check: \(error)")
        } else if let checked = model.lastUpdateCheck {
            Text("Up to date. Checked \(checked.formatted(.relative(presentation: .named))).")
        } else {
            Text("Not checked yet.")
        }
    }
}
