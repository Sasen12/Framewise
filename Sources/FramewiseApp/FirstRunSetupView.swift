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
    @State private var step: SetupStep = .workspace
    @AppStorage("Framewise.AI.selectedModel") private var savedModel = ""
    @AppStorage("Framewise.OpenLastProject") private var openLastProject = false
    @AppStorage("Framewise.Project.defaultFrameRate") private var defaultFrameRate = "25"

    private enum SetupStep: Int, CaseIterable {
        case workspace
        case localAI

        var title: String {
            switch self {
            case .workspace: "Project home"
            case .localAI: "Local AI"
            }
        }

        var detail: String {
            switch self {
            case .workspace: "Choose where projects live and set your defaults."
            case .localAI: "Reuse a model or set one up with your permission."
            }
        }

        var symbol: String {
            switch self {
            case .workspace: "folder.badge.gearshape"
            case .localAI: "sparkles"
            }
        }
    }

    init(library: RecentProjectsLibrary, onFinish: @escaping () -> Void) {
        self.library = library
        self.onFinish = onFinish
        let suggested = library.defaultProjectFolderURL
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies/Framewise Projects", isDirectory: true)
        _projectFolder = State(initialValue: suggested)
    }

    var body: some View {
        HStack(spacing: 0) {
            navigationRail

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 1)

            VStack(alignment: .leading, spacing: 0) {
                pageHeader
                    .padding(.bottom, 20)

                ScrollView(.vertical) {
                    Group {
                        switch step {
                        case .workspace: workspaceContent
                        case .localAI: localAIContent
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.bottom, 6)
                }
                .scrollIndicators(.automatic)
                .frame(maxHeight: .infinity)

                footer
                    .padding(.top, 16)
                    .overlay(alignment: .top) {
                        Rectangle()
                            .fill(Color.primary.opacity(0.08))
                            .frame(height: 1)
                    }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 900, height: setupHeight)
        .background(FramewiseStudioPalette.canvas)
        .task { await localAI.refresh() }
        .onChange(of: localAI.selectableInstalledModels.map(\.name)) { _, names in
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

    private var navigationRail: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "film.stack")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 48, height: 48)
                .background(Color.accentColor.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
                .padding(.bottom, 24)

            Text("WELCOME")
                .font(.system(size: 10, weight: .bold))
                .tracking(1.1)
                .foregroundStyle(.tertiary)
            Text("Make a home\nfor your edits.")
                .font(.system(size: 22, weight: .semibold))
                .lineSpacing(1)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
                .padding(.bottom, 26)

            VStack(spacing: 5) {
                ForEach(SetupStep.allCases, id: \.self) { item in
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) { step = item }
                    } label: {
                        setupNavigationItem(item)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(step == item ? .isSelected : [])
                }
            }

            Spacer(minLength: 22)

            VStack(alignment: .leading, spacing: 8) {
                Label("Local-first", systemImage: "lock.shield")
                    .font(.system(size: 11, weight: .semibold))
                Text("Your footage stays on this Mac. AI setup is optional, and manual editing is always available.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
        }
        .padding(22)
        .frame(width: 236)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
    }

    private func setupNavigationItem(_ item: SetupStep) -> some View {
        let isSelected = step == item
        return HStack(spacing: 11) {
            Image(systemName: item.symbol)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 30, height: 30)
                .background(isSelected ? Color.accentColor.opacity(0.2) : Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 7))
                .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(item.title)
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    if item == .localAI {
                        Text("OPTIONAL")
                            .font(.system(size: 8, weight: .bold))
                            .tracking(0.5)
                            .foregroundStyle(.tertiary)
                    }
                }
                Text(item == .workspace ? "Folder and defaults" : "Model recommendation")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if isSelected {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isSelected ? Color.primary.opacity(0.075) : Color.clear, in: RoundedRectangle(cornerRadius: 9))
        .contentShape(RoundedRectangle(cornerRadius: 9))
    }

    private var pageHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("SETUP  ·  0\(step.rawValue + 1) / 02")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 4) {
                    ForEach(SetupStep.allCases, id: \.self) { item in
                        Capsule()
                            .fill(step.rawValue >= item.rawValue ? Color.accentColor : Color.primary.opacity(0.13))
                            .frame(width: 22, height: 3)
                    }
                }
            }
            Text(step.title)
                .font(.system(size: 21, weight: .semibold))
            Text(step.detail)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }

    private var workspaceContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            setupCard("PROJECT LOCATION", subtitle: "New projects will be saved here.", symbol: "folder") {
                HStack(spacing: 10) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 34, height: 34)
                        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Default project folder")
                            .font(.system(size: 11, weight: .semibold))
                        Text(projectFolder.abbreviatedPath)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer(minLength: 4)
                    Button("Choose…", action: chooseFolder)
                        .buttonStyle(.bordered)
                }
                .padding(10)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
            }

            setupCard("EDITING DEFAULTS", subtitle: "You can change these for any individual project.", symbol: "slider.horizontal.3") {
                Picker("Default sequence frame rate", selection: $defaultFrameRate) {
                    Text("24 fps · Film").tag("24")
                    Text("25 fps · PAL").tag("25")
                    Text("29.97 fps · NTSC").tag("29.97")
                    Text("30 fps").tag("30")
                }
                .accessibilityLabel("Default sequence frame rate")

                Divider().opacity(0.6)

                Toggle(isOn: $openLastProject) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Open the last project at startup")
                            .font(.system(size: 11, weight: .medium))
                        Text("Turn this off to start in the Project Manager.")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)

                Label("Automatic project recovery is enabled", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 9) {
                Image(systemName: "info.circle")
                    .foregroundStyle(Color.accentColor)
                Text("You can change your save location and editing defaults later in Framewise Settings.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)
        }
    }

    private var localAIContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 42, height: 42)
                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Your choice")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Manual editing is ready even if you skip this step.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("OPTIONAL")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(.tertiary)
            }

            setupCard("LOCAL AI EDITING", subtitle: "Describe the video you want. Framewise can shape an editable timeline with AI that runs on this Mac.", symbol: "cpu") {
                HStack(spacing: 6) {
                    Label(
                        localAI.runtimeAvailabilityDescription,
                        systemImage: localAI.ollamaAvailable ? "checkmark.circle.fill" : "circle.dashed"
                    )
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(localAI.ollamaAvailable ? .green : .secondary)
                    Spacer(minLength: 4)
                    Button { Task { await localAI.refresh() } } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.borderless)
                    .disabled(localAI.isRefreshing || localAI.isWorking)
                    .help("Refresh Ollama and its installed model list")
                    if !localAI.ollamaAvailable && localAI.hasInstalledRuntime {
                        Button("Start Ollama") { Task { await localAI.startInstalledRuntimeAndRefresh() } }
                            .controlSize(.small)
                            .disabled(localAI.isRefreshing || localAI.isWorking)
                            .help("Start the Ollama app already installed on this Mac and check its existing models")
                    }
                }

                if !localAI.selectableInstalledModels.isEmpty {
                    HStack(spacing: 8) {
                        Picker("Installed model", selection: $selectedInstalledModel) {
                            ForEach(localAI.selectableInstalledModels) { model in
                                Text(modelLabel(model)).tag(model.name)
                            }
                        }
                        Button("Use This Model") {
                            savedModel = selectedInstalledModel
                            localAI.reuseInstalledModel(selectedInstalledModel)
                            finish(saveModel: true)
                        }
                        .disabled(selectedInstalledModel.isEmpty || localAI.isWorking)
                    }
                    if localAI.needsMemoryCaution(for: selectedInstalledModel) {
                        Label("This model fits this Mac's memory tier, but available memory is low right now. Close demanding apps before requesting an edit.", systemImage: "memorychip")
                            .font(.system(size: 9))
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if !localAI.installedModelsOutsideHardwareTier.isEmpty {
                    DisclosureGroup("Other installed models · outside this Mac's recommended memory tier") {
                        ForEach(localAI.installedModelsOutsideHardwareTier) { model in
                            Text("\(model.name) · not offered for \(localAI.hardware.physicalMemoryLabel) memory")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .font(.system(size: 9, weight: .medium))
                }

                if let recommendation = localAI.selectedRecommendation {
                    HStack(alignment: .center, spacing: 10) {
                        Image(systemName: "memorychip")
                            .font(.system(size: 14))
                            .foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(localAI.selectableInstalledModels.isEmpty ? "Recommended for this Mac" : "Optional download")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                            Text(recommendation.displayName)
                                .font(.system(size: 12, weight: .semibold))
                        }
                        Spacer()
                        Text("\(recommendation.downloadSizeLabel) download")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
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

                    if !localAI.selectableInstalledModels.isEmpty {
                        Text("Framewise can reuse an installed model. No download is required.")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    } else if !localAI.models.isEmpty {
                        Text("Your installed models are larger than the recommended memory settings. Choose a smaller option or continue without AI.")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("Framewise checks for existing models first and asks before downloading anything.")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }

                    if !localAI.hasEnoughDiskSpace(for: recommendation) {
                        Label("Setup needs about \(recommendation.estimatedSetupSpaceLabel) free; \(localAI.availableDiskLabel) is available.", systemImage: "externaldrive.badge.exclamationmark")
                            .font(.system(size: 10))
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Button { confirmsDownload = true } label: {
                        if localAI.isWorking || localAI.isRefreshing || !localAI.hasCheckedRuntime {
                            ProgressView().controlSize(.small)
                        } else {
                            Label(
                                localAI.selectableInstalledModels.isEmpty
                                    ? (localAI.ollamaAvailable ? "Download \(recommendation.displayName) · \(recommendation.downloadSizeLabel)" : "Set Up Local AI · \(recommendation.downloadSizeLabel)")
                                    : "Download Another Model…",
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

            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "lock.fill")
                    .foregroundStyle(Color.accentColor)
                Text("Once installed, AI editing runs locally. Your source footage is not uploaded.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)
        }
    }

    private func setupCard<Content: View>(
        _ title: String,
        subtitle: String,
        symbol: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 28, height: 28)
                    .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 7))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    Text(subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.primary.opacity(0.075), lineWidth: 1)
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if step == .workspace {
                Button("Skip AI · Start Editing") { finish(saveModel: false) }
                    .buttonStyle(.borderless)
                    .disabled(localAI.isWorking)
                Spacer()
                Button("Continue") {
                    withAnimation(.easeInOut(duration: 0.16)) { step = .localAI }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            } else {
                Button("Back") {
                    withAnimation(.easeInOut(duration: 0.16)) { step = .workspace }
                }
                .buttonStyle(.borderless)
                .disabled(localAI.isWorking)
                Spacer()
                if hasUsableModelChoice {
                    Button("Continue without AI") { finish(saveModel: false) }
                        .buttonStyle(.borderless)
                        .disabled(localAI.isWorking)
                    Button(localAI.configuredModelName.isEmpty ? "Finish Setup" : "Start Editing") {
                        finish(saveModel: true)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(localAI.isWorking)
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button("Continue without AI") { finish(saveModel: false) }
                        .buttonStyle(.borderedProminent)
                        .disabled(localAI.isWorking)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(.top, 14)
    }

    private func finish(saveModel: Bool) {
        do {
            try FileManager.default.createDirectory(at: projectFolder, withIntermediateDirectories: true)
            library.setDefaultProjectFolder(projectFolder)
            if !saveModel {
                savedModel = ""
            } else if !localAI.configuredModelName.isEmpty {
                savedModel = localAI.configuredModelName
            } else if localAI.selectableInstalledModels.contains(where: { $0.name == selectedInstalledModel }) {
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
            || localAI.selectableInstalledModels.contains(where: { $0.name == selectedInstalledModel })
    }

    private var setupHeight: CGFloat {
        min(760, max(620, (NSScreen.main?.visibleFrame.height ?? 840) - 80))
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = projectFolder
        panel.message = "Choose where Framewise should save new projects"
        panel.beginFramewiseSheet { response in
            if response == .OK, let url = panel.url { projectFolder = url }
        }
    }

    private func modelLabel(_ model: LocalAIModel) -> String {
        let label = LocalAIModelMemoryPolicy.downloadCatalog.first(where: { $0.name.caseInsensitiveCompare(model.name) == .orderedSame })?.displayName
            ?? model.name.replacingOccurrences(of: ":", with: " · ")
        guard model.sizeBytes > 0 else { return label }
        return "\(label) · \(ByteCountFormatter.string(fromByteCount: model.sizeBytes, countStyle: .file))"
    }
}
