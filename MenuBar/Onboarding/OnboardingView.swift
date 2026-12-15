import SwiftUI
import KeyboardShortcuts
import VaultKit

/// The welcome guide: what the app is for, how notes become tabs, choosing the vault, adding a
/// note as a tab, and the handy extras. Every step can be skipped; nothing here is needed to use
/// the app, and all of it can be changed later in Settings.
///
/// New features that change how the app is used get a mention here (see AGENTS.md).
struct OnboardingView: View {
    @ObservedObject var model: MenuBarModel
    /// Closes the guide. `true` when the task panel should open afterwards.
    let finish: (_ openPanel: Bool) -> Void

    @State private var step = Step.welcome

    enum Step: Int, CaseIterable {
        case welcome, howItWorks, vault, firstTab, extras
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case .welcome: WelcomeStep()
                case .howItWorks: HowItWorksStep()
                case .vault: VaultStep(model: model)
                case .firstTab: FirstTabStep(model: model)
                case .extras: ExtrasStep(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.horizontal, 40)
            .padding(.top, 36)
            .id(step)
            .transition(.opacity)

            Divider()
            navigation
        }
        .frame(width: 640, height: 520)
    }

    private var navigation: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.self) { s in
                    Circle()
                        .fill(s == step ? Color.accentColor : Color.secondary.opacity(0.35))
                        .frame(width: 7, height: 7)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
            Spacer()
            if step == .welcome {
                Button("Skip") { finish(false) }
                    .keyboardShortcut(.cancelAction)
            } else {
                Button("Back") { go(-1) }
            }
            if step == .extras {
                Button(model.vaultPath.isEmpty ? "Done" : "Show My Tasks") { finish(!model.vaultPath.isEmpty) }
                    .keyboardShortcut(.defaultAction)
            } else {
                Button(continueTitle) { go(1) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .controlSize(.large)
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var continueTitle: String {
        switch step {
        case .vault where model.vaultPath.isEmpty: "Skip for Now"
        default: "Continue"
        }
    }

    private func go(_ offset: Int) {
        guard let next = Step(rawValue: step.rawValue + offset) else { return }
        withAnimation(.easeInOut(duration: 0.15)) { step = next }
    }
}

// MARK: - Shared pieces

private struct StepHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.title.bold())
            Text(subtitle)
                .font(.title3)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Point: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - 1. Welcome

private struct WelcomeStep: View {
    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 96, height: 96)
                Text("Welcome to Obsidian Tasks Menubar").font(.largeTitle.bold())
                Text("See what's on your plate without opening Obsidian.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 16) {
                Point(
                    symbol: "checklist",
                    title: "Your tasks, one click away",
                    text: "The app lives in the menu bar. Click its checklist icon, or press ⌃⌥⌘T in any app, to see your tasks."
                )
                Point(
                    symbol: "doc.text",
                    title: "Straight from your notes",
                    text: "It reads the notes in your vault and understands the Tasks plugin: due dates, priorities, recurrence, tags and ```tasks queries."
                )
                Point(
                    symbol: "lock",
                    title: "Read-only and private",
                    text: "It never changes your notes, and nothing from them leaves your Mac."
                )
            }
            .frame(maxWidth: 480)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 2. How it works

private struct HowItWorksStep: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(
                title: "Your notes become tabs",
                subtitle: "The panel has a tab for each view of your tasks. A tab shows one of two things:"
            )
            HStack(alignment: .center, spacing: 14) {
                VStack(spacing: 10) {
                    NoteCard(name: "Inbox.md", lines: [
                        ("# This week", .heading),
                        ("- [ ] Call Sam 📅 2026-12-08", .task),
                        ("- [ ] Send the invoice ⏫", .task),
                    ])
                    NoteCard(name: "Dashboard.md", lines: [
                        ("```tasks", .code),
                        ("not done", .code),
                        ("due before tomorrow", .code),
                        ("```", .code),
                    ])
                }
                .frame(width: 250)
                Image(systemName: "arrow.right")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                PanelSketch()
            }
            VStack(alignment: .leading, spacing: 12) {
                Point(
                    symbol: "doc.text",
                    title: "A note",
                    text: "Its tasks, as written, and the results of its ```tasks query blocks, like a dashboard. Pick a heading to show only that section."
                )
                Point(
                    symbol: "magnifyingglass",
                    title: "A query",
                    text: "A Tasks query run over the whole vault, no note needed. You start with three: Today, Overdue and Next 7 days."
                )
            }
        }
    }
}

