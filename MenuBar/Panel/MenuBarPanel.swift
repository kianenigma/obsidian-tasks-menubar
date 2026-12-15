import SwiftUI
import AppKit
import VaultKit

struct MenuBarPanel: View {
    @ObservedObject var model: MenuBarModel
    @StateObject private var keyboard: PanelKeyboard
    @Environment(\.openSettings) private var openSettings
    @State private var tabStripFrame: CGRect = .zero
    @State private var tabViewportWidth: CGFloat = 0
    @FocusState private var filterFocused: Bool

    init(model: MenuBarModel) {
        self.model = model
        _keyboard = StateObject(wrappedValue: PanelKeyboard(model: model))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.vaultPath.isEmpty {
                simpleHeader
            } else {
                tabBar
            }
            if keyboard.showsFilter, !model.vaultPath.isEmpty {
                filterField
            }
            Divider()
            content
            Divider()
            if let update = model.availableUpdate {
                updateNotice(update)
                Divider()
            }
            footer
        }
        .frame(width: model.windowSize.width, height: model.windowSize.height)
        .onAppear {
            model.panelVisibilityChanged(isOpen: true)
            keyboard.openSettings = { SettingsWindow.open(openSettings) }
            keyboard.panelOpened()
        }
        .onDisappear {
            model.panelVisibilityChanged(isOpen: false)
            keyboard.panelClosed()
        }
        .onChange(of: model.activePresetID) { keyboard.tabChanged() }
        .onChange(of: keyboard.focusFilterRequest) {
            // The field appears in the same update; focus it on the next pass.
            DispatchQueue.main.async { filterFocused = true }
        }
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

