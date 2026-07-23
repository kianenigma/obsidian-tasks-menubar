import SwiftUI
import AppKit
import UniformTypeIdentifiers
import VaultKit

struct MenuBarPanel: View {
    @ObservedObject var model: MenuBarModel
    @State private var showingSettings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showingSettings {
                SettingsPane(model: model, showingSettings: $showingSettings)
            } else {
                if model.vaultPath.isEmpty {
                    simpleHeader
                } else {
                    tabBar
                }
                Divider()
                content
            }
            Divider()
            footer
        }
        .frame(width: model.windowSize.width, height: model.windowSize.height)
        .animation(.easeInOut(duration: 0.15), value: model.windowSize)
    }

    // MARK: - Header / tab bar

    private var simpleHeader: some View {
        HStack(spacing: 8) {
            Image(systemName: "checklist").foregroundStyle(.tint)
            Text("Obsidian Sidecar").font(.headline)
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
        NSWorkspace.shared.open(model.obsidianURL(forFile: path))
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if model.vaultPath.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "checklist")
                    .font(.largeTitle)
                    .foregroundStyle(.tint)
                Text("Welcome to Obsidian Sidecar").font(.headline)
                Text("Glance at your tasks from the menu bar. Start by choosing the folder with your notes — any folder works, Obsidian or not. You can fine-tune tabs anytime in Settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Choose Vault…") { NativePanel.chooseFolder { model.setVault($0) } }
                    .buttonStyle(.borderedProminent)
                Button("Open Settings") { showingSettings = true }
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

    private static let topAnchor = "sidecar.tasklist.top"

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
        case .unsupported(let lines):
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange).font(.caption)
                Text("Not applied: \(lines.joined(separator: " · "))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var footer: some View {
        HStack {
            Button { model.refresh() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
            Spacer()
            Button {
                showingSettings.toggle()
            } label: {
                Label(showingSettings ? "Done" : "Settings", systemImage: showingSettings ? "checkmark.circle" : "gearshape")
            }
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

/// Reliable native open/save panels for a menu-bar (accessory) app.
///
/// A `MenuBarExtra(.window)` popover resigns key the moment a panel appears, which dismisses the
/// popover and tears down the SwiftUI view. Driving pickers through a `.fileImporter` binding
/// therefore leaves the binding stuck (the picker "vanishes" and never re-presents), and a nested
/// `runModal()` fights the teardown. Instead: activate the app, present non-modally with `begin`,
/// and route the URL straight to a completion handler — no SwiftUI state to get stuck.
enum NativePanel {
    static func chooseFolder(completion: @escaping (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        present(panel, completion: completion)
    }

    static func openJSON(completion: @escaping (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        present(panel, completion: completion)
    }

    static func saveJSON(named name: String, completion: @escaping (URL) -> Void) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.allowedContentTypes = [.json]
        present(panel, completion: completion)
    }

    // NSOpenPanel is an NSSavePanel subclass, so this presents both. `begin` reports back on the
    // main queue, so touching the model/@State from the completion is safe.
    private static func present(_ panel: NSSavePanel, completion: @escaping (URL) -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        panel.level = .modalPanel
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            completion(url)
        }
    }
}

private struct TabPill: View {
    let title: String
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title.isEmpty ? "Untitled" : title)
                .font(.callout.weight(isActive ? .semibold : .regular))
                .lineLimit(1)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(
                    isActive ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.primary.opacity(0.08)),
                    in: Capsule()
                )
                .foregroundStyle(isActive ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }
}

private struct SettingsPane: View {
    @ObservedObject var model: MenuBarModel
    @Binding var showingSettings: Bool

    @State private var fileFilter = ""
    @State private var headingField = ""
    @State private var editingID: UUID?
    @State private var actionError: String?

    private var editingPreset: Preset? {
        model.presets.first { $0.id == (editingID ?? model.activePresetID) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header stays pinned so "Back to tasks" is always reachable, however many tabs exist.
            HStack {
                Button { showingSettings = false } label: {
                    Label("Back to tasks", systemImage: "chevron.backward")
                }
                .buttonStyle(.borderless)
                Spacer()
                Text("Settings").font(.headline).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)
            Divider()

            // The form scrolls; Vault + Tabs up top, Backup + Window size at the bottom.
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    group("Vault") {
                        HStack {
                            Text(model.vaultPath.isEmpty ? "None selected" : (model.vaultPath as NSString).lastPathComponent)
                                .font(.callout).lineLimit(1).truncationMode(.middle)
                                .foregroundStyle(model.vaultPath.isEmpty ? Color.secondary : Color.primary)
                            Spacer()
                            Button(model.vaultPath.isEmpty ? "Choose…" : "Change…") { chooseVault() }
                        }
                        DetectionBadges(validation: model.validation)
                        Label("Changing the vault erases all tabs and their settings.", systemImage: "exclamationmark.triangle")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }

                    tabsSection

                    Divider()

                    group("Backup") {
                        HStack {
                            Button { runExport() } label: { Label("Export tabs…", systemImage: "square.and.arrow.up") }
                            Button { runImport() } label: { Label("Import tabs…", systemImage: "square.and.arrow.down") }
                        }
                        if let actionError {
                            Text(actionError).font(.caption2).foregroundStyle(.red).lineLimit(2)
                        }
                    }

                    group("Window size") {
                        Picker("Window size", selection: Binding(
                            get: { model.windowSize },
                            set: { model.setWindowSize($0) }
                        )) {
                            ForEach(WindowSizePreset.allCases) { size in
                                Text(size.label).tag(size)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                }
                .padding(14)
            }
        }
        .onAppear {
            editingID = model.activePresetID
            headingField = editingPreset?.heading ?? ""
        }
    }

    private func chooseVault() {
        NativePanel.chooseFolder { url in
            model.setVault(url)
            selectForEditing(model.activePresetID)
        }
    }

    // MARK: - Tabs CRUD

    @ViewBuilder
    private var tabsSection: some View {
        group("Tabs") {
            // Fixed-height, scrollable box so 10+ tabs never push the rest of the form off-screen.
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(model.presets) { preset in
                        tabRow(preset)
                    }
                }
                .padding(4)
            }
            .frame(height: 124)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.1)))

            Button { model.addPreset(); selectForEditing(model.activePresetID) } label: {
                Label("Add Tab", systemImage: "plus")
            }
            .buttonStyle(.borderless)

            Divider().padding(.vertical, 2)
            presetEditor
        }
    }

    private func tabRow(_ preset: Preset) -> some View {
        let isEditing = preset.id == (editingID ?? model.activePresetID)
        return HStack(spacing: 6) {
            Image(systemName: isEditing ? "largecircle.fill.circle" : "circle")
                .font(.caption2)
                .foregroundStyle(isEditing ? Color.accentColor : Color.secondary)
            Text(preset.name.isEmpty ? "Untitled" : preset.name)
                .font(.callout).lineLimit(1).truncationMode(.tail)
            Spacer()
            Button { model.moveUp(preset.id) } label: { Image(systemName: "chevron.up") }
                .disabled(model.presets.first?.id == preset.id)
            Button { model.moveDown(preset.id) } label: { Image(systemName: "chevron.down") }
                .disabled(model.presets.last?.id == preset.id)
            Button { deletePreset(preset) } label: { Image(systemName: "trash") }
                .foregroundStyle(.red)
                .disabled(model.presets.count <= 1)
        }
        .buttonStyle(.borderless)
        .font(.caption)
        .padding(.vertical, 3)
        .padding(.horizontal, 6)
        .background(isEditing ? Color.accentColor.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onTapGesture { selectForEditing(preset.id) }
    }

    @ViewBuilder
    private var presetEditor: some View {
        if let preset = editingPreset {
            VStack(alignment: .leading, spacing: 8) {
                Text("EDITING · \(preset.name.isEmpty ? "Untitled" : preset.name)")
                    .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)

                TextField("Tab name", text: Binding(
                    get: { preset.name },
                    set: { model.renamePreset(preset.id, to: $0) }
                ))
                .textFieldStyle(.roundedBorder)

                TextField("Search files…", text: $fileFilter)
                    .textFieldStyle(.roundedBorder)
                ScrollView {
                    if fileFilter.isEmpty {
                        Text("Type to search files. Current: \(preset.file)")
                            .font(.caption).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(6)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(filteredFiles, id: \.self) { path in
                                Button {
                                    model.updatePreset(preset.id, file: path, heading: preset.heading)
                                } label: {
                                    HStack {
                                        Text(path).font(.caption).lineLimit(1).truncationMode(.middle)
                                        Spacer()
                                        if path == preset.file {
                                            Image(systemName: "checkmark").font(.caption2).foregroundStyle(.tint)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                    .padding(.vertical, 3)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(4)
                    }
                }
                .frame(height: 150)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.1)))

                HStack {
                    TextField("Heading (optional)", text: $headingField)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { model.updatePreset(preset.id, file: preset.file, heading: headingField.trimmingCharacters(in: .whitespaces)) }
                    Button("Apply") {
                        model.updatePreset(preset.id, file: preset.file, heading: headingField.trimmingCharacters(in: .whitespaces))
                    }
                }
            }
        }
    }

    private var filteredFiles: [String] {
        guard !fileFilter.isEmpty else { return [] }
        return Array(model.allFiles.filter { $0.localizedCaseInsensitiveContains(fileFilter) }.prefix(60))
    }

    private func selectForEditing(_ id: UUID) {
        editingID = id
        fileFilter = ""
        headingField = model.presets.first { $0.id == id }?.heading ?? ""
    }

    private func deletePreset(_ preset: Preset) {
        model.deletePreset(preset.id)
        selectForEditing(model.activePresetID)
    }

    // MARK: - Import / Export

    private func runExport() {
        actionError = nil
        NativePanel.saveJSON(named: "sidecar-tabs.json") { url in
            do {
                try model.exportData().write(to: url)
            } catch {
                actionError = "Export failed: \(error.localizedDescription)"
            }
        }
    }

    private func runImport() {
        actionError = nil
        NativePanel.openJSON { url in
            do {
                try model.importData(try Data(contentsOf: url))
                selectForEditing(model.activePresetID)
            } catch {
                actionError = "Import failed: not a valid tabs file."
            }
        }
    }

    @ViewBuilder
    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            content()
        }
    }
}

