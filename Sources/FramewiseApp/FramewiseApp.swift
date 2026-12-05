import SwiftUI
import UniformTypeIdentifiers
import FramewiseCore

@main
struct FramewiseApp: App {
    @State private var store = EditorStore()
    @State private var library = RecentProjectsLibrary()
    @State private var showFirstRunSetup = false
    @AppStorage("Framewise.Library.newProjectRequested") private var newProjectRequested = false
    @State private var shouldOpenNewProjectAfterClose = false
    @AppStorage("Framewise.Setup.completed") private var completedFirstRunSetup = false
    @AppStorage("Framewise.OpenLastProject") private var openLastProject = false
    @State private var checkedStartupRestore = false
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("Framewise.Workspace.showMediaBrowser") private var showMediaBrowser = true
    @AppStorage("Framewise.Workspace.inspectorVisible") private var showInspector = true
    @AppStorage("Framewise.Workspace.assistantVisible") private var showAssistant = false
    @AppStorage("Framewise.Workspace.viewerLayout") private var viewerLayout = "program"
    @AppStorage("Framewise.Workspace.page") private var workspacePage = EditorWorkspacePage.edit.rawValue

    private var activeWorkspacePage: EditorWorkspacePage {
        EditorWorkspacePage(rawValue: workspacePage) ?? .edit
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if store.isInWorkspace {
                    EditorWorkspace(store: store)
                } else {
                    ProjectLibraryView(store: store, library: library)
                }
            }
                .frame(minWidth: store.isInWorkspace ? 1_280 : 1_000, minHeight: store.isInWorkspace ? 760 : 680)
                .background(FramewiseStudioPalette.canvas)
                .tint(FramewiseStudioPalette.accent)
                .preferredColorScheme(.dark)
                .sheet(isPresented: $showFirstRunSetup) {
                    FirstRunSetupView(library: library) {
                        completedFirstRunSetup = true
                        showFirstRunSetup = false
                    }
                }
                .onAppear {
                    guard !checkedStartupRestore else { return }
                    checkedStartupRestore = true
                    if completedFirstRunSetup && openLastProject,
                       let recent = library.projects.first,
                       let bookmark = recent.projectBookmark {
                        store.openProject(at: recent.url, bookmark: bookmark)
                    } else if !completedFirstRunSetup && !store.isInWorkspace {
                        showFirstRunSetup = true
                    }
                }
                .onChange(of: store.projectURL) { _, url in
                    if let url { library.record(url, project: store.project) }
                }
                .onChange(of: store.isInWorkspace) { wasInWorkspace, isInWorkspace in
                    guard wasInWorkspace, !isInWorkspace, shouldOpenNewProjectAfterClose else { return }
                    shouldOpenNewProjectAfterClose = false
                    newProjectRequested = true
                }
                .onChange(of: store.hasPendingProjectAction) { wasPending, isPending in
                    guard wasPending, !isPending, store.isInWorkspace else { return }
                    shouldOpenNewProjectAfterClose = false
                }
                .onOpenURL { url in
                    store.openProject(at: url)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active { store.writeRecoveryCheckpoint() }
                }
        }
        .defaultSize(width: 1_680, height: 1_000)
        .windowToolbarStyle(.unifiedCompact)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Project…") {
                    if store.isInWorkspace {
                        shouldOpenNewProjectAfterClose = true
                        store.closeProjectToLibrary()
                    } else {
                        newProjectRequested = true
                    }
                }
                    .keyboardShortcut("n", modifiers: .command)
                Button("Close Project to Library") { store.closeProjectToLibrary() }
                    .keyboardShortcut("w", modifiers: [.command, .shift])
                Button("Open Project…") { openProject() }
                    .keyboardShortcut("o", modifiers: .command)
            }
            CommandGroup(replacing: .saveItem) {
                Button("Save Project") { saveProject() }
                    .keyboardShortcut("s", modifiers: .command)
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { store.undo() }
                    .keyboardShortcut("z", modifiers: .command)
                    .disabled(!store.canUndo)
                Button("Redo") { store.redo() }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(!store.canRedo)
            }
            CommandMenu("Interchange") {
                Button("Export FCPXML 1.10 with SRT…") { exportFCPXML() }
                    .keyboardShortcut("x", modifiers: [.command, .shift])
                    .disabled(store.isBusy || store.project.clips.isEmpty)
            }
            CommandMenu("Workspace") {
                Button("Media Workspace") { workspacePage = EditorWorkspacePage.media.rawValue }
                    .keyboardShortcut("1", modifiers: [.command, .shift])
                Button("Cut Workspace") { workspacePage = EditorWorkspacePage.cut.rawValue }
                    .keyboardShortcut("2", modifiers: [.command, .shift])
                Button("Edit Workspace") { workspacePage = EditorWorkspacePage.edit.rawValue }
                    .keyboardShortcut("3", modifiers: [.command, .shift])
                Button("Color Workspace") { workspacePage = EditorWorkspacePage.color.rawValue }
                    .keyboardShortcut("4", modifiers: [.command, .shift])
                Button("Audio Workspace") { workspacePage = EditorWorkspacePage.audio.rawValue }
                    .keyboardShortcut("5", modifiers: [.command, .shift])
                Button("Deliver Workspace") { workspacePage = EditorWorkspacePage.deliver.rawValue }
                    .keyboardShortcut("6", modifiers: [.command, .shift])
                Divider()
                if store.isInWorkspace {
                    Divider()
                    if activeWorkspacePage != .deliver {
                        Toggle(
                            activeWorkspacePage == .color ? "Shot Browser" :
                                (activeWorkspacePage == .audio ? "Track Mixer" : "Media Browser"),
                            isOn: $showMediaBrowser
                        )
                        .keyboardShortcut("1", modifiers: [.command, .option])
                    }
                    if activeWorkspacePage != .cut {
                        Toggle(
                            activeWorkspacePage == .media ? "Metadata" :
                                (activeWorkspacePage == .color ? "Grade" :
                                    (activeWorkspacePage == .deliver ? "Export Summary" : "Inspector")),
                            isOn: $showInspector
                        )
                        .keyboardShortcut("2", modifiers: [.command, .option])
                    }
                    Toggle("AI Mentor", isOn: $showAssistant)
                        .keyboardShortcut("3", modifiers: [.command, .option])
                    Divider()
                    Picker("Viewer", selection: $viewerLayout) {
                        Text("Source").tag("source")
                        Text("Program").tag("program")
                        Text("Compare").tag("compare")
                    }
                }
            }
            CommandMenu("Timeline") {
                Button(viewerLayout == "source"
                       ? (store.sourcePlayer.timeControlStatus == .playing ? "Pause Source Clip" : "Play Source Clip")
                       : (store.programPlayer.timeControlStatus == .playing ? "Pause Playback" : "Play Timeline")) {
                    if viewerLayout == "source" { store.toggleSourcePlayback() }
                    else { store.toggleProgramPlayback() }
                }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(viewerLayout == "source" ? store.selectedAsset == nil : store.project.durationFrames == 0)

                Divider()

                Button("Previous Frame") { store.stepPlayhead(byFrames: -1) }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                    .disabled(store.project.durationFrames == 0)
                Button("Next Frame") { store.stepPlayhead(byFrames: 1) }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                    .disabled(store.project.durationFrames == 0)

                Divider()

                Button("Add Marker at Playhead") { store.addTimelineMarker() }
                    .keyboardShortcut("m", modifiers: .option)
                    .disabled(store.isBusy)
                Button("Previous Marker") { store.jumpToPreviousMarker() }
                    .disabled(!store.canJumpToPreviousMarker)
                Button("Next Marker") { store.jumpToNextMarker() }
                    .disabled(!store.canJumpToNextMarker)

                Divider()

                Button("Split Clip at Playhead") { store.splitSelectedClip() }
                    .keyboardShortcut("b", modifiers: .command)
                    .disabled(!store.canSplitSelectedClipAtPlayhead)
                Button("Delete Selected Clip") { store.deleteSelectedClip() }
                    .keyboardShortcut(.delete, modifiers: [])
                    .disabled(store.selectedClipID == nil)
            }
        }

        Settings {
            FramewisePreferencesView()
        }
    }

    private func openProject() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.framewiseProject]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = "Open a Framewise project file"
        panel.beginFramewiseSheet { response in
            if response == .OK, let url = panel.url { store.openProject(at: url) }
        }
    }

    private func saveProject() {
        if store.projectURL != nil {
            store.saveProject()
            if let url = store.projectURL { library.record(url, project: store.project) }
            return
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = store.project.name
        panel.allowedContentTypes = [.framewiseProject]
        panel.directoryURL = library.defaultProjectFolderURL
        panel.beginFramewiseSheet { response in
            if response == .OK, let url = panel.url {
                store.saveProject(to: url)
                library.record(url, project: store.project)
            }
        }
    }

    private func exportFCPXML() {
        let panel = NSSavePanel()
        panel.title = "Export FCPXML Interchange"
        panel.nameFieldStringValue = "\(store.project.name).fcpxml"
        panel.allowedContentTypes = [UTType(filenameExtension: "fcpxml") ?? .xml]
        panel.message = "Create an editable timeline XML and a separate SRT when captions are present. Source media stays in place."
        panel.directoryURL = library.defaultProjectFolderURL
        panel.beginFramewiseSheet { response in
            if response == .OK, let url = panel.url { store.exportFCPXML(to: url) }
        }
    }
}

