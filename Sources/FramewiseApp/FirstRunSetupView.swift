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
            VStack(alignment: .leading, spacing: 4) {
                Text("Welcome to Framewise")
                    .font(.system(size: 20, weight: .semibold))
                Text("Set your project folder. Local AI is optional; manual editing works either way.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 14)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 14) {
                    GroupBox {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Default project folder", systemImage: "folder")
                                .font(.system(size: 13, weight: .semibold))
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
                            Label("Automatic recovery is on", systemImage: "checkmark.circle")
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
                            Text("Describe the video you want. Framewise can shape it with local AI; you can also skip this and edit manually.")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)

                            Label(
                                localAI.ollamaAvailable ? "Local AI service found" : "Local AI setup available",
                                systemImage: localAI.ollamaAvailable ? "checkmark.circle.fill" : "circle.dashed"
                            )
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(localAI.ollamaAvailable ? .green : .secondary)

                    if !localAI.compatibleModels.isEmpty {
                        HStack(spacing: 8) {
                            Picker("Installed model", selection: $selectedInstalledModel) {
                                ForEach(localAI.compatibleModels) { model in
                                    Text(modelLabel(model)).tag(model.name)
                                }
                            }
                            Button("Use This Model") {
                                savedModel = selectedInstalledModel
                                localAI.reuseInstalledModel(selectedInstalledModel)
                                finish(saveModel: true)
                            }
                            .disabled(selectedInstalledModel.isEmpty)
                        }
                    }

                    if let recommendation = localAI.selectedRecommendation {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Recommended for this Mac")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Text(recommendation.displayName)
                                    .font(.system(size: 13, weight: .semibold))
                            }
                            Spacer()
                            Text("\(recommendation.downloadSizeLabel) download")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)

                        if localAI.recommendations.count > 1 {
                            DisclosureGroup("Choose a different model") {
                                Picker("Local model", selection: $localAI.selectedRecommendationID) {
                                    ForEach(localAI.recommendations) { option in
                                        Text("\(option.displayName) · \(option.downloadSizeLabel)").tag(option.id)
                                    }
                                }
                                .labelsHidden()
                                .disabled(localAI.isWorking)
                                Text(recommendation.description)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                            .font(.system(size: 10, weight: .medium))
                        }

                        if !localAI.compatibleModels.isEmpty {
                            Text("Framewise can use an installed model. A download is optional.")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        } else if !localAI.models.isEmpty {
                            Text("\(localAI.models.count) installed models do not fit the recommended memory settings for this Mac. You can still choose a smaller option or continue without AI.")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            Text("Framewise checks for an installed model first. It will ask before downloading anything.")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }

                        if !localAI.hasEnoughDiskSpace(for: recommendation) {
                            Label("Setup needs about \(recommendation.estimatedSetupSpaceLabel) free; \(localAI.availableDiskLabel) is available.", systemImage: "externaldrive.badge.exclamationmark")
                                .font(.system(size: 10))
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Button {
                            confirmsDownload = true
                        } label: {
                            if localAI.isWorking || localAI.isRefreshing || !localAI.hasCheckedRuntime {
                                ProgressView().controlSize(.small)
                            } else {
                                Label(
                                    localAI.compatibleModels.isEmpty
                                        ? "Set Up Local AI · \(recommendation.downloadSizeLabel)"
                                        : "Set Up Another Model",
                                    systemImage: "arrow.down.circle"
                                )
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(localAI.isWorking || localAI.isRefreshing || !localAI.hasCheckedRuntime)
                    } else {
                        Text("No local AI recommendation is available for this Mac right now. Manual editing is ready, and you can set up AI later.")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let progress = localAI.progress {
                        ProgressView(value: progress)
                    } else if localAI.isWorking {
                        ProgressView().controlSize(.small)
                    }
                    if localAI.isWorking || localAI.errorMessage != nil {
                        Text(localAI.errorMessage ?? localAI.status)
                            .font(.system(size: 10))
                            .foregroundStyle(localAI.errorMessage == nil ? Color.secondary : Color.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                            DisclosureGroup("Hardware and storage details") {
                                VStack(alignment: .leading, spacing: 6) {
                                    LabeledContent("Mac memory", value: localAI.hardware.physicalMemoryLabel)
                                    LabeledContent("Free on system drive", value: localAI.availableDiskLabel)
                                    Text("If AI downloads are stored on another drive, available space there may differ.")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                                .font(.system(size: 10, weight: .medium))
                                .padding(.top, 4)
                            }
                            .font(.system(size: 10, weight: .medium))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 4)
                    }
                }
                .padding(.bottom, 4)
            }
            .scrollIndicators(.automatic)
            .frame(maxHeight: .infinity)

            HStack {
                if hasUsableModelChoice {
                    Button("Continue without AI") { finish(saveModel: false) }
                        .buttonStyle(.borderless)
                        .disabled(localAI.isWorking)
                    Spacer()
                    Button(localAI.configuredModelName.isEmpty ? "Continue with AI" : "Finish Setup") { finish(saveModel: true) }
                        .buttonStyle(.borderedProminent)
                        .disabled(localAI.isWorking)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Spacer()
                    Button("Continue without AI") { finish(saveModel: false) }
                        .buttonStyle(.borderedProminent)
                        .disabled(localAI.isWorking)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.top, 12)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: 1)
            }
        }
        .padding(24)
        .frame(width: 620, height: setupHeight)
        .task { await localAI.refresh() }
        .onChange(of: localAI.compatibleModels.map(\.name)) { _, names in
            if !names.contains(selectedInstalledModel) { selectedInstalledModel = names.first ?? "" }
        }
        .confirmationDialog(
            "Download Local AI?",
            isPresented: $confirmsDownload,
            titleVisibility: .visible
        ) {
            if let recommendation = localAI.selectedRecommendation {
                Button("Continue with \(recommendation.displayName)") {
                    Task {
                        await localAI.setUp(recommendation)
                        if !localAI.configuredModelName.isEmpty { savedModel = localAI.configuredModelName }
                    }
                }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Framewise will prepare local AI on this Mac, reuse a compatible model already available when possible, and ask before downloading anything. Your project footage stays on this Mac.")
        }
    }

    private func finish(saveModel: Bool) {
        do {
            try FileManager.default.createDirectory(at: projectFolder, withIntermediateDirectories: true)
            library.setDefaultProjectFolder(projectFolder)
            if !saveModel {
                savedModel = ""
            } else if !localAI.configuredModelName.isEmpty {
                savedModel = localAI.configuredModelName
            } else if localAI.compatibleModels.contains(where: { $0.name == selectedInstalledModel }) {
                savedModel = selectedInstalledModel
            } else {
                savedModel = ""
            }
            onFinish()
        } catch {
            localAI.errorMessage = "Framewise couldn't create the project folder: \(error.localizedDescription)"
        }
    }

    private var hasUsableModelChoice: Bool {
        !localAI.configuredModelName.isEmpty
            || localAI.compatibleModels.contains(where: { $0.name == selectedInstalledModel })
    }

    private var setupHeight: CGFloat {
        min(760, max(520, (NSScreen.main?.visibleFrame.height ?? 840) - 80))
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = projectFolder
        panel.message = "Choose where Framewise should save new projects"
        if panel.runModal() == .OK, let url = panel.url { projectFolder = url }
    }

    private func modelLabel(_ model: LocalAIModel) -> String {
        let label = LocalAIModelMemoryPolicy.downloadCatalog.first(where: { $0.name.caseInsensitiveCompare(model.name) == .orderedSame })?.displayName
            ?? model.name.replacingOccurrences(of: ":", with: " · ")
        guard model.sizeBytes > 0 else { return label }
        return "\(label) · \(ByteCountFormatter.string(fromByteCount: model.sizeBytes, countStyle: .file))"
    }
}
