import AppKit
import FramewiseCore
import SwiftUI

struct FirstRunSetupView: View {
    @Bindable var library: RecentProjectsLibrary
    let onFinish: () -> Void

    @State private var localAI = LocalAISetupController()
    @State private var projectFolder: URL
    @State private var selectedInstalledModel = ""
    @State private var confirmsDownload = false
    @AppStorage("Framewise.AI.selectedModel") private var savedModel = ""
    @AppStorage("Framewise.OpenLastProject") private var openLastProject = false

    init(library: RecentProjectsLibrary, onFinish: @escaping () -> Void) {
        self.library = library
        self.onFinish = onFinish
        let suggested = library.defaultProjectFolderURL
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies/Framewise Projects", isDirectory: true)
        _projectFolder = State(initialValue: suggested)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "film.stack.fill")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 44, height: 44)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Welcome to Framewise")
                        .font(.system(size: 20, weight: .semibold))
                    Text("Choose where projects live and whether you want optional local AI.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.bottom, 20)

            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Default project folder", systemImage: "folder")
                        .font(.system(size: 13, weight: .semibold))
                    Text("New projects and exports will start here. You can choose a different location for any file.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        Text(projectFolder.abbreviatedPath)
                            .font(.system(size: 11, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 7))
                        Button("Choose…", action: chooseFolder)
                    }
                    Toggle("Reopen the last project when Framewise starts", isOn: $openLastProject)
                        .font(.system(size: 11))
                    Label("Automatic recovery is already on", systemImage: "checkmark.circle")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Local AI editing", systemImage: "sparkles")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Text("OPTIONAL")
                            .font(.system(size: 9, weight: .bold))
                            .tracking(0.7)
                            .foregroundStyle(.secondary)
                    }
                    Text("Framewise can use local language models to plan edits. Once a model is installed, planning runs on this Mac and works offline. Manual editing is available either way.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    LabeledContent("Mac memory", value: localAI.hardware.physicalMemoryLabel)
                        .font(.system(size: 10, weight: .medium))
                    LabeledContent("Free on system drive", value: localAI.availableDiskLabel)
                        .font(.system(size: 10, weight: .medium))
                    if localAI.ollamaAvailable {
                        Text("If your existing Ollama setup stores models on another drive, its available space may differ.")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Label(
                        localAI.ollamaAvailable ? "Local runtime ready" : "Runtime not connected",
                        systemImage: localAI.ollamaAvailable ? "checkmark.circle.fill" : "circle.dashed"
                    )
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(localAI.ollamaAvailable ? .green : .secondary)

                    if !localAI.models.isEmpty {
                        HStack(spacing: 8) {
                            Picker("Installed model", selection: $selectedInstalledModel) {
                                ForEach(localAI.models) { model in
                                    Text(modelLabel(model)).tag(model.name)
                                }
                            }
                            Button("Use Installed Model") {
                                savedModel = selectedInstalledModel
                                localAI.reuseInstalledModel(selectedInstalledModel)
                            }
                            .disabled(selectedInstalledModel.isEmpty)
                        }
                    } else if let recommendation = localAI.selectedRecommendation {
                        Picker("Recommended model", selection: $localAI.selectedRecommendationID) {
                            ForEach(localAI.recommendations) { option in
                                Text("\(option.name) · \(option.downloadSizeLabel)").tag(option.id)
                            }
                        }
                        .disabled(localAI.isWorking || localAI.recommendations.isEmpty)
                        Text(recommendation.description)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        Text("Model download: about \(recommendation.downloadSizeLabel). First setup needs about \(recommendation.estimatedSetupSpaceLabel) free on the system drive.")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if !localAI.hasEnoughDiskSpace(for: recommendation) {
                            Label("Free up about \(recommendation.estimatedSetupSpaceLabel) on the system drive before setup.", systemImage: "externaldrive.badge.exclamationmark")
                                .font(.system(size: 10))
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Button {
                            confirmsDownload = true
                        } label: {
                            if localAI.isWorking {
                                ProgressView().controlSize(.small)
                            } else {
                                Label("Set Up Local AI · \(recommendation.downloadSizeLabel)", systemImage: "arrow.down.circle")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(localAI.isWorking || !localAI.hasEnoughDiskSpace(for: recommendation))
                    } else {
                        Text("Framewise couldn't find a local model recommendation for this Mac. You can continue with manual editing and set up AI later.")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let progress = localAI.progress {
                        ProgressView(value: progress)
                    } else if localAI.isWorking {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Text(localAI.errorMessage ?? localAI.status)
                        .font(.system(size: 10))
                        .foregroundStyle(localAI.errorMessage == nil ? Color.secondary : Color.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }
            .padding(.top, 12)

            HStack {
                Button("Skip AI Setup") { finish(saveModel: false) }
                    .buttonStyle(.borderless)
                    .disabled(localAI.isWorking)
                Spacer()
                Button("Continue") { finish(saveModel: true) }
                    .buttonStyle(.borderedProminent)
                    .disabled(localAI.isWorking)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 18)
        }
        .padding(24)
        .frame(width: 620)
        .fixedSize(horizontal: false, vertical: true)
        .task { await localAI.refresh() }
        .onChange(of: localAI.models.map(\.name)) { _, names in
            if !names.contains(selectedInstalledModel) { selectedInstalledModel = names.first ?? "" }
        }
        .confirmationDialog(
            "Download Local AI?",
            isPresented: $confirmsDownload,
            titleVisibility: .visible
        ) {
            if let recommendation = localAI.selectedRecommendation {
                Button("Download \(recommendation.name) · \(recommendation.downloadSizeLabel)") {
                    Task {
                        await localAI.setUp(recommendation)
                        if localAI.models.contains(where: { $0.name == recommendation.name }) {
                            savedModel = recommendation.name
                        }
                    }
                }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Framewise will download the official Ollama app if needed, then download the selected model. First setup needs the estimated free space shown above on the system drive. Nothing downloads unless you choose Download.")
        }
    }

    private func finish(saveModel: Bool) {
        do {
            try FileManager.default.createDirectory(at: projectFolder, withIntermediateDirectories: true)
            library.setDefaultProjectFolder(projectFolder)
            if !saveModel { savedModel = "" }
            onFinish()
        } catch {
            localAI.errorMessage = "Framewise couldn't create the project folder: \(error.localizedDescription)"
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = projectFolder
        panel.message = "Choose the default folder for new Framewise projects"
        if panel.runModal() == .OK, let url = panel.url { projectFolder = url }
    }

    private func modelLabel(_ model: LocalAIModel) -> String {
        guard model.sizeBytes > 0 else { return model.name }
        return "\(model.name) · \(ByteCountFormatter.string(fromByteCount: model.sizeBytes, countStyle: .file))"
    }
}