private struct FramewisePreferencesView: View {
    @State private var library = RecentProjectsLibrary()
    @State private var showsLocalAISetup = false
    @State private var selectedSection = PreferencesSection.projects
    @AppStorage("Framewise.OpenLastProject") private var openLastProject = false
    @AppStorage("Framewise.Timeline.snappingEnabled") private var snappingEnabled = true
    @AppStorage("Framewise.Timeline.pixelsPerSecond") private var pixelsPerSecond = 18.0
    @AppStorage("Framewise.Project.defaultFrameRate") private var defaultFrameRate = "25"
    @AppStorage("Framewise.AI.selectedModel") private var selectedModel = ""
    @AppStorage("Framewise.AI.selectedVisionModel") private var selectedVisionModel = ""
    @AppStorage("Framewise.AI.mentorResponseStyle") private var mentorResponseStyle = EditingMentorResponseStyle.guided.rawValue
    @AppStorage("Framewise.AI.qualityPreset") private var qualityPreset = EditorialQualityPreset.balanced.rawValue
    @AppStorage("Framewise.AI.contextWindow") private var contextWindow = 0
    @AppStorage("Framewise.AI.inferenceTokenBudget") private var inferenceTokenBudget = 0
    @AppStorage("Framewise.AI.deepEditorialReasoning") private var deepReasoning = false
    @State private var installedLocalModels: [LocalAIModel] = []
    @State private var localModelStatus = ""
    @State private var isRefreshingLocalModels = false
    private let localModelProvider = OllamaCreativePlanProvider()

