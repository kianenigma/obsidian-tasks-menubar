import SwiftUI
import AppKit
import VaultKit

struct MenuBarPanel: View {
    @ObservedObject var model: MenuBarModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.vaultPath.isEmpty {
                simpleHeader
            } else {
                tabBar
            }
            Divider()
            content
            Divider()
            footer
        }
        .frame(width: model.windowSize.width, height: model.windowSize.height)
        .onAppear { model.panelVisibilityChanged(isOpen: true) }
        .onDisappear { model.panelVisibilityChanged(isOpen: false) }
        .animation(.easeInOut(duration: 0.15), value: model.windowSize)
    }

    // MARK: - Header / tab bar

    private var simpleHeader: some View {
        HStack(spacing: 8) {
            Image(systemName: "checklist").foregroundStyle(.tint)
            Text("Obsidian Tasks Menubar").font(.headline)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    /// A sleek row of pill tabs (one per preset), with the task count / scan spinner pinned right.
    private var tabBar: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(model.presets) { preset in
                        TabPill(
                            title: preset.name,
                            isActive: preset.id == model.activePresetID
                        ) {
                            model.selectPreset(preset.id)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            trailingStatus
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var trailingStatus: some View {
        if let v = model.validation, v.isVault {
            Image(systemName: "checkmark.seal.fill")
                .font(.caption)
                .foregroundStyle(v.tasksPlugin == .enabled ? Color.green : Color.secondary)
                .help(v.tasksPlugin == .enabled ? "Obsidian vault · Tasks plugin enabled" : "Obsidian vault")
        }
        if model.isScanning {
            ProgressView().controlSize(.small)
        } else {
            Text("\(model.taskCount)").font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
        }
    }

    private func openInObsidian(_ path: String) {
        if let url = model.obsidianURL(forFile: path) {
            NSWorkspace.shared.open(url)
        } else {
            NotInObsidianAlert.show(vaultPath: model.vaultPath, note: path)
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if model.vaultPath.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "checklist")
                    .font(.largeTitle)
                    .foregroundStyle(.tint)
                Text("Welcome to Obsidian Tasks Menubar").font(.headline)
                Text("Glance at your tasks from the menu bar. Start by choosing the folder with your notes — any folder works, Obsidian or not. You can fine-tune tabs anytime in Settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Choose Vault…") { NativePanel.chooseFolder { model.setVault($0) } }
                    .buttonStyle(.borderedProminent)
                Button("Open Settings") { SettingsWindow.open(openSettings) }
                    .buttonStyle(.borderless)
                    .font(.caption)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(24)
        } else if let status = model.status {
            VStack(spacing: 8) {
                if model.isScanning { ProgressView() }
                Text(status)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
        } else {
            // ScrollViewReader + a top anchor so every open and every tab switch starts at the top.
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        Color.clear.frame(height: 0).id(Self.topAnchor)
                        ForEach(Array(model.renderItems.enumerated()), id: \.offset) { _, item in
                            row(for: item)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onAppear { proxy.scrollTo(Self.topAnchor, anchor: .top) }
                .onChange(of: model.activePresetID) { proxy.scrollTo(Self.topAnchor, anchor: .top) }
            }
        }
    }

    private static let topAnchor = "menubar.tasklist.top"

    @ViewBuilder
    private func row(for item: TaskListItem) -> some View {
        switch item {
        case .heading(let text, let level):
            Text(text)
                .font(level <= 1 ? .title3.bold() : .headline)
                .padding(.top, 4)
        case .literalTask(let task, let path):
            TaskRow(description: task.description, task: task, source: nil) {
                openInObsidian(path)
            }
        case .group(let name, let tasks):
            VStack(alignment: .leading, spacing: 6) {
                if !name.isEmpty {
                    Text(name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 2)
                }
                ForEach(tasks) { indexed in
                    TaskRow(description: indexed.task.description, task: indexed.task, source: indexed.filename) {
                        openInObsidian(indexed.path)
                    }
                }
            }
        case .emptyBlock:
            Text("No matching tasks")
                .font(.caption)
                .foregroundStyle(.tertiary)
        case .queryError(let message):
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "xmark.octagon").foregroundStyle(.red).font(.caption)
                VStack(alignment: .leading, spacing: 4) {
                    Text(message)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    // The plugin's message says JavaScript is disabled but not where this app's switch is.
                    if !model.allowJavaScriptQueries, message.contains("JavaScript is now disabled") {
                        Text("To run it here, turn on Settings → Queries → Allow JavaScript in queries.")
                            .font(.caption2.weight(.medium))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var footer: some View {
        HStack {
            Button { model.refresh() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
            Spacer()
            Button {
                SettingsWindow.open(openSettings)
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .keyboardShortcut(",", modifiers: .command)
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}
