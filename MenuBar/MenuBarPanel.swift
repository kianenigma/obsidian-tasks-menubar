import SwiftUI
import AppKit
import UniformTypeIdentifiers
import VaultKit

struct MenuBarPanel: View {
    @ObservedObject var model: MenuBarModel
    @State private var showingSettings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if showingSettings {
                SettingsPane(model: model, showingSettings: $showingSettings)
            } else {
                content
            }
            Divider()
            footer
        }
        .frame(width: 400, height: 560)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "checklist").foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(fileTitle).font(.headline).lineLimit(1)
                if !model.heading.isEmpty {
                    Text("# \(model.heading)").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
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
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var fileTitle: String {
        (model.selectedFile as NSString).lastPathComponent
    }

    private func openInObsidian(_ path: String) {
        NSWorkspace.shared.open(model.obsidianURL(forFile: path))
    }

    @ViewBuilder
    private var content: some View {
        if model.vaultPath.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "folder.badge.questionmark")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("Choose your vault").font(.headline)
                Text("Pick the folder with your notes. Any folder works — Obsidian or not.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Choose Folder…") { showingSettings = true }
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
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
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(model.renderItems.enumerated()), id: \.offset) { _, item in
                        row(for: item)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private func row(for item: MenuBarModel.RenderItem) -> some View {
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

private struct SettingsPane: View {
    @ObservedObject var model: MenuBarModel
    @Binding var showingSettings: Bool

    @State private var fileFilter = ""
    @State private var headingField = ""
    @State private var importingVault = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button {
                    showingSettings = false
                } label: {
                    Label("Back to tasks", systemImage: "chevron.backward")
                }
                .buttonStyle(.borderless)
                Spacer()
                Text("Settings").font(.headline).foregroundStyle(.secondary)
            }
            Divider()

            group("Vault") {
                HStack {
                    Text(model.vaultPath.isEmpty ? "None selected" : (model.vaultPath as NSString).lastPathComponent)
                        .font(.callout).lineLimit(1).truncationMode(.middle)
                        .foregroundStyle(model.vaultPath.isEmpty ? Color.secondary : Color.primary)
                    Spacer()
                    Button(model.vaultPath.isEmpty ? "Choose…" : "Change…") { importingVault = true }
                }
                DetectionBadges(validation: model.validation)
            }

            group("File") {
                TextField("Search files…", text: $fileFilter)
                    .textFieldStyle(.roundedBorder)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(filteredFiles, id: \.self) { path in
                            Button {
                                model.selectFile(path)
                                showingSettings = false
                            } label: {
                                HStack {
                                    Text(path).font(.caption).lineLimit(1).truncationMode(.middle)
                                    Spacer()
                                    if path == model.selectedFile {
                                        Image(systemName: "checkmark").font(.caption2).foregroundStyle(.tint)
                                    }
                                }
                                .contentShape(Rectangle())
                                .padding(.vertical, 3)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 220)
            }

            group("Heading (optional)") {
                HStack {
                    TextField("e.g. ASAP Not Done", text: $headingField)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { model.applyHeading(headingField) }
                    Button("Apply") { model.applyHeading(headingField) }
                }
            }

            Spacer()
        }
        .padding(14)
        .onAppear { headingField = model.heading }
        .fileImporter(isPresented: $importingVault, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { model.setVault(url) }
        }
    }

    private var filteredFiles: [String] {
        let matches = fileFilter.isEmpty
            ? model.allFiles
            : model.allFiles.filter { $0.localizedCaseInsensitiveContains(fileFilter) }
        return Array(matches.prefix(60))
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
