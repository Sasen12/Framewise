import AppKit
import FramewiseCore
import SwiftUI

struct LocalAISetupSheet: View {
    let onComplete: (String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var setup = LocalAISetupController()
    @State private var selectedInstalledModel = ""
    @State private var confirmsDownload = false
    @AppStorage("Framewise.AI.selectedModel") private var savedModel = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 42, height: 42)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Set Up Local AI")
                        .font(.system(size: 18, weight: .semibold))
                    Text("Choose a model for this Mac. Your footage stays here.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            VStack(alignment: .leading, spacing: 10) {
                LabeledContent("Mac memory", value: setup.hardware.physicalMemoryLabel)
                    .font(.system(size: 11, weight: .medium))
                LabeledContent("Free on system drive", value: setup.availableDiskLabel)
                    .font(.system(size: 11, weight: .medium))

                Label(
                    setup.runtimeAvailabilityDescription,
                    systemImage: setup.ollamaAvailable ? "checkmark.circle.fill" : "circle.dashed"
                )
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(setup.ollamaAvailable ? .green : .secondary)

                HStack {
                    Spacer()
                    Button("Refresh") { Task { await setup.refresh() } }
                        .disabled(setup.isRefreshing || setup.isWorking)
                    if !setup.ollamaAvailable && setup.hasInstalledRuntime {
                        Button("Start Ollama") { Task { await setup.startInstalledRuntimeAndRefresh() } }
                            .disabled(setup.isRefreshing || setup.isWorking)
                            .help("Start the installed Ollama runtime, then list its existing models")
                    }
                }

                if !setup.selectableInstalledModels.isEmpty {
                    Picker("Installed model", selection: $selectedInstalledModel) {
                        ForEach(setup.selectableInstalledModels) { model in
                            Text(modelLabel(model)).tag(model.name)
                        }
                    }
                    HStack {
                        Text(setup.needsMemoryCaution(for: selectedInstalledModel)
                             ? "This model fits this Mac's memory tier; current free memory is low, so close demanding apps before editing."
                             : "An installed model that fits this Mac can be reused without another download.")
                            .font(.system(size: 10))
                            .foregroundStyle(setup.needsMemoryCaution(for: selectedInstalledModel) ? .orange : .secondary)
                        Spacer(minLength: 8)
                        Button("Use Model") { useInstalledModel() }
                            .buttonStyle(.borderedProminent)
                            .disabled(selectedInstalledModel.isEmpty || setup.isWorking)
                    }
                } else if !setup.models.isEmpty {
                    Text("No installed model is within the recommended memory tier for this Mac. Choose a smaller download or continue with manual editing.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !setup.installedModelsOutsideHardwareTier.isEmpty {
                    DisclosureGroup("Other installed models · outside the recommended memory tier") {
                        ForEach(setup.installedModelsOutsideHardwareTier) { model in
                            Text(model.name)
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.system(size: 10, weight: .medium))
                }

                if let recommendation = setup.selectedRecommendation {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(setup.models.isEmpty ? "Recommended for this Mac" : "Smaller model recommendation")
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

                    if setup.recommendations.count > 1 {
                        DisclosureGroup("Choose a different model") {
                            Picker("Local model", selection: $setup.selectedRecommendationID) {
                                ForEach(setup.recommendations) { option in
                                    Text("\(option.displayName) · \(option.downloadSizeLabel)").tag(option.id)
                                }
                            }
                            .labelsHidden()
                            .disabled(setup.isWorking)
                            Text(recommendation.description)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        .font(.system(size: 10, weight: .medium))
                    }

                        Text("If the local AI app is missing, Framewise installs its verified app first. It then checks for a compatible model already on this Mac and asks before downloading one.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if !setup.hasEnoughDiskSpace(for: recommendation) {
                        Label(
                            "The setup needs about \(recommendation.estimatedSetupSpaceLabel) free; \(setup.availableDiskLabel) is available.",
                            systemImage: "externaldrive.badge.exclamationmark"
                        )
                        .font(.system(size: 10))
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    Button {
                        confirmsDownload = true
                    } label: {
                        if setup.isWorking || setup.isRefreshing || !setup.hasCheckedRuntime {
                            ProgressView().controlSize(.small)
                        } else {
                            Label(
                                setup.ollamaAvailable
                                    ? "Download \(recommendation.displayName) · \(recommendation.downloadSizeLabel)"
                                    : "Set Up Local AI · \(recommendation.downloadSizeLabel)",
                                systemImage: "arrow.down.circle"
                            )
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(setup.isWorking || setup.isRefreshing || !setup.hasCheckedRuntime)
                } else {
                    Text("There is no model recommendation for this Mac's detected memory. Manual editing remains available.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }

                if let progress = setup.progress {
                    ProgressView(value: progress)
                } else if setup.isWorking {
                    ProgressView().controlSize(.small)
                }
                Text(setup.errorMessage ?? setup.status)
                    .font(.system(size: 10))
                    .foregroundStyle(setup.errorMessage == nil ? Color.secondary : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(.quaternary.opacity(0.36), in: RoundedRectangle(cornerRadius: 10))

            HStack {
                Text("Local AI is optional. You can close this setup at any time.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Done") { finish(with: nil) }
                    .buttonStyle(.borderless)
                    .disabled(setup.isWorking)
            }
        }
        .padding(22)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .task {
            await setup.refresh()
            if !setup.selectableInstalledModels.contains(where: { $0.name == selectedInstalledModel }) {
                selectedInstalledModel = setup.selectableInstalledModels.first?.name ?? ""
            }
        }
        .onChange(of: setup.selectableInstalledModels.map(\.name)) { _, names in
            if !names.contains(selectedInstalledModel) { selectedInstalledModel = names.first ?? "" }
        }
        .confirmationDialog("Download Local AI?", isPresented: $confirmsDownload, titleVisibility: .visible) {
            if let recommendation = setup.selectedRecommendation {
                Button("Continue with \(recommendation.displayName)") {
                    Task {
                        await setup.setUp(recommendation)
                        guard !setup.configuredModelName.isEmpty else { return }
                        finish(with: setup.configuredModelName)
                    }
                }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Framewise will install and start its local AI app if needed, reuse a compatible model already on this Mac, or download the selected model after your confirmation. Editing stays local after setup.")
        }
    }

    private func useInstalledModel() {
        guard setup.selectableInstalledModels.contains(where: { $0.name == selectedInstalledModel }) else { return }
        setup.reuseInstalledModel(selectedInstalledModel)
        finish(with: selectedInstalledModel)
    }

    private func finish(with model: String?) {
        if let model {
            savedModel = model
        }
        onComplete(model)
        dismiss()
    }

    private func modelLabel(_ model: LocalAIModel) -> String {
        let label = LocalAIModelMemoryPolicy.downloadCatalog.first(where: {
            $0.name.caseInsensitiveCompare(model.name) == .orderedSame
        })?.displayName ?? model.name.replacingOccurrences(of: ":", with: " · ")
        guard model.sizeBytes > 0 else { return label }
        return "\(label) · \(ByteCountFormatter.string(fromByteCount: model.sizeBytes, countStyle: .file))"
    }
}