    /// A row of pill tabs (one per preset), with the task count / scan spinner pinned right. When
    /// the tabs don't fit, the row scrolls: the cut-off edge fades out, a menu lists every tab,
    /// and the selected tab is scrolled into view.
    private var tabBar: some View {
        HStack(spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(model.tabs) { preset in
                            TabPill(
                                title: preset.name,
                                systemImage: preset.isDueTab ? "calendar.badge.exclamationmark" : nil,
                                isActive: preset.id == model.activePresetID
                            ) {
                                model.selectPreset(preset.id)
                            }
                            .id(preset.id)
                        }
                    }
                    .padding(.vertical, 2)
                    .background(GeometryReader { geometry in
                        let frame = geometry.frame(in: .named(Self.tabStripSpace))
                        Color.clear
                            .onAppear { tabStripFrame = frame }
                            .onChange(of: frame) { _, new in tabStripFrame = new }
                    })
                }
                .coordinateSpace(name: Self.tabStripSpace)
                .background(GeometryReader { geometry in
                    Color.clear
                        .onAppear { tabViewportWidth = geometry.size.width }
                        .onChange(of: geometry.size.width) { _, new in tabViewportWidth = new }
                })
                .mask(tabFadeMask)
                .onAppear {
                    // Layout isn't final during onAppear; scroll on the next pass.
                    DispatchQueue.main.async { proxy.scrollTo(model.activePresetID, anchor: .center) }
                }
                .onChange(of: model.activePresetID) { _, id in
                    withAnimation(.easeInOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .center) }
                }
            }
            if tabsOverflow { allTabsMenu }
            trailingStatus
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private static let tabStripSpace = "menubar.tabstrip"
    private static let tabFadeWidth: CGFloat = 18

    private var tabsOverflow: Bool { tabStripFrame.width > tabViewportWidth + 1 }
    private var tabsHiddenLeading: Bool { tabStripFrame.minX < -1 }
    private var tabsHiddenTrailing: Bool { tabStripFrame.maxX > tabViewportWidth + 1 }

    /// Fades whichever edge has tabs scrolled out of sight.
    private var tabFadeMask: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: tabsHiddenLeading ? Self.tabFadeWidth : 0)
            Rectangle()
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: tabsHiddenTrailing ? Self.tabFadeWidth : 0)
        }
    }

    private var allTabsMenu: some View {
        Menu {
            ForEach(model.tabs) { preset in
                Toggle(isOn: Binding(
                    get: { preset.id == model.activePresetID },
                    set: { if $0 { model.selectPreset(preset.id) } }
                )) {
                    Text(preset.name.isEmpty ? "Untitled" : preset.name)
                }
            }
        } label: {
            Image(systemName: "chevron.down")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("All tabs")
        .accessibilityLabel("All tabs")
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

    /// ⌘F: narrows the rows on screen by text. Esc clears it, then hides it.
    private var filterField: some View {
        HStack(spacing: 6) {
            Image(systemName: "line.3.horizontal.decrease.circle")
                .foregroundStyle(.secondary)
            TextField("Filter tasks", text: $keyboard.filterText)
                .textFieldStyle(.plain)
                .focused($filterFocused)
            if !keyboard.filterText.isEmpty {
                Button {
                    keyboard.filterText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Clear filter (Esc)")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(Color.primary.opacity(0.04))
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
                HStack(spacing: 14) {
                    Button("How It Works") { OnboardingWindow.show(model: model) }
                    Button("Open Settings") { SettingsWindow.open(openSettings) }
                }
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
            taskList
        }
    }

    /// The tab's rows, narrowed by the filter. ↑ / ↓ scroll the highlighted row into view.
    @ViewBuilder
    private var taskList: some View {
        let items = keyboard.items
        let firstRows = Self.firstRowIndices(of: items)
        if items.taskRows.isEmpty, !keyboard.filterText.isEmpty {
            Text("No tasks match “\(keyboard.filterText)”")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
        } else {
            // ScrollViewReader + a top anchor so every open and every tab switch starts at the top.
            ScrollViewReader { proxy in
                ScrollView {
                    // Not lazy: ↑ / ↓ scroll to rows inside groups, which a lazy stack may not have built yet.
                    VStack(alignment: .leading, spacing: 10) {
                        Color.clear.frame(height: 0).id(Self.topAnchor)
                        ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                            row(for: item, firstRow: firstRows[index])
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onAppear { proxy.scrollTo(Self.topAnchor, anchor: .top) }
                .onChange(of: model.activePresetID) { proxy.scrollTo(Self.topAnchor, anchor: .top) }
                .onChange(of: keyboard.scrollRequest) {
                    guard let row = keyboard.highlighted else { return }
                    withAnimation(.easeOut(duration: 0.1)) { proxy.scrollTo(Self.rowID(row)) }
                }
            }
        }
    }

    /// For each item, the index (in `taskRows`) of its first task row.
    private static func firstRowIndices(of items: [TaskListItem]) -> [Int] {
        var next = 0
        return items.map { item in
            defer { next += [item].taskRows.count }
            return next
        }
    }

    private static func rowID(_ row: Int) -> String { "menubar.row.\(row)" }

    private static let topAnchor = "menubar.tasklist.top"

    @ViewBuilder
    private func row(for item: TaskListItem, firstRow: Int) -> some View {
        switch item {
        case .heading(let text, let level):
            Text(text)
                .font(level <= 1 ? .title3.bold() : .headline)
                .padding(.top, 4)
        case .literalTask(let task):
            TaskRow(
                task: task, showsSource: false, indentsByNesting: true, now: model.now,
                isHighlighted: keyboard.highlighted == firstRow,
                onHover: { keyboard.hover(firstRow) },
                onOpen: { model.openInObsidian(task.path) },
                onShowInFinder: { model.showInFinder(task.path) }
            )
            .id(Self.rowID(firstRow))
        case .group(let name, let tasks):
            VStack(alignment: .leading, spacing: 6) {
                if !name.isEmpty {
                    Text(name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 2)
                }
                ForEach(Array(tasks.enumerated()), id: \.offset) { offset, indexed in
                    TaskRow(
                        task: indexed, showsSource: true, now: model.now,
                        isHighlighted: keyboard.highlighted == firstRow + offset,
                        onHover: { keyboard.hover(firstRow + offset) },
                        onOpen: { model.openInObsidian(indexed.path) },
                        onShowInFinder: { model.showInFinder(indexed.path) }
                    )
                    .id(Self.rowID(firstRow + offset))
                }
            }
        case .headingNotFound(let heading, let file):
            // The model shows this as the panel's status; this is only a fallback.
            Text("No heading “\(heading)” in \(file)")
                .font(.caption)
                .foregroundStyle(.secondary)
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
                        Text("To run it here, turn on Settings → General → Queries → Allow JavaScript in queries.")
                            .font(.caption2.weight(.medium))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    /// Shown when the daily check found a newer release. Links to its page on GitHub; the app
    /// never downloads anything itself.
    private func updateNotice(_ update: ReleaseInfo) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.down.circle.fill").foregroundStyle(.tint)
            Text("Version \(update.version?.description ?? update.tag) is out")
            Spacer()
            Link("Download…", destination: update.url)
                .help(update.url.absoluteString)
        }
        .font(.caption)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color.accentColor.opacity(0.08))
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        HStack {
            Button { model.refresh() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                .help("Refresh (⌘R)")
            Spacer()
            if !model.vaultPath.isEmpty {
                Button { keyboard.toggleFilter() } label: {
                    Label(
                        "Filter",
                        systemImage: keyboard.showsFilter
                            ? "line.3.horizontal.decrease.circle.fill"
                            : "line.3.horizontal.decrease.circle"
                    )
                }
                .help(keyboard.showsFilter ? "Hide the filter (Esc)" : "Filter the tasks by text (⌘F)")
                Spacer()
            }
            Button {
                SettingsWindow.open(openSettings)
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .help("Settings (⌘,)")
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}
