import SwiftUI
import VaultKit

/// Settings → Tabs: the ordered tab list on the left, the selected tab's editor on the right, and
/// import/export underneath.
struct TabsSettings: View {
    @ObservedObject var model: MenuBarModel

    @State private var selection: UUID?
    @State private var actionError: String?

    private var selectedPreset: Preset? {
        model.presets.first { $0.id == selection }
            ?? model.presets.first { $0.id == model.activePresetID }
            ?? model.presets.first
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

            if model.tabs.contains(where: \.isDueTab) {
                Text("The “Overdue & today” tab is automatic. Change it in General → Menu bar.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }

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

/// Edits one tab: its name, and either the note it shows (plus an optional heading) or its query.
struct TabEditor: View {
    @ObservedObject var model: MenuBarModel
    let preset: Preset

    @State private var fileFilter = ""
    @State private var heading = ""
    @State private var query = ""
    @State private var check: QueryCheck?

    var body: some View {
        Form {
            TextField("Name", text: Binding(
                get: { preset.name },
                set: { model.renamePreset(preset.id, to: $0) }
            ))
            Picker("Shows", selection: Binding(
                get: { preset.kind },
                set: { model.setKind(preset.id, to: $0) }
            )) {
                Text("A note").tag(Preset.Kind.note)
                Text("A query").tag(Preset.Kind.query)
            }
            .pickerStyle(.segmented)

            switch preset.kind {
            case .note: noteFields
            case .query: queryFields
            }
        }
        .formStyle(.grouped)
        .onAppear {
            heading = preset.heading
            query = preset.query
        }
    }

    // MARK: - Note

    @ViewBuilder
    private var noteFields: some View {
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

    private var filteredFiles: [String] {
        Array(model.allFiles.filter { $0.localizedCaseInsensitiveContains(fileFilter) }.prefix(100))
    }

    private func applyHeading() {
        model.updatePreset(preset.id, file: preset.file, heading: heading.trimmingCharacters(in: .whitespaces))
    }

    // MARK: - Query

    @ViewBuilder
    private var queryFields: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tasks query, run against the whole vault. One instruction per line, as inside a ```tasks block.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $query)
                .font(.system(.body, design: .monospaced))
                .autocorrectionDisabled()
                .frame(minHeight: 120, maxHeight: 180)
                .scrollContentBackground(.hidden)
                .padding(4)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.15)))
            queryStatus
        }
        // Save as you type; the panel and the check below catch up after a short pause.
        .onChange(of: query) { model.updateQuery(preset.id, query: query) }
        .task(id: query) {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            check = await model.checkQuery(query)
        }
    }

    @ViewBuilder
    private var queryStatus: some View {
        switch check {
        case .none:
            Text(" ").font(.caption)
        case .valid(let count, _):
            Label("\(count) matching \(count == 1 ? "task" : "tasks")", systemImage: "checkmark.circle")
                .font(.caption)
                .foregroundStyle(.green)
        case .invalid(let message):
            Label {
                Text(message)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "xmark.octagon")
            }
            .font(.caption)
            .foregroundStyle(.red)
        }
    }
}
