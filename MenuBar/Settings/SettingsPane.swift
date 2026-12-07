import SwiftUI
import VaultKit

struct SettingsPane: View {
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

                    group("Queries") {
                        Toggle(isOn: Binding(
                            get: { model.allowJavaScriptQueries },
                            set: { model.setAllowJavaScriptQueries($0) }
                        )) {
                            Text("Allow JavaScript in queries").font(.callout)
                        }
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        Text("Needed for \"filter by function\", \"sort by function\" and \"group by function\". These run JavaScript written in your notes, so only turn this on if you trust the vault. Same as the Tasks plugin's own setting; off by default.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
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

                TextField("Search files… · current: \(preset.file)", text: $fileFilter)
                    .textFieldStyle(.roundedBorder)
                // The results box only exists while searching, so it consumes no height when empty.
                if !fileFilter.isEmpty {
                    ScrollView {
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
                    .frame(height: 150)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.1)))
                }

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
        NativePanel.saveJSON(named: "obsidian-tasks-menubar-tabs.json") { url in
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
