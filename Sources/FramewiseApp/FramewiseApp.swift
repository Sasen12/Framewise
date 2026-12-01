import SwiftUI
import UniformTypeIdentifiers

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
                Toggle("Media Browser", isOn: $showMediaBrowser)
                    .keyboardShortcut("1", modifiers: [.command, .option])
                Toggle("Inspector", isOn: $showInspector)
                    .keyboardShortcut("2", modifiers: [.command, .option])
                Toggle("AI Assistant", isOn: $showAssistant)
                    .keyboardShortcut("3", modifiers: [.command, .option])
                Divider()
                Picker("Viewer", selection: $viewerLayout) {
                    Text("Source").tag("source")
                    Text("Program").tag("program")
                    Text("Compare").tag("compare")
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
