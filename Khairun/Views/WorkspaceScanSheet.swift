import AppKit
import SwiftUI

struct WorkspaceScanSheet: View {
    let rootFolderURL: URL
    let existingProjects: [Project]
    let onImport: ([Project], String?) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var isScanning = true
    @State private var candidates: [ScannedProjectCandidate] = []
    @State private var selectedIDs: Set<UUID> = []
    @State private var createGroup = false
    @State private var groupName: String = ""

    private var selectedCandidates: [ScannedProjectCandidate] {
        candidates.filter { selectedIDs.contains($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Scan Workspace Folder")
                        .font(.headline)
                    Text(shortenHome(rootFolderURL.path))
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                if !isScanning && !candidates.isEmpty {
                    HStack(spacing: 8) {
                        Button("Select New") {
                            selectedIDs = Set(candidates.filter { !$0.isAlreadyImported }.map(\.id))
                        }
                        .controlSize(.small)

                        Button("Deselect All") {
                            selectedIDs.removeAll()
                        }
                        .controlSize(.small)
                    }
                }
            }

            if isScanning {
                VStack(spacing: 10) {
                    ProgressView()
                    Text("Scanning repositories, monorepos, and khairun.json…")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if candidates.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "folder.badge.questionmark")
                        .font(.largeTitle)
                        .foregroundColor(.secondary)
                    Text("No runnable projects detected")
                        .font(.subheadline.weight(.semibold))
                    Text("Try selecting a parent workspace folder containing package.json, go.mod, Cargo.toml, manage.py, docker-compose, or khairun.json.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach($candidates) { $candidate in
                        let isSelected = selectedIDs.contains(candidate.id)
                        HStack(alignment: .top, spacing: 10) {
                            Toggle("Select \(candidate.name)", isOn: Binding(
                                get: { isSelected },
                                set: { checked in
                                    if checked {
                                        selectedIDs.insert(candidate.id)
                                    } else {
                                        selectedIDs.remove(candidate.id)
                                    }
                                }
                            ))
                            .toggleStyle(.checkbox)
                            .labelsHidden()
                            .padding(.top, 4)

                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 6) {
                                    TextField("Project Name", text: $candidate.name)
                                        .textFieldStyle(.roundedBorder)
                                        .font(.subheadline.weight(.medium))

                                    Text(candidate.detectedKind)
                                        .font(.caption2.weight(.medium))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.accentColor.opacity(0.14))
                                        .clipShape(Capsule())

                                    if candidate.isAlreadyImported {
                                        Text("Already Added")
                                            .font(.caption2.weight(.medium))
                                            .foregroundColor(.orange)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.orange.opacity(0.14))
                                            .clipShape(Capsule())
                                    }
                                }

                                HStack(spacing: 8) {
                                    TextField("Command", text: $candidate.command)
                                        .textFieldStyle(.roundedBorder)
                                        .font(.caption.monospaced())

                                    TextField(
                                        "Port",
                                        text: Binding(
                                            get: { candidate.port.map(String.init) ?? "" },
                                            set: { candidate.port = Int($0.trimmingCharacters(in: .whitespaces)) }
                                        )
                                    )
                                    .textFieldStyle(.roundedBorder)
                                    .font(.caption.monospaced())
                                    .frame(width: 72)
                                }

                                HStack(spacing: 8) {
                                    Text(shortenHome(candidate.path))
                                        .font(.caption2.monospaced())
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)

                                    if !candidate.envFiles.isEmpty {
                                        Text("• \(candidate.envFiles.joined(separator: ", "))")
                                            .font(.caption2.monospaced())
                                            .foregroundColor(.accentColor)
                                            .lineLimit(1)
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .listStyle(.inset)

                HStack(spacing: 10) {
                    Toggle("Also create Group:", isOn: $createGroup)
                        .toggleStyle(.checkbox)
                        .disabled(selectedCandidates.count < 2)

                    TextField("Group Name", text: $groupName)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 220)
                        .disabled(!createGroup || selectedCandidates.count < 2)

                    Spacer()
                }
            }

            Divider()

            HStack {
                if !isScanning {
                    Text("\(selectedCandidates.count) of \(candidates.count) selected")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Import \(selectedCandidates.count) \(selectedCandidates.count == 1 ? "Project" : "Projects")") {
                    let projects = selectedCandidates.map { $0.toProject() }
                    let trimmedGroup = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
                    let finalGroupName = (createGroup && projects.count >= 2 && !trimmedGroup.isEmpty) ? trimmedGroup : nil
                    onImport(projects, finalGroupName)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(isScanning || selectedCandidates.isEmpty)
            }
        }
        .padding(16)
        .frame(minWidth: 640, idealWidth: 720, minHeight: 440, idealHeight: 520)
        .onAppear {
            startScan()
        }
    }

    private func startScan() {
        isScanning = true
        let rootPath = rootFolderURL.path
        let existingSnapshot = existingProjects
        DispatchQueue.global(qos: .userInitiated).async {
            let found = WorkspaceScanner.scan(
                rootFolderPath: rootPath,
                existingProjects: existingSnapshot,
                maxDepth: 3
            )
            DispatchQueue.main.async {
                candidates = found
                selectedIDs = Set(found.filter { !$0.isAlreadyImported }.map(\.id))
                let hints = Set(found.compactMap(\.groupHint))
                if hints.count == 1, let singleHint = hints.first {
                    groupName = singleHint
                    createGroup = selectedIDs.count >= 2
                } else {
                    groupName = rootFolderURL.lastPathComponent
                    createGroup = false
                }
                isScanning = false
            }
        }
    }

    private func shortenHome(_ fullPath: String) -> String {
        let home = NSHomeDirectory()
        if fullPath.hasPrefix(home) {
            return "~" + fullPath.dropFirst(home.count)
        }
        return fullPath
    }
}