private struct NoteCard: View {
    enum Style { case heading, task, code }
    let name: String
    let lines: [(String, Style)]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(name, systemImage: "doc.text")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line.0)
                    .font(.system(size: 11, weight: line.1 == .heading ? .bold : .regular, design: .monospaced))
                    .foregroundStyle(line.1 == .code ? Color.purple : Color.primary)
                    .lineLimit(1)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.12)))
    }
}

/// A small drawing of the task panel, for the explanation.
private struct PanelSketch: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                TabPill(title: "Inbox", isActive: true) {}
                TabPill(title: "Dashboard", isActive: false) {}
                TabPill(title: "Today", isActive: false) {}
            }
            .allowsHitTesting(false)
            .padding(8)
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("This week").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                row("Call Sam", detail: "Tomorrow")
                row("Send the invoice", detail: "⏫")
            }
            .padding(10)
            Spacer(minLength: 0)
        }
        .frame(width: 250, height: 150)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.12)))
        .accessibilityElement()
        .accessibilityLabel("The task panel, with tabs Inbox, Dashboard and Today")
    }

    private func row(_ text: String, detail: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "circle").font(.caption).foregroundStyle(.secondary)
            Text(text).font(.caption)
            Spacer()
            Text(detail).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

// MARK: - 3. Vault

private struct VaultStep: View {
    @ObservedObject var model: MenuBarModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(
                title: "Where are your notes?",
                subtitle: "Choose your Obsidian vault: the folder Obsidian opens. Any folder of markdown notes works too."
            )
            HStack(spacing: 12) {
                Image(systemName: model.vaultPath.isEmpty ? "folder.badge.questionmark" : "folder.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 4) {
                    if model.vaultPath.isEmpty {
                        Text("No vault chosen yet").font(.headline)
                    } else {
                        Text(model.vaultName).font(.headline)
                        Text(model.vaultPath)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.head)
                    }
                    DetectionBadges(validation: model.validation)
                }
                Spacer()
                Button(model.vaultPath.isEmpty ? "Choose Vault…" : "Change…") {
                    NativePanel.chooseFolder { model.setVault($0) }
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
            }
            .padding(16)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))

            if !model.vaultPath.isEmpty {
                if model.isScanning, model.lastRefresh == nil {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Reading your notes…").foregroundStyle(.secondary)
                    }
                } else {
                    Label(
                        "Found \(model.allFiles.count) \(model.allFiles.count == 1 ? "note" : "notes") and \(model.openTaskCount) open \(model.openTaskCount == 1 ? "task" : "tasks").",
                        systemImage: "checkmark.circle.fill"
                    )
                    .foregroundStyle(.green)
                }
                if model.isKnownToObsidian == false {
                    Label {
                        Text("Obsidian hasn't opened this folder as a vault, so clicking a task can't open its note there. In Obsidian, choose Open folder as vault and pick this folder (or the vault it's in).")
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                    }
                    .foregroundStyle(.orange)
                }
            }

            Spacer()
            Text("If your vault is in iCloud Drive, macOS may ask once whether the app can read it. Allow it. Changing the vault later (in Settings) starts its tabs over.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 16)
    }
}

// MARK: - 4. First tab

private struct FirstTabStep: View {
    @ObservedObject var model: MenuBarModel

