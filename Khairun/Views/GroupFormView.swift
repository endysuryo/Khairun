import SwiftUI

struct GroupFormView: View {
    let existingGroup: ProjectGroup?
    let availableProjects: [Project]
    let onSave: (ProjectGroup) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var customIcon: CustomIcon?
    @State private var isShowingIconPicker = false
    @State private var selectedProjectIDs: [UUID]
    @State private var delaySecondsText: String
    @State private var errorMessage: String?

    init(
        existingGroup: ProjectGroup?,
        availableProjects: [Project],
        onSave: @escaping (ProjectGroup) -> Void
    ) {
        self.existingGroup = existingGroup
        self.availableProjects = availableProjects
        self.onSave = onSave
        _name = State(initialValue: existingGroup?.name ?? "")
        _customIcon = State(initialValue: existingGroup?.customIcon)
        let validIDs = Set(availableProjects.map(\.id))
        let filtered = (existingGroup?.projectIDs ?? []).filter { validIDs.contains($0) }
        _selectedProjectIDs = State(initialValue: filtered)
        _delaySecondsText = State(
            initialValue: existingGroup.map { String(format: "%.1f", $0.startDelaySeconds) } ?? "0.0"
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(existingGroup == nil ? "Add Group / Profile" : "Edit Group / Profile")
                .font(.title3.bold())

            Form {
                Section("Group Details") {
                    HStack(alignment: .center, spacing: 12) {
                        Button {
                            isShowingIconPicker = true
                        } label: {
                            ZStack(alignment: .bottomTrailing) {
                                GroupIconView(customIcon: customIcon, style: .badge(size: 36))
                                Image(systemName: "pencil.circle.fill")
                                    .font(.system(size: 12))
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, Color.accentColor)
                                    .offset(x: 3, y: 3)
                                    .accessibilityHidden(true)
                            }
                        }
                        .buttonStyle(.plain)
                        .help("Change Group Icon (SF Symbol or Emoji)")
                        .accessibilityLabel("Change group icon")
                        .popover(isPresented: $isShowingIconPicker, arrowEdge: .bottom) {
                            IconPickerView(selection: $customIcon, target: .group)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text("Group Name")
                                    .font(.subheadline.weight(.medium))
                                Spacer()
                                if customIcon != nil {
                                    Button("Reset Icon") {
                                        customIcon = nil
                                    }
                                    .controlSize(.small)
                                }
                            }

                            TextField("e.g. Fullstack", text: $name)
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                                .accessibilityLabel("Group Name")
                        }
                    }

                    LabeledContent {
                        HStack(spacing: 6) {
                            TextField("e.g. 1.0", text: $delaySecondsText)
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.trailing)
                                .monospacedDigit()
                                .frame(width: 72)
                                .accessibilityLabel("Start delay between projects in seconds")
                            Text("seconds")
                                .foregroundColor(.secondary)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Start Delay")
                            Text("Delay between starting each project")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }

                Section("Execution Order") {
                    if selectedProjectIDs.isEmpty {
                        Text("Select projects below to add them to this group.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(Array(selectedProjectIDs.enumerated()), id: \.element) { index, id in
                            if let project = availableProjects.first(where: { $0.id == id }) {
                                HStack {
                                    Text("\(index + 1).")
                                        .font(.caption.monospacedDigit())
                                        .foregroundColor(.secondary)
                                    ProjectIconView(project: project, size: 18)
                                    Text(project.name)
                                    Spacer()
                                    Button {
                                        moveUp(index: index)
                                    } label: {
                                        Image(systemName: "arrow.up")
                                    }
                                    .buttonStyle(.borderless)
                                    .disabled(index == 0)
                                    .accessibilityLabel("Move \(project.name) up")

                                    Button {
                                        moveDown(index: index)
                                    } label: {
                                        Image(systemName: "arrow.down")
                                    }
                                    .buttonStyle(.borderless)
                                    .disabled(index == selectedProjectIDs.count - 1)
                                    .accessibilityLabel("Move \(project.name) down")

                                    Button {
                                        selectedProjectIDs.removeAll { $0 == id }
                                    } label: {
                                        Image(systemName: "minus.circle.fill")
                                            .foregroundColor(.red)
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel("Remove \(project.name) from group")
                                }
                            }
                        }
                    }
                }

                Section("Add Projects to Group") {
                    let unselected = availableProjects.filter { !selectedProjectIDs.contains($0.id) }
                    if unselected.isEmpty {
                        Text(availableProjects.isEmpty ? "No projects available." : "All projects are already in this group.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(unselected) { project in
                            HStack {
                                ProjectIconView(project: project, size: 18)
                                Text(project.name)
                                Spacer()
                                Button("Add") {
                                    selectedProjectIDs.append(project.id)
                                }
                                .controlSize(.small)
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundColor(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Save") {
                    save()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .frame(minWidth: 440, idealWidth: 500, minHeight: 420, idealHeight: 520)
    }

    private func moveUp(index: Int) {
        guard index > 0 else { return }
        selectedProjectIDs.swapAt(index, index - 1)
    }

    private func moveDown(index: Int) {
        guard index < selectedProjectIDs.count - 1 else { return }
        selectedProjectIDs.swapAt(index, index + 1)
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            errorMessage = "Group name cannot be empty."
            return
        }
        guard !selectedProjectIDs.isEmpty else {
            errorMessage = "Select at least one project for the group."
            return
        }

        let trimmedDelay = delaySecondsText.trimmingCharacters(in: .whitespacesAndNewlines)
        let delay = Double(trimmedDelay) ?? 0.0
        guard delay >= 0.0 else {
            errorMessage = "Start delay cannot be negative."
            return
        }

        let selectedSet = Set(selectedProjectIDs)
        let preservedConnections = (existingGroup?.connections ?? []).filter {
            selectedSet.contains($0.fromProjectID) && selectedSet.contains($0.toProjectID) && $0.fromProjectID != $0.toProjectID
        }
        let selectedKeySet = Set(selectedProjectIDs.map(\.uuidString))
        let preservedPositions = (existingGroup?.nodePositions ?? [:]).filter {
            selectedKeySet.contains($0.key)
        }

        let group = ProjectGroup(
            id: existingGroup?.id ?? UUID(),
            name: trimmedName,
            projectIDs: selectedProjectIDs,
            startDelaySeconds: delay,
            connections: preservedConnections,
            nodePositions: preservedPositions,
            customIcon: customIcon
        )
        onSave(group)
        dismiss()
    }
}