    private enum PreferencesSection: String, CaseIterable, Identifiable {
        case projects = "Projects"
        case editing = "Editing"
        case localAI = "Local AI"

        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .projects: "folder"
            case .editing: "timeline.selection"
            case .localAI: "cpu"
            }
        }

        var subtitle: String {
            switch self {
            case .projects: "Project location and startup"
            case .editing: "Timeline and sequence defaults"
            case .localAI: "Model, quality and performance"
            }
        }
    }

    private var projectFolderLabel: String {
        (library.defaultProjectFolderURL
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies/Framewise Projects", isDirectory: true))
            .abbreviatedPath
    }

    private var modelLabel: String {
        guard !selectedModel.isEmpty else { return "No local model selected" }
        return LocalAIModelMemoryPolicy.downloadCatalog.first(where: {
            $0.name.caseInsensitiveCompare(selectedModel) == .orderedSame
        })?.displayName ?? selectedModel
    }

    var body: some View {
        HStack(spacing: 0) {
            preferencesSidebar
            Rectangle()
                .fill(FramewiseStudioPalette.separator)
                .frame(width: 1)

            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(selectedSection.rawValue)
                            .font(.system(size: 18, weight: .semibold))
                        Text(selectedSection.subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 24)
                .frame(height: 66)
                .background(FramewiseStudioPalette.chrome)

                Rectangle()
                    .fill(FramewiseStudioPalette.separator)
                    .frame(height: 1)

                settingsContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 760, minHeight: 520)
        .preferredColorScheme(.dark)
        .background(FramewiseStudioPalette.canvas)
        .sheet(isPresented: $showsLocalAISetup) {
            LocalAISetupSheet { _ in }
        }
        .task(id: selectedSection) {
            guard selectedSection == .localAI, installedLocalModels.isEmpty else { return }
            await refreshLocalModels()
        }
    }

    private var preferencesSidebar: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("PREFERENCES")
                .font(.system(size: 10, weight: .bold))
                .tracking(0.9)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.bottom, 8)

            ForEach(PreferencesSection.allCases) { section in
                let isSelected = selectedSection == section
                Button {
                    selectedSection = section
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: section.symbol)
                            .font(.system(size: 13, weight: .medium))
                            .frame(width: 20)
                        Text(section.rawValue)
                            .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(isSelected ? FramewiseStudioPalette.accent : Color.primary.opacity(0.78))
                    .padding(.horizontal, 10)
                    .frame(height: 34)
                    .background(isSelected ? FramewiseStudioPalette.raisedPanel : .clear, in: RoundedRectangle(cornerRadius: 5))
                    .overlay(alignment: .leading) {
                        if isSelected {
                            Capsule()
                                .fill(FramewiseStudioPalette.accent)
                                .frame(width: 2, height: 19)
                                .padding(.leading, 2)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityLabel(section.rawValue)
                .help(section.subtitle)
            }

            Spacer(minLength: 20)
            Label("Changes apply immediately", systemImage: "checkmark.circle")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 9)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 19)
        .frame(width: 190)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(FramewiseStudioPalette.panel)
    }

    @ViewBuilder
    private var settingsContent: some View {
        switch selectedSection {
        case .projects:
            generalSettings
        case .editing:
            editingSettings
        case .localAI:
            aiSettings
        }
    }

    private var generalSettings: some View {
        Form {
            Section("Project library") {
                LabeledContent("Default project folder") {
                    HStack(spacing: 10) {
                        Text(projectFolderLabel)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Button("Choose…", action: chooseProjectFolder)
                    }
                }
                Toggle("Reopen the last project when Framewise starts", isOn: $openLastProject)
                LabeledContent {
                    Label("On", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } label: {
                    Text("Automatic recovery")
                }
            }
            Section {
                Label("Projects and original footage stay on this Mac.", systemImage: "lock.shield")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }

    private var editingSettings: some View {
        Form {
            Section("Timeline") {
                Toggle("Snap clips to the playhead and neighboring edits", isOn: $snappingEnabled)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Timeline zoom")
                        Spacer()
                        Text("\(Int(pixelsPerSecond.rounded())) px/s")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $pixelsPerSecond, in: 1...72, step: 1)
                        .accessibilityLabel("Timeline zoom")
                }
                Picker("Default project frame rate", selection: $defaultFrameRate) {
                    Text("24 fps · Film").tag("24")
                    Text("25 fps · PAL").tag("25")
                    Text("29.97 fps · NTSC").tag("29.97")
                    Text("30 fps").tag("30")
                }
            }
            Section {
                Text("Timeline zoom and snapping update the editing workspace immediately. The frame rate is used when creating the next project.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }

    private var aiSettings: some View {
        Form {
            Section("Model") {
                if installedLocalModels.isEmpty {
                    Text(localModelStatus.isEmpty ? "Checking for installed local models…" : localModelStatus)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                } else {
                    Picker("Chat model", selection: $selectedModel) {
                        ForEach(installedLocalModels) { model in
                            Text("\(model.name) · \(ByteCountFormatter.string(fromByteCount: model.sizeBytes, countStyle: .file))")
                                .tag(model.name)
                        }
                    }
                    Picker("Visual review model", selection: $selectedVisionModel) {
                        Text("Use chat model if it supports vision").tag("")
                        ForEach(LocalAIModelMemoryPolicy.visionModelsAvailableOnThisMac(
                            from: installedLocalModels,
                            hardware: .current,
                            contextTokens: 4_096
                        )) { model in
                            Text(model.name).tag(model.name)
                        }
                    }
                }
                HStack {
                    Button(isRefreshingLocalModels ? "Checking…" : "Refresh Installed Models") {
                        Task { await refreshLocalModels() }
                    }
                    .disabled(isRefreshingLocalModels)
                    Button("Configure or Install…") { showsLocalAISetup = true }
                }
                if !localModelStatus.isEmpty, !installedLocalModels.isEmpty {
                    Text(localModelStatus)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Text("Choose an installed model or set one up for this Mac. Local AI is optional; manual editing remains available.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section("Editing quality") {
                Picker("Quality preset", selection: $qualityPreset) {
                    ForEach(EditorialQualityPreset.allCases) { preset in
                        Text(preset.title).tag(preset.rawValue)
                    }
                }
                Picker("Mentor explanation style", selection: $mentorResponseStyle) {
                    ForEach(EditingMentorResponseStyle.allCases) { style in
                        Text(style.title).tag(style.rawValue)
                    }
                }
                DisclosureGroup("Advanced performance settings") {
                    Picker("Context window", selection: $contextWindow) {
                        Text("Automatic").tag(0)
                        Text("8K").tag(8_192)
                        Text("16K").tag(16_384)
                        Text("32K").tag(32_768)
                        Text("64K").tag(65_536)
                        Text("128K").tag(131_072)
                    }
                    Picker("Generation budget", selection: $inferenceTokenBudget) {
                        Text("Preset default").tag(0)
                        Text("1K tokens").tag(1_024)
                        Text("2K tokens").tag(2_048)
                        Text("4K tokens").tag(4_096)
                        Text("8K tokens").tag(8_192)
                        Text("16K tokens").tag(16_384)
                    }
                    Toggle("Deeper editorial reasoning", isOn: $deepReasoning)
                        .help("Used only when the selected model supports a separate reasoning mode.")
                }
                Text("Model choice, planning budgets, and review depth apply to the existing local editing workflow.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }

    @MainActor
    private func refreshLocalModels() async {
        isRefreshingLocalModels = true
        defer { isRefreshingLocalModels = false }
        do {
            installedLocalModels = try await localModelProvider.availableModels()
            if !installedLocalModels.contains(where: { $0.name == selectedModel }) {
                selectedModel = LocalAIModelMemoryPolicy.recommendedInstalledModelForSetup(
                    from: installedLocalModels,
                    hardware: .current
                )?.name ?? installedLocalModels.first?.name ?? ""
            }
            if !installedLocalModels.contains(where: { $0.name == selectedVisionModel && $0.supportsVision }) {
                selectedVisionModel = ""
            }
            localModelStatus = installedLocalModels.isEmpty
                ? "Ollama is running, but no models are installed yet."
                : "\(installedLocalModels.count) model\(installedLocalModels.count == 1 ? "" : "s") available on this Mac."
        } catch {
            installedLocalModels = []
            localModelStatus = "Ollama is not available. Start it or use Configure or Install."
        }
    }

    private func chooseProjectFolder() {
        let panel = NSOpenPanel()
        panel.title = "Default Project Folder"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = library.defaultProjectFolderURL
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies", isDirectory: true)
        panel.message = "Choose where Framewise should save new projects"
        panel.beginFramewiseSheet { response in
            if response == .OK, let url = panel.url {
                library.setDefaultProjectFolder(url)
            }
        }
    }
}
