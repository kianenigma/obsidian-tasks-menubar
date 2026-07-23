import SwiftUI
import WidgetKit
import VaultKit

struct TaskComposerView: View {
    let request: ComposeRequest

    @EnvironmentObject var vaults: VaultListModel
    @EnvironmentObject var router: AppRouter
    @Environment(\.dismiss) private var dismiss

    @State private var description: String = ""
    @State private var priority: TaskPriority? = nil
    @State private var dueDate: Date? = nil
    @State private var recurrence: String = ""
    @State private var tags: [String] = []
    @State private var newTag: String = ""
    @State private var saveError: String?
    @State private var preview: String = "- [ ] "

    private var link: VaultLink? {
        vaults.links.first(where: { $0.id == request.vaultID })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Target")) {
                    if let link {
                        LabeledContent("Vault", value: link.displayName)
                    } else {
                        Text("Vault not found.").foregroundStyle(.red)
                    }
                    LabeledContent("File", value: request.relativePath)
                    LabeledContent("Heading", value: request.heading ?? "—")
                }

                Section(header: Text("Description")) {
                    TextField("What needs doing?", text: $description, axis: .vertical)
                        .lineLimit(2...6)
                        .onChange(of: description) { _, _ in updatePreview() }
                }

                Section(header: Text("Quick attributes")) {
                    Picker("Priority", selection: $priority) {
                        Text("None").tag(TaskPriority?.none)
                        ForEach(TaskPriority.allCases, id: \.self) { p in
                            Text("\(p.emoji) \(p.label)").tag(TaskPriority?.some(p))
                        }
                    }
                    .onChange(of: priority) { _, _ in updatePreview() }

                    Toggle("Has due date", isOn: Binding(
                        get: { dueDate != nil },
                        set: { dueDate = $0 ? (dueDate ?? Date()) : nil; updatePreview() }
                    ))
                    if let date = dueDate {
                        DatePicker("Due", selection: Binding(
                            get: { date },
                            set: { dueDate = $0; updatePreview() }
                        ), displayedComponents: .date)
                    }

                    TextField("Recurrence (e.g. every week)", text: $recurrence)
                        .onChange(of: recurrence) { _, _ in updatePreview() }
                }

                Section(header: Text("Tags")) {
                    if !tags.isEmpty {
                        HStack {
                            ForEach(tags, id: \.self) { tag in
                                Text("#\(tag)")
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color.gray.opacity(0.18), in: .capsule)
                            }
                        }
                    }
                    HStack {
                        TextField("New tag", text: $newTag)
                        Button("Add") {
                            let trimmed = newTag.trimmingCharacters(in: .whitespaces)
                            if !trimmed.isEmpty {
                                tags.append(trimmed)
                                newTag = ""
                                updatePreview()
                            }
                        }
                        .disabled(newTag.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                Section(header: Text("Preview")) {
                    Text(preview).font(.system(.body, design: .monospaced))
                }

                if let saveError {
                    Section { Text(saveError).foregroundStyle(.red) }
                }
            }
            .navigationTitle("New task")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(description.trimmingCharacters(in: .whitespaces).isEmpty || link == nil)
                }
            }
            .onAppear { updatePreview() }
        }
    }

    private func currentTask() -> TaskItem {
        TaskItem(
            description: description.trimmingCharacters(in: .whitespaces),
            isDone: false,
            priority: priority,
            dueDate: dueDate.map { Calendar(identifier: .gregorian).startOfDay(for: $0) },
            recurrence: recurrence.trimmingCharacters(in: .whitespaces).isEmpty ? nil : recurrence,
            tags: tags
        )
    }

    private func updatePreview() {
        preview = TaskRenderer.render(currentTask())
    }

    private func save() async {
        guard let link else { return }
        do {
            _ = try await vaults.vaultStore.addTask(
                in: link,
                relativePath: request.relativePath,
                heading: request.heading,
                task: currentTask()
            )
            WidgetCenter.shared.reloadAllTimelines()
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}
