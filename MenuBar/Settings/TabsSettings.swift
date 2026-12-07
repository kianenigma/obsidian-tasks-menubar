import SwiftUI
import VaultKit

/// Settings → Tabs: the ordered tab list on the left, the selected tab's editor on the right, and
/// import/export underneath.
struct TabsSettings: View {
    @ObservedObject var model: MenuBarModel

    @State private var selection: UUID?
    @State private var actionError: String?

    private var selectedPreset: Preset? {
        model.presets.first { $0.id == selection } ?? model.presets.first { $0.id == model.activePresetID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 16) {
                tabList
                    .frame(width: 190)
                Group {
                    if let preset = selectedPreset {
                        TabEditor(model: model, preset: preset)
                            .id(preset.id)
                    } else {
                        Text("Select a tab").foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            Divider()
            HStack {
                Button { runImport() } label: { Label("Import Tabs…", systemImage: "square.and.arrow.down") }
                Button { runExport() } label: { Label("Export Tabs…", systemImage: "square.and.arrow.up") }
                if let actionError {
                    Text(actionError).font(.caption).foregroundStyle(.red).lineLimit(2)
                }
                Spacer()
            }
        }
        .padding(20)
        .onAppear { selection = selection ?? model.activePresetID }
    }

    private var tabList: some View {
        VStack(alignment: .leading, spacing: 0) {
            List(selection: $selection) {
                ForEach(model.presets) { preset in
                    Text(preset.name.isEmpty ? "Untitled" : preset.name)
                        .lineLimit(1)
                        .tag(preset.id)
                }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: false))

            HStack(spacing: 0) {
                listButton("plus", help: "Add a tab") {
                    selection = model.addPreset().id
                }
                listButton("minus", help: "Delete the selected tab") {
                    guard let id = selectedPreset?.id else { return }
                    model.deletePreset(id)
                    selection = model.activePresetID
                }
                .disabled(model.presets.count <= 1)
                Divider().frame(height: 16).padding(.horizontal, 4)
                listButton("chevron.up", help: "Move up") {
                    if let id = selectedPreset?.id { model.moveUp(id) }
                }
                .disabled(selectedPreset?.id == model.presets.first?.id)
                listButton("chevron.down", help: "Move down") {
                    if let id = selectedPreset?.id { model.moveDown(id) }
                }
                .disabled(selectedPreset?.id == model.presets.last?.id)
                Spacer()
            }
            .padding(.top, 6)
        }
    }

    private func listButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: 22, height: 18)
        }
        .buttonStyle(.borderless)
        .help(help)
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
                selection = model.activePresetID
            } catch {
                actionError = "Import failed: not a valid tabs file."
            }
        }
    }
}

/// Edits one tab: its name, the note it shows, and an optional heading in that note.
struct TabEditor: View {
    @ObservedObject var model: MenuBarModel
    let preset: Preset

    @State private var fileFilter = ""
    @State private var heading = ""

    var body: some View {
        Form {
            TextField("Name", text: Binding(
                get: { preset.name },
                set: { model.renamePreset(preset.id, to: $0) }
            ))

            LabeledContent("Note") {
                Text(preset.file.isEmpty ? "None" : preset.file)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(model.allFiles.contains(preset.file) ? Color.primary : Color.orange)
                    .help(model.allFiles.contains(preset.file) ? preset.file : "\(preset.file) isn't in the vault")
            }
            TextField("Find note", text: $fileFilter, prompt: Text("Type to search the vault"))
            if !fileFilter.isEmpty {
                List(filteredFiles, id: \.self) { path in
                    Button {
                        model.updatePreset(preset.id, file: path, heading: preset.heading)
                        fileFilter = ""
                    } label: {
                        HStack {
                            Text(path).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            if path == preset.file {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .frame(height: 150)
            }

            TextField("Heading", text: $heading, prompt: Text("Optional: only this section"))
                .onSubmit(applyHeading)
            HStack {
                Spacer()
                Button("Apply Heading", action: applyHeading)
                    .disabled(heading.trimmingCharacters(in: .whitespaces) == preset.heading)
            }
        }
        .formStyle(.grouped)
        .onAppear { heading = preset.heading }
    }

    private var filteredFiles: [String] {
        Array(model.allFiles.filter { $0.localizedCaseInsensitiveContains(fileFilter) }.prefix(100))
    }

    private func applyHeading() {
        model.updatePreset(preset.id, file: preset.file, heading: heading.trimmingCharacters(in: .whitespaces))
    }
}