private struct DetectionBadges: View {
    let validation: VaultValidationResult?

    var body: some View {
        if let v = validation {
            HStack(spacing: 6) {
                if v.isVault {
                    badge("Obsidian vault", systemImage: "checkmark.seal.fill", color: .green)
                    switch v.tasksPlugin {
                    case .enabled:
                        badge("Tasks plugin", systemImage: "checkmark.seal.fill", color: .green)
                    case .installed:
                        badge("Tasks installed (off)", systemImage: "exclamationmark.triangle.fill", color: .orange)
                    case .absent:
                        badge("No Tasks plugin", systemImage: "circle", color: .secondary)
                    }
                } else {
                    badge("Plain markdown folder", systemImage: "folder", color: .secondary)
                }
            }
        }
    }

    private func badge(_ text: String, systemImage: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: systemImage)
            Text(text)
        }
        .font(.caption2)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .foregroundStyle(color)
        .background(color.opacity(0.15), in: Capsule())
    }
}

private struct TaskRow: View {
    let description: String
    let task: TaskItem
    let source: String?
    let onOpen: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 6) {
                Image(systemName: symbolName)
                    .foregroundStyle(.tint)
                    .font(.callout)
                Text(description)
                    .font(.body)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutPriority(1)
                if let priority = task.priority {
                    Text(priority.emoji).font(.caption).fixedSize()
                }
                if let due = task.dueDate {
                    Text(MenuBarDate.short(due))
                        .font(.caption)
                        .foregroundStyle(.blue)
                        .fixedSize()
                }
                Spacer(minLength: 6)
                trailingMetadata
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(hovering ? Color.primary.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Open \(source ?? "this file") in Obsidian")
    }

    @ViewBuilder
    private var trailingMetadata: some View {
        if let source {
            Text(source)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 150, alignment: .trailing)
        } else if !task.tags.isEmpty {
            Text(task.tags.map { "#\($0)" }.joined(separator: " "))
                .font(.caption)
                .foregroundStyle(.purple)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 150, alignment: .trailing)
        }
    }

    private var symbolName: String {
        task.statusSymbol == "/" ? "circle.lefthalf.filled" : "square"
    }
}

enum MenuBarDate {
    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "MMM d"
        return formatter
    }()

    static func short(_ date: Date) -> String { formatter.string(from: date) }
}
