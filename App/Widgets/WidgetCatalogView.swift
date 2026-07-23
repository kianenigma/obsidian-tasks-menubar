import SwiftUI

struct WidgetCatalogView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your tasks, on your Home Screen")
                            .font(.title3.bold())
                        Text("Sidecar reads the tasks straight out of your Obsidian vault and shows them as a widget — so you can see what's due without opening Obsidian at all.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section("The widget") {
                    WidgetSampleCard(
                        title: "View Tasks",
                        systemImage: "checklist",
                        tint: .blue,
                        blurb: "Pick a vault, a file, and (optionally) a heading. The widget lists those tasks with priority, due date, and tags — and refreshes itself as your notes change.",
                        rows: ["☐ Review weekly plan  ⏫  Jun 14",
                               "☐ Reply to Maya",
                               "☑ Pick up groceries  #errand"]
                    )
                }

                Section("Try these setups") {
                    SampleConfig(icon: "sun.max.fill", tint: .orange,
                                 name: "Today",
                                 detail: "Daily note · heading “Today” · small size — your day at a glance.")
                    SampleConfig(icon: "tray.full.fill", tint: .blue,
                                 name: "Inbox",
                                 detail: "Inbox.md · no heading · medium — everything you've captured but not sorted.")
                    SampleConfig(icon: "briefcase.fill", tint: .indigo,
                                 name: "Project board",
                                 detail: "Projects/Work.md · heading “Backlog” · large — the next chunk of work.")
                }

                Section("Tap behavior") {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Open in Obsidian").font(.subheadline.weight(.semibold))
                            Text("Jump straight to that file in the Obsidian app.").font(.caption).foregroundStyle(.secondary)
                        }
                    } icon: { Image(systemName: "arrow.up.forward.app").foregroundStyle(.purple) }
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Add a task here").font(.subheadline.weight(.semibold))
                            Text("Open Sidecar's composer, pre-pointed at that file and heading.").font(.caption).foregroundStyle(.secondary)
                        }
                    } icon: { Image(systemName: "square.and.pencil").foregroundStyle(.blue) }
                }

                Section("How to add it") {
                    Text("""
                    1. Long-press your Home Screen, then tap **Edit → Add Widget**.
                    2. Search for **Obsidian Sidecar**.
                    3. Choose a size and add it.
                    4. Long-press the new widget → **Edit Widget** to pick the vault, file, heading, and tap action.
                    """)
                    .font(.callout)
                }
            }
            .navigationTitle("Widgets")
        }
    }
}

private struct WidgetSampleCard: View {
    let title: String
    let systemImage: String
    let tint: Color
    let blurb: String
    let rows: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .foregroundStyle(tint)
            Text(blurb).font(.caption).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(rows, id: \.self) { row in
                    Text(row).font(.caption.monospaced())
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(.vertical, 4)
    }
}

private struct SampleConfig: View {
    let icon: String
    let tint: Color
    let name: String
    let detail: String

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        } icon: { Image(systemName: icon).foregroundStyle(tint) }
    }
}
