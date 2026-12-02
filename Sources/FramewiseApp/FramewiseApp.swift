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
                       let recent = library.projects.first {
                        store.openProject(at: recent.url)
                    } else if !completedFirstRunSetup && !store.isInWorkspace {
                        showFirstRunSetup = true
                    }
                }
                .onChange(of: store.projectURL) { _, url in
                    if let url { library.record(url) }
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
                    if activeWorkspacePage == .edit {
                        Toggle("AI Mentor", isOn: $showAssistant)
                            .keyboardShortcut("3", modifiers: [.command, .option])
                    }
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
        if panel.runModal() == .OK, let url = panel.url { store.openProject(at: url) }
    }

    private func saveProject() {
        if store.projectURL != nil {
            store.saveProject()
            if let url = store.projectURL { library.record(url) }
            return
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = store.project.name
        panel.allowedContentTypes = [.framewiseProject]
        panel.directoryURL = library.defaultProjectFolderURL
        if panel.runModal() == .OK, let url = panel.url {
            store.saveProject(to: url)
            library.record(url)
        }
    }

    private func exportFCPXML() {
        let panel = NSSavePanel()
        panel.title = "Export FCPXML Interchange"
        panel.nameFieldStringValue = "\(store.project.name).fcpxml"
        panel.allowedContentTypes = [UTType(filenameExtension: "fcpxml") ?? .xml]
        panel.message = "Create an editable timeline XML and a separate SRT when captions are present. Source media stays in place."
        panel.directoryURL = library.defaultProjectFolderURL
        if panel.runModal() == .OK, let url = panel.url { store.exportFCPXML(to: url) }
    }
}

private struct FramewisePreferencesView: View {
    @State private var library = RecentProjectsLibrary()
    @State private var showsLocalAISetup = false
    @AppStorage("Framewise.OpenLastProject") private var openLastProject = false
    @AppStorage("Framewise.Timeline.snappingEnabled") private var snappingEnabled = true
    @AppStorage("Framewise.Timeline.pixelsPerSecond") private var pixelsPerSecond = 18.0
    @AppStorage("Framewise.Project.defaultFrameRate") private var defaultFrameRate = "25"
    @AppStorage("Framewise.AI.selectedModel") private var selectedModel = ""
    @AppStorage("Framewise.AI.qualityPreset") private var qualityPreset = EditorialQualityPreset.balanced.rawValue
    @AppStorage("Framewise.AI.contextWindow") private var contextWindow = 0
    @AppStorage("Framewise.AI.inferenceTokenBudget") private var inferenceTokenBudget = 0
    @AppStorage("Framewise.AI.deepEditorialReasoning") private var deepReasoning = false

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
        TabView {
            generalSettings
                .tabItem { Label("General", systemImage: "gearshape") }
            editingSettings
                .tabItem { Label("Editing", systemImage: "timeline.selection") }
            aiSettings
                .tabItem { Label("Local AI", systemImage: "sparkles") }
        }
        .frame(width: 620, height: 460)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showsLocalAISetup) {
            LocalAISetupSheet { _ in }
        }
    }

    private var generalSettings: some View {
        Form {
            Section("Projects") {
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
                LabeledContent("Recovery", value: "Automatic project recovery is on")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(18)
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
        .padding(18)
    }

    private var aiSettings: some View {
        Form {
            Section("Model") {
                LabeledContent("Current model", value: modelLabel)
                Button("Configure Local AI…") { showsLocalAISetup = true }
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
                }
                Text("Model choice, planning budgets, and review depth apply to the existing local editing workflow.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .padding(18)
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
        if panel.runModal() == .OK, let url = panel.url {
            library.setDefaultProjectFolder(url)
        }
    }
}