    @State private var file: String?
    @State private var search = ""
    @State private var heading = ""
    @State private var headings: [String] = []
    /// The name of the tab added last, for the confirmation.
    @State private var added: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            StepHeader(
                title: "Add a note as a tab",
                subtitle: "Got a dashboard or a to-do note? Add it, or just a heading of it. Optional: the Today, Overdue and Next 7 days tabs are already there."
            )
            if model.vaultPath.isEmpty {
                Label("Choose a vault first (the previous step) to add its notes.", systemImage: "folder.badge.questionmark")
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                HStack(alignment: .top, spacing: 16) {
                    notePicker.frame(width: 300)
                    sectionPicker
                }
                tabs
            }
        }
        .padding(.bottom, 16)
    }

    private var notePicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Search notes", text: $search, prompt: Text("Search all notes"))
                .textFieldStyle(.roundedBorder)
            List(selection: Binding(get: { file }, set: { choose($0) })) {
                if search.isEmpty {
                    let suggestions = model.suggestedNotes()
                    if !suggestions.isEmpty {
                        Section("Suggested") {
                            ForEach(suggestions, id: \.path) { suggestion in
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(suggestion.path).lineLimit(1).truncationMode(.middle)
                                    Text(describe(suggestion)).font(.caption).foregroundStyle(.secondary)
                                }
                                .tag(Optional(suggestion.path))
                            }
                        }
                    } else {
                        Text("No notes with tasks yet. Search for one above.").foregroundStyle(.secondary)
                    }
                } else {
                    ForEach(matches, id: \.self) { path in
                        Text(path).lineLimit(1).truncationMode(.middle).tag(Optional(path))
                    }
                }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: false))
            .frame(height: 190)
        }
    }

    private var sectionPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let file {
                Text(Preset.defaultName(file: file, heading: "")).font(.headline).lineLimit(1)
                Picker("Show", selection: $heading) {
                    Text("The whole note").tag("")
                    if !headings.isEmpty {
                        Divider()
                        ForEach(headings, id: \.self) { Text($0).tag($0) }
                    }
                }
                .labelsHidden()
                Text(headings.isEmpty ? "This note has no headings." : "Or only the part under one heading.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button {
                    added = model.addNoteTab(file: file, heading: heading).name
                    self.file = nil
                } label: {
                    Label("Add Tab", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            } else if let added {
                Label("Added “\(added)”. The panel opens on it.", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Pick another note to add more.").foregroundStyle(.secondary)
            } else {
                Text("Pick a note on the left.").foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var tabs: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Your tabs").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(model.presets) { preset in
                        TabPill(title: preset.name, isActive: preset.id == model.activePresetID) {}
                    }
                }
                .allowsHitTesting(false)
            }
            Text("Rename, reorder or remove tabs, or write your own queries, in Settings → Tabs.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var matches: [String] {
        Array(model.allFiles.filter { $0.localizedCaseInsensitiveContains(search) }.prefix(100))
    }

    private func choose(_ path: String?) {
        file = path
        heading = ""
        headings = path.map { model.headings(inNote: $0) } ?? []
    }

    private func describe(_ suggestion: NoteSuggestion) -> String {
        let tasks = suggestion.openTasks == 1 ? "1 open task" : "\(suggestion.openTasks) open tasks"
        switch (suggestion.hasQueries, suggestion.openTasks) {
        case (true, 0): return "Has tasks queries"
        case (true, _): return "Has tasks queries · \(tasks)"
        default: return tasks
        }
    }
}

// MARK: - 5. Extras

private struct ExtrasStep: View {
    @ObservedObject var model: MenuBarModel
    @StateObject private var loginItem = LoginItem()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            StepHeader(
                title: "A few handy things",
                subtitle: "All optional. You can change them, and your tabs, in Settings at any time."
            )
            Form {
                Section {
                    KeyboardShortcuts.Recorder("Show or hide the panel from any app", name: .togglePanel)
                    Text("In the panel: ↑ ↓ to move, ↩ to open in Obsidian, ⌘1–9 for tabs, ⌘F to filter. Right-click a task to copy it or show its note in Finder.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Section {
                    Toggle("Launch at login", isOn: Binding(
                        get: { loginItem.isOn },
                        set: { loginItem.setEnabled($0) }
                    ))
                    Toggle(isOn: Binding(
                        get: { model.showsDueCountInMenuBar },
                        set: { model.setShowsDueCountInMenuBar($0) }
                    )) {
                        Text("Show the overdue and due-today count in the menu bar")
                        Text("Adds an “Overdue & today” tab listing those tasks. Choose where it goes in Settings.")
                    }
                    Toggle(isOn: Binding(
                        get: { model.checksForUpdates },
                        set: { model.setChecksForUpdates($0) }
                    )) {
                        Text("Tell me when a new version is out")
                        Text("Asks GitHub once a day: the app's only network request. Nothing about you or your vault is sent.")
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .padding(.horizontal, -20)

            Text("Settings: ⌘, or the gear in the panel. To see this guide again: Settings → General → Show Welcome Guide.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 12)
        .onAppear { loginItem.refresh() }
    }
}
