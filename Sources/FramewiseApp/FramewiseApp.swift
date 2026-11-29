import SwiftUI
import UniformTypeIdentifiers

@main
struct FramewiseApp: App {
    @State private var store = EditorStore()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("Framewise.Workspace.showMediaBrowser") private var showMediaBrowser = true
    @AppStorage("Framewise.Workspace.rightPanel") private var rightPanelRawValue = WorkspaceRightPanel.inspector.rawValue
    @AppStorage("Framewise.Workspace.viewerLayout") private var viewerLayout = "program"

    var body: some Scene {
        WindowGroup {
            EditorWorkspace(store: store)
                .frame(minWidth: 1_280, minHeight: 760)
                .preferredColorScheme(.dark)
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active { store.writeRecoveryCheckpoint() }
                }
        }
        .defaultSize(width: 1_680, height: 1_000)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Project") { store.newProject() }
                    .keyboardShortcut("n", modifiers: .command)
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
                Toggle("Media Browser", isOn: $showMediaBrowser)
                    .keyboardShortcut("1", modifiers: [.command, .option])
                Toggle("Inspector", isOn: WorkspaceRightPanel.inspector.visibility(in: $rightPanelRawValue))
                    .keyboardShortcut("2", modifiers: [.command, .option])
                Toggle("AI Assistant", isOn: WorkspaceRightPanel.assistant.visibility(in: $rightPanelRawValue))
                    .keyboardShortcut("3", modifiers: [.command, .option])
                Divider()
                Picker("Viewer", selection: $viewerLayout) {
                    Text("Source").tag("source")
                    Text("Program").tag("program")
                    Text("Compare").tag("compare")
                }
            }
            CommandMenu("Timeline") {
                Button(store.programPlayer.timeControlStatus == .playing ? "Pause Playback" : "Play Timeline") {
                    store.toggleProgramPlayback()
                }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(store.project.durationFrames == 0)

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
        if store.projectURL != nil { store.saveProject(); return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = store.project.name
        panel.allowedContentTypes = [.framewiseProject]
        if panel.runModal() == .OK, let url = panel.url { store.saveProject(to: url) }
    }

    private func exportFCPXML() {
        let panel = NSSavePanel()
        panel.title = "Export FCPXML Interchange"
        panel.nameFieldStringValue = "\(store.project.name).fcpxml"
        panel.allowedContentTypes = [UTType(filenameExtension: "fcpxml") ?? .xml]
        panel.message = "Create an editable timeline XML and a separate SRT when captions are present. Source media stays in place."
        if panel.runModal() == .OK, let url = panel.url { store.exportFCPXML(to: url) }
    }
}
