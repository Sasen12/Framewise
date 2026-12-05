import AVKit
import AppKit
import FramewiseCore
import QuartzCore
import SwiftUI
import UniformTypeIdentifiers

struct EditorWorkspace: View {
    @Bindable var store: EditorStore
    @State private var recoveryPromptDismissed = false
    @AppStorage("Framewise.Workspace.mediaPanelWidth") private var mediaPanelWidth = 420.0
    @AppStorage("Framewise.Workspace.inspectorPanelWidth") private var inspectorPanelWidth = 400.0
    @AppStorage("Framewise.Workspace.assistantPanelWidth") private var assistantPanelWidth = 336.0
    @AppStorage("Framewise.Workspace.sourceMonitorFraction") private var sourceMonitorFraction = 0.5
    @AppStorage("Framewise.Workspace.timelinePanelHeight") private var timelinePanelHeight = 330.0
    @AppStorage("Framewise.Workspace.resolvePanelGeometryV1") private var resolvePanelGeometryV1 = false
    @AppStorage("Framewise.Workspace.viewerLayout") private var viewerLayoutRawValue = ViewerLayoutMode.program.rawValue
    @AppStorage("Framewise.Workspace.page") private var workspacePageRawValue = EditorWorkspacePage.edit.rawValue
    @AppStorage("Framewise.Workspace.inspectorSection") private var inspectorSectionRawValue = "clip"
    @AppStorage("Framewise.Workspace.showMediaBrowser") private var showMediaBrowser = true
    @AppStorage("Framewise.Workspace.inspectorVisible") private var showInspector = true
    @AppStorage("Framewise.Workspace.assistantVisible") private var showAssistant = false
    @AppStorage("Framewise.Workspace.rightPanelsV2Migrated") private var rightPanelsV2Migrated = false
    @AppStorage("Framewise.Workspace.rightPanel") private var legacyRightPanelRawValue = WorkspaceRightPanel.inspector.rawValue
    @AppStorage("Framewise.Workspace.showInspector") private var legacyShowInspector = true
    @AppStorage("Framewise.Workspace.showAssistant") private var legacyShowAssistant = false
    @State private var creativeAssistantSession = CreativeAssistantSession()
    @State private var showsExportSettings = false

    private var viewerLayout: ViewerLayoutMode {
        ViewerLayoutMode(rawValue: viewerLayoutRawValue) ?? .program
    }

    private var workspacePage: EditorWorkspacePage {
        EditorWorkspacePage(rawValue: workspacePageRawValue) ?? .edit
    }

    private var primaryPanelTitle: String {
        switch workspacePage {
        case .media, .cut, .edit: "Media"
        case .color: "Shots"
        case .audio: "Tracks"
        case .deliver: "Media"
        }
    }

    private var primaryPanelSymbol: String {
        switch workspacePage {
        case .media, .cut, .edit: "square.grid.2x2"
        case .color: "film"
        case .audio: "waveform.path"
        case .deliver: "square.grid.2x2"
        }
    }

    private var secondaryPanelTitle: String {
        switch workspacePage {
        case .media: "Metadata"
        case .cut, .edit, .audio: "Inspector"
        case .color: "Grade"
        case .deliver: "Export Summary"
        }
    }

    var body: some View {
        FramewiseStudioShell(
            store: store,
            pageRawValue: $workspacePageRawValue,
            showMediaBrowser: $showMediaBrowser,
            showInspector: $showInspector,
            showAssistant: $showAssistant,
            mediaPanelWidth: $mediaPanelWidth,
            inspectorPanelWidth: $inspectorPanelWidth,
            assistantPanelWidth: $assistantPanelWidth,
            timelinePanelHeight: $timelinePanelHeight,
            assistantSession: creativeAssistantSession,
            onCloseProject: { store.closeProjectToLibrary() },
            onImportMedia: importMedia,
            onImportCaptions: importCaptions,
            onExport: { showsExportSettings = true }
        )
        .background(FramewiseStudioPalette.canvas)
        .onAppear {
            migrateRightPanelPreference()
            migrateResolvePanelGeometry()
            applyWorkspaceDefaults(workspacePage)
        }
        .onChange(of: workspacePageRawValue) { _, rawValue in
            applyWorkspaceDefaults(EditorWorkspacePage(rawValue: rawValue) ?? .edit)
        }
        .onChange(of: store.selectedClipID) { _, selectedID in
            if selectedID != nil { showProgramForTimelineSelection() }
        }
        .onChange(of: store.selectedTitleID) { _, selectedID in
            if selectedID != nil { showProgramForTimelineSelection() }
        }
        .onChange(of: store.selectedCaptionID) { _, selectedID in
            if selectedID != nil { showProgramForTimelineSelection() }
        }
        .alert(
            store.fcpxmlExportReport != nil
                ? "FCPXML Export Complete"
                : (store.recoveryCandidate != nil
                    ? "Recover previous session?"
                    : (store.errorMessage != nil
                        ? "Framewise"
                        : (store.pendingFrameRateMismatch?.canMatch == true
                            ? "Match project frame rate?"
                            : "Frame rate mismatch"))),
            isPresented: Binding(
                get: {
                    store.fcpxmlExportReport != nil
                        || (store.recoveryCandidate != nil && !recoveryPromptDismissed)
                        || (store.errorMessage != nil && !showsExportSettings)
                        || store.pendingFrameRateMismatch != nil
                },
                set: {
                    if !$0 {
                        if store.fcpxmlExportReport != nil { store.dismissFCPXMLExportReport() }
                        else if store.recoveryCandidate != nil { recoveryPromptDismissed = true }
                        else if store.errorMessage != nil { store.errorMessage = nil }
                        else { store.dismissFrameRateMismatch() }
                    }
                }
            )
        ) {
            if store.fcpxmlExportReport != nil {
                Button("Done") { store.dismissFCPXMLExportReport() }
            } else if store.recoveryCandidate != nil {
                Button("Recover") { store.restoreRecovery(); recoveryPromptDismissed = true }
                Button("Discard checkpoint", role: .destructive) { store.discardRecovery(); recoveryPromptDismissed = true }
            } else if store.errorMessage != nil {
                Button("OK", role: .cancel) { store.errorMessage = nil }
            } else if let prompt = store.pendingFrameRateMismatch {
                Button("Keep \(prompt.projectRate.displayName)", role: .cancel) {
                    store.resolveFrameRateMismatch(matchSource: false)
                }
                if prompt.canMatch {
                    Button("Match clip (\(prompt.sourceRate.displayName))") {
                        store.resolveFrameRateMismatch(matchSource: true)
                    }
                }
            }
        } message: {
            if let report = store.fcpxmlExportReport {
                Text(report.summary)
            } else if let candidate = store.recoveryCandidate, !recoveryPromptDismissed {
                Text("Framewise found an automatically saved copy of \(candidate.name). You can recover it now and save it as a project file.")
            } else if store.errorMessage != nil {
                Text(store.errorMessage ?? "")
            } else if let prompt = store.pendingFrameRateMismatch {
                let comparison = "This clip is \(prompt.sourceRate.displayName). Your project is \(prompt.projectRate.displayName)."
                if prompt.canMatch {
                    Text("\(comparison) Choose whether to keep the project rate or match this clip. The footage stays in the Media Pool and is not added to the timeline.")
                } else {
                    Text("\(comparison) Framewise cannot safely match this rate yet, so the project rate will stay unchanged. The footage stays in the Media Pool and is not added to the timeline.")
                }
            }
        }
        .confirmationDialog("Save changes before continuing?", isPresented: Binding(
            get: { store.hasPendingProjectAction },
            set: { if !$0 { store.cancelPendingProjectAction() } }
        ), titleVisibility: .visible) {
            Button("Save") { saveProject() }
            Button("Discard Changes", role: .destructive) { store.discardPendingProjectChanges() }
            Button("Cancel", role: .cancel) { store.cancelPendingProjectAction() }
        } message: {
            Text("Discarding removes these unsaved changes and their recovery checkpoint.")
        }
        .sheet(isPresented: $showsExportSettings) {
            ExportSettingsSheet(store: store, onOpenMedia: openMediaWorkspaceForRelink)
        }
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button { store.closeProjectToLibrary() } label: {
                    Label("Projects", systemImage: "folder")
                }
                .help("Return to the project library · ⇧⌘W")
                .accessibilityLabel("Project Library")

                if workspacePage != .deliver {
                    Toggle(isOn: $showMediaBrowser) {
                        Label(primaryPanelTitle, systemImage: primaryPanelSymbol)
                    }
                    .help("Show or hide the \(primaryPanelTitle.lowercased()) panel · ⌘⌥1")
                }

                if workspacePage != .cut {
                    Toggle(isOn: $showInspector) {
                        Label(secondaryPanelTitle, systemImage: "slider.horizontal.3")
                    }
                    .help("Show or hide the \(secondaryPanelTitle.lowercased()) panel · ⌘⌥2")
                }
            }

            ToolbarItem(placement: .principal) {
                Text(store.project.name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .accessibilityLabel("Project \(store.project.name)")
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Menu {
                    Button("Import Media…", systemImage: "film.badge.plus") { importMedia() }
                        .disabled(store.isBusy)
                    Button("Import Captions…", systemImage: "captions.bubble") { importCaptions() }
                } label: {
                    Label("Import", systemImage: "plus")
                }
                .help("Import video, audio or captions")

                Button { saveProject() } label: {
                    Label("Save", systemImage: "square.and.arrow.down")
                }
                .keyboardShortcut("s", modifiers: .command)
                .help("Save project")

                Button { showsExportSettings = true } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                }
                .disabled(store.isBusy || store.project.clips.isEmpty || hasUnavailableProgramMedia)
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .help(hasUnavailableProgramMedia
                    ? "Relink unavailable media before exporting"
                    : "Export finished video")

                if workspacePage == .edit {
                    Toggle(isOn: $showAssistant) {
                        Label("AI Mentor", systemImage: "sparkles")
                    }
                    .help("Show or hide the contextual AI Mentor · ⌘⌥3")
                }
            }
        }
        .toolbarBackground(FramewiseStudioPalette.chrome, for: .windowToolbar)
        .toolbarColorScheme(.dark, for: .windowToolbar)
    }

    private var editWorkspace: some View {
        GeometryReader { geometry in
            let statusHeight: CGFloat = 25
            let dividerHeight: CGFloat = 8
            let minimumUpperHeight: CGFloat = 270
            let maximumTimelineHeight = max(220, geometry.size.height - statusHeight - dividerHeight - minimumUpperHeight - 1)
            let visibleTimelineHeight = min(max(220, CGFloat(timelinePanelHeight)), maximumTimelineHeight)

            VStack(spacing: 0) {
                upperWorkspace
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(FramewiseStudioPalette.canvas)

                WorkspaceResizeHandle(axis: .vertical, initialValue: visibleTimelineHeight) { proposedHeight in
                    timelinePanelHeight = Double(min(max(220, proposedHeight), maximumTimelineHeight))
                }

                TimelinePanel(store: store)
                    .frame(maxWidth: .infinity)
                    .frame(height: visibleTimelineHeight)

                Divider()
                statusBar.frame(height: statusHeight)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var workspacePageNavigation: some View {
        HStack(spacing: 0) {
            Button { store.closeProjectToLibrary() } label: {
                HStack(spacing: 9) {
                    Image(systemName: "film.stack")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(FramewiseStudioPalette.accent)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.project.name)
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text("PROJECT MANAGER")
                            .font(.system(size: 8, weight: .semibold))
                            .tracking(0.8)
                            .foregroundStyle(.tertiary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.leading, 15)
                .padding(.trailing, 12)
                .frame(width: 230, height: 62, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Return to Project Manager · ⇧⌘W")
            .accessibilityLabel("Project Manager, current project \(store.project.name)")

            Rectangle()
                .fill(FramewiseStudioPalette.separator)
                .frame(width: 1, height: 34)

            Spacer(minLength: 12)

            HStack(spacing: 3) {
                ForEach(EditorWorkspacePage.allCases) { page in
                    let isSelected = page == workspacePage
                    WorkspacePageNavigationButton(page: page, isSelected: isSelected) {
                        workspacePageRawValue = page.rawValue
                    }
                }
            }
            .padding(.horizontal, 10)

            Spacer(minLength: 12)

            HStack(spacing: 8) {
                Circle()
                    .fill(store.isBusy || hasUnavailableProgramMedia ? Color.orange : FramewiseStudioPalette.accent)
                    .frame(width: 7, height: 7)
                Text(workspaceNavigationStatusMessage)
                    .lineLimit(1)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(hasUnavailableProgramMedia && !store.isBusy ? Color.orange : Color.secondary)
                Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1, height: 24)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(Int(store.project.frameRate.framesPerSecond.rounded())) fps")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                    Text(formatTime(Double(store.project.durationFrames) / store.project.frameRate.framesPerSecond))
                        .font(.system(size: 9, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(width: 220, alignment: .trailing)
            .padding(.trailing, 16)
        }
        .frame(minHeight: 62, maxHeight: 62)
        .layoutPriority(1)
        .background(FramewiseStudioPalette.chrome)
        .overlay(alignment: .top) {
            Rectangle().fill(FramewiseStudioPalette.separator).frame(height: 1)
        }
    }

    private func applyWorkspaceDefaults(_ page: EditorWorkspacePage) {
        switch page {
        case .media:
            viewerLayoutRawValue = ViewerLayoutMode.source.rawValue
        case .cut:
            viewerLayoutRawValue = ViewerLayoutMode.compare.rawValue
        case .edit, .deliver:
            viewerLayoutRawValue = ViewerLayoutMode.program.rawValue
        case .color:
            viewerLayoutRawValue = ViewerLayoutMode.program.rawValue
            inspectorSectionRawValue = "color"
            selectVisibleVideoClipAtPlayheadForColor()
        case .audio:
            viewerLayoutRawValue = ViewerLayoutMode.program.rawValue
            inspectorSectionRawValue = "audio"
        }
    }

    private func selectVisibleVideoClipAtPlayheadForColor() {
        let frame = store.playheadFrame
        let visibleVideoTracks = store.project.tracks.filter { $0.kind == .video && !$0.isHidden }
        let order = Dictionary(uniqueKeysWithValues: visibleVideoTracks.enumerated().map { ($0.element.id, $0.offset) })
        guard let clip = store.project.clips
            .filter({ $0.enabled && $0.timelineStartFrame <= frame && frame < $0.timelineEndFrame })
            .filter({ order[$0.trackID] != nil })
            .max(by: { lhs, rhs in
                let lhsTrackOrder = order[lhs.trackID] ?? -1
                let rhsTrackOrder = order[rhs.trackID] ?? -1
                if lhsTrackOrder == rhsTrackOrder {
                    return lhs.timelineStartFrame < rhs.timelineStartFrame
                }
                return lhsTrackOrder < rhsTrackOrder
            }) else { return }
        guard store.selectedClip?.id != clip.id else { return }
        store.selectClip(clip, seekingTimelineToStart: false)
    }

    private var mediaWorkspace: some View {
        GeometryReader { geometry in
            let divider: CGFloat = 8
            let metadataWidth = min(420, max(250, CGFloat(inspectorPanelWidth)))
            let browserWidth = min(max(300, CGFloat(mediaPanelWidth)), max(280, geometry.size.width * 0.31))

            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    if showMediaBrowser {
                        MediaBrowser(store: store)
                            .frame(width: browserWidth)
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: browserWidth) { proposedWidth in
                            mediaPanelWidth = Double(min(500, max(260, proposedWidth)))
                        }
                    }

                    VStack(spacing: 0) {
                        workspaceHeading("Media", subtitle: "Browse, preview and organise source footage", symbol: "square.grid.2x2")
                        viewerWorkspace(dividerWidth: divider)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if showInspector {
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: metadataWidth) { proposedWidth in
                            inspectorPanelWidth = Double(min(420, max(230, proposedWidth)))
                        }
                        mediaMetadataPanel
                            .frame(width: metadataWidth)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider()
                statusBar.frame(height: 25)
            }
        }
        .background(FramewiseStudioPalette.canvas)
    }

    private var cutWorkspace: some View {
        GeometryReader { geometry in
            let divider: CGFloat = 8
            let browserWidth = min(360, max(285, geometry.size.width * 0.25))
            let timelineHeight = min(max(255, CGFloat(timelinePanelHeight)), max(255, geometry.size.height * 0.43))

            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    if showMediaBrowser {
                        MediaBrowser(store: store)
                            .frame(width: browserWidth)
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: browserWidth) { proposedWidth in
                            mediaPanelWidth = Double(min(440, max(240, proposedWidth)))
                        }
                    }
                    VStack(spacing: 0) {
                        workspaceHeading("Cut", subtitle: "Source and program views for fast assembly", symbol: "scissors")
                        viewerWorkspace(dividerWidth: divider)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxHeight: .infinity)

                cutAssemblyToolbar

                WorkspaceResizeHandle(axis: .vertical, initialValue: timelineHeight) { proposedHeight in
                    timelinePanelHeight = Double(min(max(240, proposedHeight), geometry.size.height * 0.62))
                }
                TimelinePanel(store: store)
                    .frame(height: timelineHeight)

                Divider()
                statusBar.frame(height: 25)
            }
        }
        .background(FramewiseStudioPalette.canvas)
    }

    private var cutAssemblyToolbar: some View {
        let selectedClip = store.selectedClip
        let selectedTrack = selectedClip.flatMap { clip in store.project.tracks.first(where: { $0.id == clip.trackID }) }
        let playheadInsideSelection = selectedClip.map {
            $0.timelineStartFrame < store.playheadFrame && store.playheadFrame < $0.timelineEndFrame
        } ?? false

        return HStack(spacing: 7) {
            Label("Quick Edit", systemImage: "scissors")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 11)

            Divider().frame(height: 19)

            Button { store.addSelectedMediaToTimeline() } label: {
                Label("Append", systemImage: "plus.square.on.square")
            }
            .disabled(store.selectedAsset == nil || store.isBusy)
            .help("Append the selected media to the timeline")

            Button { store.splitSelectedClip() } label: {
                Label("Split", systemImage: "scissors")
            }
            .disabled(!playheadInsideSelection || store.isBusy)
            .help("Split the selected clip at the playhead")

            Button { store.addCrossDissolveBeforeSelected(durationFrames: max(2, Int64((store.project.frameRate.framesPerSecond * 0.5).rounded()))) } label: {
                Label("Dissolve", systemImage: "circle.lefthalf.filled")
            }
            .disabled(selectedTrack?.kind != .video || store.isBusy)
            .help("Add a half-second cross dissolve before the selected video clip")

            Menu {
                Button("Video Track", systemImage: "film") { store.addTrack(kind: .video) }
                Button("Audio Track", systemImage: "waveform") { store.addTrack(kind: .audio) }
            } label: {
                Label("Track", systemImage: "plus")
            }
            .disabled(store.isBusy)
            .help("Add a video or audio track")

            Spacer(minLength: 4)

            Button { store.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                .disabled(!store.canUndo || store.isBusy)
                .help("Undo · ⌘Z")
                .accessibilityLabel("Undo")
            Button { store.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                .disabled(!store.canRedo || store.isBusy)
                .help("Redo · ⇧⌘Z")
                .accessibilityLabel("Redo")
                .padding(.trailing, 9)
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .padding(.vertical, 5)
        .background(FramewiseStudioPalette.chrome)
        .overlay(alignment: .top) { Divider() }
        .overlay(alignment: .bottom) { Divider() }
    }

    private var colorCorrectionPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "slider.horizontal.3")
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Primary")
                        .font(.system(size: 13, weight: .semibold))
                    Text(store.selectedClip.flatMap { clip in store.project.mediaAssets.first(where: { $0.id == clip.assetID })?.name } ?? "Select a timeline clip")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Divider()

            if let clip = store.selectedClip,
               store.project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video {
                let color = clip.colorAdjustment ?? ColorAdjustment()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("CLIP CORRECTION")
                                .font(.system(size: 9, weight: .semibold))
                                .tracking(0.7)
                                .foregroundStyle(.secondary)
                            Text("Adjustments are applied to this shot and remain editable in the Inspector.")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        VStack(spacing: 15) {
                            InspectorSlider(
                                title: "Exposure",
                                value: $store.selectedExposure,
                                range: -2...2,
                                valueLabel: String(format: "%+.2f EV", color.exposureEV),
                                accessibilityHint: "Adjusts the selected video clip's exposure.",
                                onEditingChanged: { isEditing in
                                    if isEditing { store.beginSelectedColorAdjustmentEditing() }
                                    else { store.endSelectedColorAdjustmentEditing() }
                                }
                            )
                            InspectorSlider(
                                title: "Contrast",
                                value: $store.selectedContrast,
                                range: 0.5...1.5,
                                valueLabel: String(format: "%.2f", color.contrast),
                                accessibilityHint: "Adjusts the selected video clip's contrast.",
                                onEditingChanged: { isEditing in
                                    if isEditing { store.beginSelectedColorAdjustmentEditing() }
                                    else { store.endSelectedColorAdjustmentEditing() }
                                }
                            )
                            InspectorSlider(
                                title: "Saturation",
                                value: $store.selectedSaturation,
                                range: 0...2,
                                valueLabel: String(format: "%.2f", color.saturation),
                                accessibilityHint: "Adjusts the selected video clip's saturation.",
                                onEditingChanged: { isEditing in
                                    if isEditing { store.beginSelectedColorAdjustmentEditing() }
                                    else { store.endSelectedColorAdjustmentEditing() }
                                }
                            )
                        }

                        Button { store.resetSelectedColorAdjustment() } label: {
                            Label("Reset Clip Grade", systemImage: "arrow.counterclockwise")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(clip.colorAdjustment == nil || store.isBusy)

                        Label("Preview and export use the same correction values.", systemImage: "checkmark.circle")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                }
            } else {
                ContentUnavailableView(
                    "Select a Video Clip",
                    systemImage: "slider.horizontal.3",
                    description: Text("Choose a shot in the timeline to adjust exposure, contrast and saturation.")
                )
            }
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .leading) { Rectangle().fill(.quaternary).frame(width: 1) }
        .onDisappear { store.endSelectedColorAdjustmentEditing() }
    }

    /// A colorist-oriented page: choose shots from a compact sequence strip,
    /// judge them in the large program monitor, and keep the supported grade
    /// controls beside the picture timeline.
    private var colorWorkspace: some View {
        GeometryReader { geometry in
            let divider: CGFloat = 8
            let shotWidth = min(max(210, CGFloat(mediaPanelWidth) * 0.72), max(220, geometry.size.width * 0.22))
            let gradeWidth = min(max(270, CGFloat(inspectorPanelWidth)), max(285, geometry.size.width * 0.30))
            let timelineHeight = min(max(230, CGFloat(timelinePanelHeight)), max(230, geometry.size.height * 0.43))

            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    if showMediaBrowser {
                        ColorShotBrowser(store: store)
                            .frame(width: shotWidth)
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: shotWidth) { proposedWidth in
                            mediaPanelWidth = Double(min(360, max(205, proposedWidth)))
                        }
                    }

                    VStack(spacing: 0) {
                        workspaceHeading("Color", subtitle: "Review each shot and make a balanced primary correction", symbol: "slider.horizontal.3")
                        viewerWorkspace(dividerWidth: divider)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if showInspector {
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: gradeWidth) { proposedWidth in
                            inspectorPanelWidth = Double(min(420, max(260, proposedWidth)))
                        }
                        colorCorrectionPanel
                            .frame(width: gradeWidth)
                            .frame(maxHeight: .infinity)
                    }
                }
                .frame(maxHeight: .infinity)

                WorkspaceResizeHandle(axis: .vertical, initialValue: timelineHeight) { proposedHeight in
                    timelinePanelHeight = Double(min(max(220, proposedHeight), geometry.size.height * 0.55))
                }
                TimelinePanel(store: store, focus: .picture)
                    .frame(height: timelineHeight)

                Divider()
                statusBar.frame(height: 25)
            }
        }
        .background(FramewiseStudioPalette.canvas)
    }

    /// An audio-first desk with a persistent track console, the program monitor,
    /// the existing contextual audio Inspector, and a waveform-focused timeline.
    private var audioWorkspace: some View {
        GeometryReader { geometry in
            let trackWidth = min(max(210, CGFloat(mediaPanelWidth) * 0.70), max(220, geometry.size.width * 0.22))
            let inspectorWidth = min(max(275, CGFloat(inspectorPanelWidth)), max(290, geometry.size.width * 0.30))
            let timelineHeight = min(max(250, CGFloat(timelinePanelHeight)), max(250, geometry.size.height * 0.48))

            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    if showMediaBrowser {
                        audioTrackConsole
                            .frame(width: trackWidth)
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: trackWidth) { proposedWidth in
                            mediaPanelWidth = Double(min(340, max(200, proposedWidth)))
                        }
                    }

                    VStack(spacing: 0) {
                        workspaceHeading("Audio", subtitle: "Balance the mix while keeping picture and dialogue in view", symbol: "waveform")
                        viewerWorkspace(dividerWidth: 8)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if showInspector {
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: inspectorWidth) { proposedWidth in
                            inspectorPanelWidth = Double(min(420, max(260, proposedWidth)))
                        }
                        InspectorPanel(store: store)
                            .frame(width: inspectorWidth)
                            .frame(maxHeight: .infinity)
                    }
                }
                .frame(maxHeight: .infinity)

                WorkspaceResizeHandle(axis: .vertical, initialValue: timelineHeight) { proposedHeight in
                    timelinePanelHeight = Double(min(max(230, proposedHeight), geometry.size.height * 0.60))
                }
                TimelinePanel(store: store, focus: .audio)
                    .frame(height: timelineHeight)

                Divider()
                statusBar.frame(height: 25)
            }
        }
        .background(FramewiseStudioPalette.canvas)
    }

    private var audioTrackConsole: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "waveform.path")
                    .foregroundStyle(FramewiseStudioPalette.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Track Mixer").font(.system(size: 12, weight: .semibold))
                    Text("Program output").font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            AudioMeterView(reading: store.audioMeterReading)
                .padding(.horizontal, 11)
                .padding(.bottom, 8)
            Divider()

            if store.project.tracks.allSatisfy({ $0.kind != .audio }) {
                ContentUnavailableView("No Audio Tracks", systemImage: "waveform", description: Text("Add media with sound to create a track."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 5) {
                        ForEach(store.project.tracks.filter { $0.kind == .audio }) { track in
                            let trackClips = store.project.clips
                                .filter { $0.trackID == track.id }
                                .sorted { $0.timelineStartFrame < $1.timelineStartFrame }
                            HStack(spacing: 5) {
                                Button {
                                    if let clip = trackClips.first { store.selectClip(clip) }
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: track.isMuted ? "speaker.slash.fill" : "waveform")
                                            .foregroundStyle(track.isMuted ? .secondary : FramewiseStudioPalette.accent)
                                            .frame(width: 18)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(track.name).font(.system(size: 10, weight: .semibold)).lineLimit(1)
                                            Text("\(trackClips.count) clips · \(track.isMuted ? "muted" : "active")")
                                                .font(.system(size: 8, weight: .medium))
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer(minLength: 2)
                                        if let clip = trackClips.first, store.selectedClipID == clip.id {
                                            Circle().fill(FramewiseStudioPalette.accent).frame(width: 6, height: 6)
                                        }
                                    }
                                    .padding(.vertical, 7)
                                    .padding(.leading, 7)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(trackClips.isEmpty)
                                .accessibilityLabel("Select \(track.name), \(trackClips.count) clips")
                                .help("Select the first clip on \(track.name)")

                                Button { store.toggleTrackMuted(track.id) } label: {
                                    Image(systemName: track.isMuted ? "speaker.slash.fill" : "speaker.wave.2")
                                        .frame(width: 27, height: 28)
                                }
                                .buttonStyle(.borderless)
                                .help(track.isMuted ? "Unmute \(track.name)" : "Mute \(track.name)")
                                .accessibilityLabel(track.isMuted ? "Unmute \(track.name)" : "Mute \(track.name)")
                            }
                            .padding(.trailing, 4)
                            .background(
                                store.selectedClip?.trackID == track.id ? FramewiseStudioPalette.accent.opacity(0.12) : FramewiseStudioPalette.raisedPanel.opacity(0.72),
                                in: RoundedRectangle(cornerRadius: 5)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 5)
                                    .stroke(store.selectedClip?.trackID == track.id ? FramewiseStudioPalette.accent.opacity(0.55) : .clear, lineWidth: 1)
                            }
                        }
                    }
                    .padding(7)
                }
            }
            Divider()
            HStack {
                Label("Select a timeline clip for gain and normalization", systemImage: "slider.horizontal.3")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(9)
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .trailing) { Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1) }
    }

    private var mediaMetadataPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Metadata")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Image(systemName: "info.circle")
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            Divider()

            if let asset = store.selectedAsset {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(asset.name).font(.system(size: 12, weight: .semibold)).lineLimit(3)
                            Text(asset.width > 0 ? "Video" : "Audio")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        Divider()
                        metadataValue("Duration", formatTime(asset.duration.seconds))
                        if asset.width > 0, asset.height > 0 {
                            metadataValue("Frame size", "\(asset.width) × \(asset.height)")
                        }
                        if asset.nominalFrameRate > 0 {
                            metadataValue("Frame rate", "\(asset.nominalFrameRate.formatted(.number.precision(.fractionLength(0...3)))) fps")
                        }
                        if let fileSize = asset.fileSize {
                            metadataValue("File size", ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file))
                        }
                        metadataValue("Source", asset.path)

                        if !store.mediaIsAvailable(asset) {
                            Label("Source file is missing", systemImage: "exclamationmark.triangle.fill")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.orange)
                        }

                        Button {
                            relinkPreviewMedia(asset)
                        } label: {
                            Label(store.mediaIsAvailable(asset) ? "Replace Source…" : "Relink Source…", systemImage: "arrow.trianglehead.2.clockwise.rotate.90")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(store.isBusy)

                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting([asset.url])
                        } label: {
                            Label("Reveal in Finder", systemImage: "folder")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                        .disabled(!store.mediaIsAvailable(asset))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                }
            } else {
                ContentUnavailableView("Select a Clip", systemImage: "film", description: Text("Choose a media item to inspect its details."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .leading) { Rectangle().fill(.quaternary).frame(width: 1) }
    }

    private func metadataValue(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(.system(size: 8, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(.tertiary)
            Text(value)
                .font(.system(size: 10, design: title == "Source" ? .monospaced : .default))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .lineLimit(title == "Source" ? 4 : 2)
                .truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var deliverWorkspace: some View {
        GeometryReader { geometry in
            let divider: CGFloat = 8
            let detailsWidth = min(440, max(320, CGFloat(inspectorPanelWidth)))

            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        workspaceHeading("Deliver", subtitle: "Review the current export profile and render", symbol: "square.and.arrow.up")
                        viewerWorkspace(dividerWidth: divider)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if showInspector {
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: detailsWidth) { proposedWidth in
                            inspectorPanelWidth = Double(min(440, max(280, proposedWidth)))
                        }
                        deliverySummaryPanel
                            .frame(width: detailsWidth)
                    }
                }
                .frame(maxHeight: .infinity)
                Divider()
                statusBar.frame(height: 25)
            }
        }
        .background(FramewiseStudioPalette.canvas)
    }

    private var deliverySummaryPanel: some View {
        let videoAsset = store.project.tracks
            .filter { $0.kind == .video }
            .compactMap { track in store.project.clips.first(where: { $0.trackID == track.id }) }
            .compactMap { clip in store.project.mediaAssets.first(where: { $0.id == clip.assetID }) }
            .first
        let duration = Double(store.project.durationFrames) / store.project.frameRate.framesPerSecond

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Export")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Image(systemName: "square.and.arrow.up")
                    .foregroundStyle(Color.accentColor)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(store.project.name)
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(2)

                    VStack(spacing: 0) {
                        deliveryValue("Format", "QuickTime Movie (.mov)")
                        deliveryValue("Quality", "Highest Quality")
                        deliveryValue("Frame rate", "\(store.project.frameRate.framesPerSecond.formatted(.number.precision(.fractionLength(0...3)))) fps")
                        deliveryValue("Duration", formatTime(duration))
                        if let videoAsset, videoAsset.width > 0, videoAsset.height > 0 {
                            deliveryValue("Picture size", "\(videoAsset.width) × \(videoAsset.height)")
                        }
                    }
                    .background(FramewiseStudioPalette.control, in: RoundedRectangle(cornerRadius: 4))

                    VStack(alignment: .leading, spacing: 7) {
                        Text("DELIVERABLES")
                            .font(.system(size: 9, weight: .semibold))
                            .tracking(0.7)
                            .foregroundStyle(.secondary)
                        Label("Timeline picture and mixed audio", systemImage: "film")
                        if store.project.captions.isEmpty {
                            Label("No caption cues", systemImage: "captions.bubble")
                                .foregroundStyle(.secondary)
                        } else {
                            Label("Captions burned into movie", systemImage: "captions.bubble")
                            Label("Companion SRT subtitle file", systemImage: "doc.text")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.system(size: 10))

                    if hasUnavailableProgramMedia {
                        VStack(alignment: .leading, spacing: 7) {
                            Label {
                                Text("\(unavailableProgramMediaCount) source media items need relinking before export.")
                                    .fixedSize(horizontal: false, vertical: true)
                            } icon: {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                            }
                            .font(.system(size: 10, weight: .medium))

                            Button("Open Media to Relink") {
                                openMediaWorkspaceForRelink()
                            }
                            .buttonStyle(.borderless)
                            .help("Open the Media Pool and restore unavailable sources")
                        }
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                    }

                    if store.isBusy {
                        Label("\(store.status)", systemImage: "hourglass")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(13)
            }

            Divider()
            Button {
                showsExportSettings = true
            } label: {
                Label("Export Video…", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .disabled(store.isBusy || store.project.clips.isEmpty || hasUnavailableProgramMedia)
            .help(hasUnavailableProgramMedia
                ? "Relink unavailable media before exporting"
                : "Export the current timeline")
            .padding(12)
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .leading) { Rectangle().fill(.quaternary).frame(width: 1) }
    }

    private func deliveryValue(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func workspaceHeading(_ title: String, subtitle: String, symbol: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 20)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
            Text("·")
                .foregroundStyle(.tertiary)
            Text(subtitle)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(FramewiseStudioPalette.chrome)
        .overlay(alignment: .bottom) { Divider() }
    }

    private var upperWorkspace: some View {
        GeometryReader { geometry in
            let dividerWidth: CGFloat = 8
            let hasRightPanel = showInspector || showAssistant
            let compactRightDock = showInspector && showAssistant && geometry.size.width < 1_320
            let minimumViewerWidth: CGFloat = compactRightDock ? 380 : 480
            let rightDockSeparators = compactRightDock ? 1 : (showInspector ? 1 : 0) + (showAssistant ? 1 : 0)
            let separatorCount = CGFloat((showMediaBrowser ? 1 : 0) + rightDockSeparators)
            let availableForPanes = max(0, geometry.size.width - minimumViewerWidth - dividerWidth * separatorCount)
            let requestedMedia = showMediaBrowser ? CGFloat(mediaPanelWidth) : 0
            let requestedInspector = showInspector ? CGFloat(inspectorPanelWidth) : 0
            let requestedAssistant = showAssistant ? CGFloat(assistantPanelWidth) : 0
            let requestedCompactDock = max(requestedInspector, requestedAssistant)
            let requestedPanes = requestedMedia + (compactRightDock ? requestedCompactDock : requestedInspector + requestedAssistant)
            let scale = requestedPanes > availableForPanes && requestedPanes > 0 ? availableForPanes / requestedPanes : 1
            let compactDockWidth = compactRightDock
                ? min(400, max(260, min(requestedCompactDock, availableForPanes - (showMediaBrowser ? 180 : 0))))
                : 0
            let visibleMediaWidth = showMediaBrowser
                ? (compactRightDock ? min(requestedMedia, max(180, availableForPanes - compactDockWidth)) : max(210, requestedMedia * scale))
                : 0
            let visibleInspectorWidth = showInspector ? (compactRightDock ? compactDockWidth : max(230, requestedInspector * scale)) : 0
            let visibleAssistantWidth = showAssistant ? (compactRightDock ? compactDockWidth : max(250, requestedAssistant * scale)) : 0
            let visibleRightPanelWidth = compactRightDock
                ? compactDockWidth + dividerWidth
                : visibleInspectorWidth + visibleAssistantWidth + dividerWidth * CGFloat(rightDockSeparators)

            HStack(spacing: 0) {
                if showMediaBrowser {
                    MediaBrowser(store: store)
                        .frame(width: visibleMediaWidth)
                    WorkspaceResizeHandle(axis: .horizontal, initialValue: visibleMediaWidth) { proposedWidth in
                        mediaPanelWidth = Double(min(440, max(210, proposedWidth)))
                    }
                }

                viewerWorkspace(dividerWidth: dividerWidth)
                    .frame(minWidth: minimumViewerWidth, maxWidth: .infinity, maxHeight: .infinity)

                if hasRightPanel {
                    WorkspaceRightDock(
                        store: store,
                        session: creativeAssistantSession,
                        workspacePage: workspacePage,
                        showInspector: $showInspector,
                        showAssistant: $showAssistant,
                        usesCompactTabs: compactRightDock,
                        inspectorWidth: visibleInspectorWidth,
                        assistantWidth: visibleAssistantWidth,
                        onResizeCompact: { proposedWidth in
                            let width = min(400, max(260, proposedWidth))
                            inspectorPanelWidth = Double(width)
                            assistantPanelWidth = Double(width)
                        },
                        onResizeInspector: { proposedWidth in
                            inspectorPanelWidth = Double(min(440, max(230, proposedWidth / max(scale, 0.65))))
                        },
                        onResizeAssistant: { proposedWidth in
                            assistantPanelWidth = Double(min(480, max(250, proposedWidth / max(scale, 0.65))))
                        }
                    )
                    .frame(width: visibleRightPanelWidth)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func migrateRightPanelPreference() {
        guard !rightPanelsV2Migrated else { return }
        let savedPanel = WorkspaceRightPanel(rawValue: legacyRightPanelRawValue)
            ?? (legacyShowAssistant ? .assistant : legacyShowInspector ? .inspector : .hidden)
        switch savedPanel {
        case .hidden:
            showInspector = false
            showAssistant = false
        case .inspector:
            showInspector = true
            showAssistant = false
        case .assistant:
            showInspector = true
            showAssistant = true
        }
        rightPanelsV2Migrated = true
    }

    private func migrateResolvePanelGeometry() {
        guard !resolvePanelGeometryV1 else { return }
        mediaPanelWidth = 420
        inspectorPanelWidth = 400
        timelinePanelHeight = 330
        resolvePanelGeometryV1 = true
    }

    private func showProgramForTimelineSelection() {
        guard viewerLayout != .program else { return }
        viewerLayoutRawValue = ViewerLayoutMode.program.rawValue
    }

    private func viewerWorkspace(dividerWidth: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Picker("Viewer", selection: $viewerLayoutRawValue) {
                    ForEach(ViewerLayoutMode.allCases) { mode in
                        Text(mode.title).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 214)

                Text(activeViewerStatus)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(activeViewerStatusDetail)

                if activeViewerNeedsRetry {
                    Button(action: retryActivePreview) {
                        Label("Retry", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .help("Retry this preview without changing the timeline")
                    .accessibilityHint("Try loading the selected footage again")
                }

                if !activeViewerProblemAssets.isEmpty {
                    Menu {
                        ForEach(activeViewerProblemAssets) { asset in
                            Button {
                                relinkPreviewMedia(asset)
                            } label: {
                                Label(
                                    "\(store.mediaIsAvailable(asset) ? "Replace" : "Relink") \(asset.name)",
                                    systemImage: "arrow.trianglehead.2.clockwise.rotate.90"
                                )
                            }
                        }
                    } label: {
                        Label(
                            activeViewerProblemAssets.count == 1 ? "Relink" : "Relink (\(activeViewerProblemAssets.count))",
                            systemImage: "arrow.trianglehead.2.clockwise.rotate.90"
                        )
                    }
                    .menuStyle(.borderlessButton)
                    .controlSize(.small)
                    .help("Choose which unavailable media source to replace. Existing timeline edits will be preserved.")
                    .accessibilityLabel("Relink unavailable media")
                }

                Spacer(minLength: 8)

                Text("\(Int(store.project.frameRate.framesPerSecond.rounded())) fps")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }
            .controlSize(.small)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            GeometryReader { monitorGeometry in
                if viewerLayout == .compare {
                    let availableWidth = max(1, monitorGeometry.size.width - dividerWidth)
                    let minimumFraction = min(0.5, 190 / availableWidth)
                    let splitFraction = min(1 - minimumFraction, max(minimumFraction, CGFloat(sourceMonitorFraction)))
                    HStack(spacing: 0) {
                        sourceMonitor.frame(width: availableWidth * splitFraction)
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: availableWidth * splitFraction) { proposedWidth in
                            sourceMonitorFraction = Double(min(1 - minimumFraction, max(minimumFraction, proposedWidth / availableWidth)))
                        }
                        programMonitor.frame(maxWidth: .infinity)
                    }
                } else if viewerLayout == .source {
                    sourceMonitor
                } else {
                    programMonitor
                }
            }
            .frame(maxHeight: .infinity)

            viewerTransport
        }
        .background(FramewiseStudioPalette.canvas)
    }

    private var activeViewerStatus: String {
        switch viewerLayout {
        case .source:
            concisePreviewStatus(store.sourcePreviewStatus)
        case .program:
            programPreviewStatusSummary
        case .compare:
            "Source \(concisePreviewStatus(store.sourcePreviewStatus)) · Program \(programPreviewStatusSummary)"
        }
    }

    private var programPreviewStatusSummary: String {
        let status = concisePreviewStatus(store.programPreviewStatus)
        guard hasUnavailableProgramMedia else { return status }
        let summary = unavailableProgramMediaCount == 1 ? "1 unavailable media item" : "\(unavailableProgramMediaCount) unavailable media items"
        return "\(status) · \(summary)"
    }

    private var hasUnavailableProgramMedia: Bool {
        store.needsMediaFolderAuthorization || !store.programPreviewWarnings.isEmpty
    }

    private var unavailableProgramMediaCount: Int {
        if store.needsMediaFolderAuthorization { return store.mediaAccessMissingAssetIDs.count }
        let names = Set(store.programPreviewWarnings.compactMap { warning -> String? in
            guard let separator = warning.range(of: ": ") else { return nil }
            return String(warning[separator.upperBound...])
        })
        return max(names.count, names.isEmpty ? store.programPreviewWarnings.count : 0)
    }

    private var activeViewerStatusDetail: String {
        switch viewerLayout {
        case .source: store.sourcePreviewStatus
        case .program:
            ([store.programPreviewStatus] + store.programPreviewWarnings).joined(separator: " · ")
        case .compare:
            (["Source: \(store.sourcePreviewStatus)", "Program: \(store.programPreviewStatus)"] + store.programPreviewWarnings).joined(separator: " · ")
        }
    }

    private var activeViewerNeedsRetry: Bool {
        switch viewerLayout {
        case .source: previewCanRetry(store.sourcePreviewStatus)
        case .program: previewCanRetry(store.programPreviewStatus)
        case .compare:
            previewCanRetry(store.sourcePreviewStatus) || previewCanRetry(store.programPreviewStatus)
        }
    }

    private var activeViewerProblemAssets: [MediaAsset] {
        let status = activeViewerStatusDetail
        return store.project.mediaAssets
            .filter { !$0.name.isEmpty && status.localizedCaseInsensitiveContains($0.name) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func retryActivePreview() {
        switch viewerLayout {
        case .source:
            store.retrySourcePreview()
        case .program:
            store.retryProgramPreview()
        case .compare:
            if previewCanRetry(store.sourcePreviewStatus) { store.retrySourcePreview() }
            if previewCanRetry(store.programPreviewStatus) { store.retryProgramPreview() }
        }
    }

    private func concisePreviewStatus(_ status: String) -> String {
        if status.hasPrefix("Unavailable:") { return "Preview unavailable" }
        if status == "Media is missing" { return "Media missing · Relink in Media Pool" }
        return status
    }

    private func previewCanRetry(_ status: String) -> Bool {
        status == "Taking longer than expected" || status.hasPrefix("Unavailable:")
    }

    private var viewerTransport: some View {
        EditorViewerTransport(store: store, sourceMode: viewerLayout == .source)
    }

    private var statusBar: some View {
        Group {
            if store.needsMediaFolderAuthorization && !store.isBusy {
                Button(action: chooseMediaFolder) {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Text("\(unavailableProgramMediaCount) media items need access").lineLimit(1)
                        Spacer()
                        Text("Choose Media Folder…").foregroundStyle(Color.accentColor)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Select the folder containing this project's media. Framewise will remember this permission for this project.")
                .accessibilityLabel("\(unavailableProgramMediaCount) media items need access. Choose media folder.")
            } else if hasUnavailableProgramMedia && !store.isBusy {
                Button(action: openMediaWorkspaceForRelink) {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(statusBarMessage).lineLimit(1)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Open the Media workspace to relink unavailable sources")
                .accessibilityLabel("\(statusBarMessage). Open Media to relink sources.")
            } else {
                HStack(spacing: 8) {
                    Circle().fill(store.isBusy ? .orange : .green).frame(width: 7, height: 7)
                    Text(statusBarMessage).lineLimit(1)
                    Spacer()
                }
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
    }

    private var statusBarMessage: String {
        if store.isBusy { return store.status }
        if hasUnavailableProgramMedia {
            return "\(unavailableProgramMediaCount) source media items unavailable · Open Media to relink"
        }
        if store.status.hasPrefix("Opened ") { return "Ready" }
        if store.status.hasPrefix("Saved ") { return "Saved" }
        if store.status.hasPrefix("Recovered ") { return "Recovered" }
        return store.status
    }

    private var workspaceNavigationStatusMessage: String {
        if store.isBusy { return "Working…" }
        if hasUnavailableProgramMedia { return "Media unavailable" }
        if store.status.hasPrefix("Opened ") { return "Ready" }
        if store.status.hasPrefix("Saved ") { return "Saved" }
        if store.status.hasPrefix("Recovered ") { return "Recovered" }
        return store.status
    }

    private func openMediaWorkspaceForRelink() {
        workspacePageRawValue = EditorWorkspacePage.media.rawValue
        showMediaBrowser = true
    }

    private func chooseMediaFolder() {
        let panel = NSOpenPanel()
        panel.title = "Restore Project Media Access"
        panel.message = "Choose the folder containing this project's source media. Framewise will remember this permission for this project."
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.beginFramewiseSheet { response in
            guard response == .OK, let folder = panel.url else { return }
            Task { await store.authorizeMediaFolder(at: folder) }
        }
    }

    private func importMedia() {
        let panel = NSOpenPanel()
        panel.title = "Import Media"
        panel.message = "Original media stays in place; Framewise stores a reference to each file."
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.beginFramewiseSheet { response in
            guard response == .OK else { return }
            Task { await store.importMedia(panel.urls) }
        }
    }

    private func importCaptions() {
        let panel = NSOpenPanel()
        panel.title = "Import SRT Captions"
        panel.allowedContentTypes = [UTType(filenameExtension: "srt") ?? .plainText]
        panel.beginFramewiseSheet { response in
            if response == .OK, let url = panel.url { store.importCaptions(from: url) }
        }
    }

    private func openProject() {
        let panel = NSOpenPanel()
        panel.title = "Open Framewise Project"
        panel.allowedContentTypes = [.framewiseProject]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = "Choose a Framewise project (.frameproj). Existing media stays in place."
        panel.beginFramewiseSheet { response in
            if response == .OK, let url = panel.url { store.openProject(at: url) }
        }
    }

    private func relinkPreviewMedia(_ asset: MediaAsset) {
        let panel = NSOpenPanel()
        let action = store.mediaIsAvailable(asset) ? "Replace" : "Relink"
        panel.title = "\(action) \(asset.name)"
        panel.message = "Choose a readable source for this clip. Existing timeline edits will be preserved."
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.beginFramewiseSheet { response in
            if response == .OK, let url = panel.url {
                Task { await store.relinkMedia(asset, to: url) }
            }
        }
    }

    private func saveProject() {
        guard store.projectURL == nil else { store.saveProject(); return }
        let panel = NSSavePanel()
        panel.title = "Save Framewise Project"
        panel.nameFieldStringValue = "\(store.project.name).frameproj"
        panel.allowedContentTypes = [.framewiseProject]
        panel.beginFramewiseSheet { response in
            if response == .OK, let url = panel.url { store.saveProject(to: url) }
        }
    }

    private var sourceMonitor: some View {
        MonitorPanel(
            player: store.sourcePlayer,
            hasMedia: store.selectedAsset != nil,
            placeholder: "Choose a media file to preview",
            previewStatus: store.sourcePreviewStatus,
            onRetry: store.retrySourcePreview,
            videoAspectRatio: store.selectedMediaAspectRatio,
            showsNativeControls: false
        )
    }

    private var programMonitor: some View {
        FramewiseProgramMonitor(
            store: store,
            placeholder: "Add a clip to V1 to preview the timeline",
            onImportMedia: importMedia
        )
    }
}

private enum ViewerLayoutMode: String, CaseIterable, Identifiable {
    case source
    case program
    case compare

    var id: String { rawValue }

    var title: String {
        switch self {
        case .source: "Source"
        case .program: "Program"
        case .compare: "Compare"
        }
    }
}

private struct WorkspacePageNavigationButton: View {
    let page: EditorWorkspacePage
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: page.symbol)
                    .font(.system(size: 15, weight: isSelected ? .semibold : .regular))
                    .frame(height: 17)
                Text(page.title)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
            .foregroundStyle(isSelected ? FramewiseStudioPalette.accent : Color.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .frame(width: 92, height: 54)
            .background(isSelected ? FramewiseStudioPalette.raisedPanel : .clear)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(isSelected ? FramewiseStudioPalette.accent : .clear)
                    .frame(height: 2)
            }
        }
        .buttonStyle(.plain)
        .help("\(page.title) · \(page.subtitle) · ⌘⇧\(page.shortcutNumber)")
        .accessibilityLabel("\(page.title) workspace")
        .accessibilityHint(page.subtitle)
        .accessibilityValue(isSelected ? "Current workspace" : "Available")
    }
}

enum WorkspaceResizeAxis {
    case horizontal
    case vertical
}

struct WorkspaceResizeHandle: View {
    let axis: WorkspaceResizeAxis
    let initialValue: CGFloat
    let onResize: (CGFloat) -> Void
    @State private var isHovering = false

    private var cursor: NSCursor {
        axis == .horizontal ? .resizeLeftRight : .resizeUpDown
    }

    var body: some View {
        NativeResizeHandle(axis: axis, initialValue: initialValue, onResize: onResize)
            .overlay {
            Rectangle()
                .fill(isHovering ? Color.accentColor.opacity(0.9) : Color.primary.opacity(0.22))
                .frame(
                    width: axis == .horizontal ? 1 : nil,
                    height: axis == .vertical ? 1 : nil
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
            }
            .frame(
            width: axis == .horizontal ? 8 : nil,
            height: axis == .vertical ? 8 : nil
            )
            .onHover { hovering in
                isHovering = hovering
                if hovering { cursor.push() } else { NSCursor.pop() }
            }
            .help(axis == .horizontal ? "Drag to resize panels" : "Drag to resize the timeline")
            .accessibilityElement()
            .accessibilityLabel(axis == .horizontal ? "Panel resize handle" : "Timeline resize handle")
            .accessibilityValue("\(Int(initialValue.rounded())) points")
    }
}

private struct NativeResizeHandle: NSViewRepresentable {
    let axis: WorkspaceResizeAxis
    let initialValue: CGFloat
    let onResize: (CGFloat) -> Void

    func makeNSView(context: Context) -> ResizeTrackingView {
        ResizeTrackingView(axis: axis, initialValue: initialValue, onResize: onResize)
    }

    func updateNSView(_ view: ResizeTrackingView, context: Context) {
        view.axis = axis
        view.initialValue = initialValue
        view.onResize = onResize
    }
}

private final class ResizeTrackingView: NSView {
    var axis: WorkspaceResizeAxis
    var initialValue: CGFloat
    var onResize: (CGFloat) -> Void
    private var dragStartPoint: NSPoint?
    private var dragStartValue: CGFloat?

    init(axis: WorkspaceResizeAxis, initialValue: CGFloat, onResize: @escaping (CGFloat) -> Void) {
        self.axis = axis
        self.initialValue = initialValue
        self.onResize = onResize
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func mouseDown(with event: NSEvent) {
        dragStartPoint = event.locationInWindow
        dragStartValue = initialValue
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragStartPoint, let dragStartValue else { return }
        let currentPoint = event.locationInWindow
        let delta = axis == .horizontal
            ? currentPoint.x - dragStartPoint.x
            : dragStartPoint.y - currentPoint.y
        onResize(dragStartValue + delta)
    }

    override func mouseUp(with event: NSEvent) {
        dragStartPoint = nil
        dragStartValue = nil
    }
}

struct AudioMeterView: View {
    let reading: AudioMeterReading

    var body: some View {
        HStack(spacing: 4) {
            Text("L")
            meter(reading.leftPeakDBFS)
            Text("R")
            meter(reading.rightPeakDBFS)
        }
        .font(.system(size: 8, weight: .medium, design: .monospaced))
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Audio peak meter")
        .accessibilityValue(String(format: "Left %.1f dBFS, right %.1f dBFS", reading.leftPeakDBFS, reading.rightPeakDBFS))
        .help(String(format: "Preview peaks · L %.1f dBFS · R %.1f dBFS", reading.leftPeakDBFS, reading.rightPeakDBFS))
    }

    private func meter(_ value: Double) -> some View {
        GeometryReader { geometry in
            let fraction = min(1, max(0, (value + 60) / 60))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                Capsule()
                    .fill(LinearGradient(
                        colors: [.green, .green, .yellow, .orange, .red],
                        startPoint: .leading,
                        endPoint: .trailing
                    ))
                    .frame(width: geometry.size.width * fraction)
            }
        }
        .frame(width: 52, height: 6)
    }
}

struct MediaBrowser: View {
    private enum BrowserLayout: String, CaseIterable { case grid, list }
    private enum MediaFilter: String, CaseIterable { case all, video, audio }

    @Bindable var store: EditorStore
    @State private var search = ""
    @State private var layout = BrowserLayout.grid
    @State private var mediaFilter = MediaFilter.all
    @State private var thumbnails = TimelineThumbnailRepository.shared

    private var filteredAssets: [MediaAsset] {
        store.project.mediaAssets.filter { asset in
            let matchesSearch = search.isEmpty || asset.name.localizedCaseInsensitiveContains(search)
            let isVideo = asset.width > 0 && asset.height > 0
            let matchesKind = mediaFilter == .all || (mediaFilter == .video ? isVideo : !isVideo)
            return matchesSearch && matchesKind
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Media Pool")
                        .font(.system(size: 13, weight: .semibold))
                    Text("\(filteredAssets.count) items")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Button { importMedia() } label: {
                    Image(systemName: "plus")
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.borderless)
                .help("Import video or audio")
                .accessibilityLabel("Import media")
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)

            HStack(spacing: 7) {
                Picker("Media type", selection: $mediaFilter) {
                    Text("All").tag(MediaFilter.all)
                    Text("Video").tag(MediaFilter.video)
                    Text("Audio").tag(MediaFilter.audio)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)

                Spacer(minLength: 0)

                Button { layout = .grid } label: { Image(systemName: "square.grid.2x2") }
                    .buttonStyle(.borderless)
                    .foregroundStyle(layout == .grid ? Color.accentColor : Color.secondary)
                    .help("Thumbnail view")
                    .accessibilityLabel("Thumbnail view")
                Button { layout = .list } label: { Image(systemName: "list.bullet") }
                    .buttonStyle(.borderless)
                    .foregroundStyle(layout == .list ? Color.accentColor : Color.secondary)
                    .help("List view")
                    .accessibilityLabel("List view")
            }
            .padding(.horizontal, 9)
            .padding(.bottom, 7)

            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(.tertiary)
                TextField("Search clips", text: $search).textFieldStyle(.plain)
                    .accessibilityLabel("Search media")
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear media search")
                }
            }
            .font(.system(size: 11))
            .padding(7)
            .background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
            .padding(.horizontal, 9)
            .padding(.bottom, 7)

            Divider()

            if filteredAssets.isEmpty {
                ContentUnavailableView(
                    search.isEmpty ? "No Media" : "No Matching Clips",
                    systemImage: search.isEmpty ? "film" : "magnifyingglass",
                    description: Text(search.isEmpty ? "Import footage to begin your edit." : "Try a different search.")
                )
                .font(.callout)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    Group {
                        if layout == .grid {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 7)], alignment: .leading, spacing: 8) {
                                ForEach(filteredAssets) { asset in
                                    assetTile(asset)
                                }
                            }
                        } else {
                            LazyVStack(spacing: 2) {
                                ForEach(filteredAssets) { asset in
                                    assetRow(asset)
                                }
                            }
                        }
                    }
                    .padding(9)
                }
                .scrollContentBackground(.hidden)
            }

            HStack(spacing: 7) {
                if let asset = store.selectedAsset {
                    Button { relinkMedia(asset) } label: {
                        Label(
                            store.mediaIsAvailable(asset) ? "Replace Source" : "Relink Source",
                            systemImage: "arrow.trianglehead.2.clockwise.rotate.90"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Choose a readable source file while keeping this media item’s timeline edits")
                    .disabled(store.isBusy)
                }
                Button { store.addSelectedMediaToTimeline() } label: {
                    Label("Insert", systemImage: "plus.square.on.square")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .help("Add the selected source to a compatible timeline track")
                .disabled(store.selectedAsset == nil || (store.selectedAsset.map { !store.mediaIsAvailable($0) } ?? false))
            }
            .padding(9)
            .background(.bar)
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .trailing) { Rectangle().fill(.quaternary).frame(width: 1) }
    }

    private func assetTile(_ asset: MediaAsset) -> some View {
        Button { store.selectAsset(asset) } label: {
            MediaThumbnailCard(
                asset: asset,
                selected: asset.id == store.selectedAssetID,
                isMissing: !store.mediaIsAvailable(asset)
            )
        }
        .buttonStyle(.plain)
        .draggable("asset:\(asset.id.uuidString)")
        .contextMenu { mediaContextMenu(for: asset) }
        .accessibilityLabel("\(asset.name), \(formatTime(asset.duration.seconds))")
        .accessibilityValue(asset.id == store.selectedAssetID ? "Selected" : "")
        .accessibilityHint("Select this clip. Drag it to a compatible timeline track to add it. Right-click for relink and insert actions.")
    }

    private func assetRow(_ asset: MediaAsset) -> some View {
        let selected = asset.id == store.selectedAssetID
        return Button { store.selectAsset(asset) } label: {
            HStack(spacing: 9) {
                MediaListThumbnail(asset: asset, isMissing: !store.mediaIsAvailable(asset))
                    .frame(width: 66, height: 38)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                VStack(alignment: .leading, spacing: 3) {
                    Text(asset.name).font(.system(size: 10, weight: selected ? .semibold : .medium)).lineLimit(1)
                    Text("\(asset.width > 0 ? "Video" : "Audio") · \(formatTime(asset.duration.seconds)) · \(asset.width > 0 ? "\(asset.width) × \(asset.height)" : "Audio")")
                        .font(.system(size: 9, design: .monospaced)).foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(4)
            .background(selected ? Color.accentColor.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .draggable("asset:\(asset.id.uuidString)")
        .contextMenu { mediaContextMenu(for: asset) }
        .accessibilityLabel("\(asset.name), \(formatTime(asset.duration.seconds))")
        .accessibilityHint("Select this clip. Drag it to the timeline to add it. Right-click for relink and insert actions.")
    }

    @ViewBuilder
    private func mediaContextMenu(for asset: MediaAsset) -> some View {
        let isMissing = !store.mediaIsAvailable(asset)
        let sampleTime = max(0, min(asset.duration.seconds - 0.04, asset.duration.seconds * 0.45))
        Button(
            isMissing ? "Relink Missing Media…" : "Replace or Relink Media…",
            systemImage: "arrow.trianglehead.2.clockwise.rotate.90"
        ) {
            relinkMedia(asset)
        }
        if asset.width > 0, thumbnails.thumbnailFailed(for: asset.path, at: sampleTime) {
            Button("Retry Thumbnail", systemImage: "arrow.clockwise") {
                Task { await thumbnails.retry(path: asset.path, at: sampleTime) }
            }
        }
        Divider()
        Button("Insert into Timeline", systemImage: "plus.square.on.square") {
            store.selectAsset(asset)
            store.addSelectedMediaToTimeline()
        }
        .disabled(store.isBusy || isMissing)
    }

    private func importMedia() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.beginFramewiseSheet { response in
            guard response == .OK else { return }
            Task { await store.importMedia(panel.urls) }
        }
    }

    private func relinkMedia(_ asset: MediaAsset) {
        let panel = NSOpenPanel()
        panel.title = "Relink \(asset.name)"
        panel.message = "Choose the matching source file. Existing timeline edits will be preserved."
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.beginFramewiseSheet { response in
            if response == .OK, let url = panel.url {
                Task { await store.relinkMedia(asset, to: url) }
            }
        }
    }
}

@MainActor
private struct MediaListThumbnail: View {
    let asset: MediaAsset
    let isMissing: Bool
    @State private var thumbnails = TimelineThumbnailRepository.shared

    private var sampleTime: Double {
        max(0, min(asset.duration.seconds - 0.04, asset.duration.seconds * 0.45))
    }

    var body: some View {
        let _ = thumbnails.revision
        Group {
            if asset.width > 0, !isMissing, let image = thumbnails.image(for: asset.path, at: sampleTime) {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Rectangle()
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay {
                        Image(systemName: isMissing ? "exclamationmark.triangle.fill" : (asset.width > 0 ? "film" : "waveform"))
                            .foregroundStyle(isMissing ? Color.orange : Color.secondary)
                    }
            }
        }
        .task(id: "\(asset.path)|\(sampleTime)") {
            guard asset.width > 0, !isMissing else { return }
            await thumbnails.load(path: asset.path, at: [sampleTime])
        }
    }
}

@MainActor
private struct MediaThumbnailCard: View {
    let asset: MediaAsset
    let selected: Bool
    let isMissing: Bool
    @State private var thumbnails = TimelineThumbnailRepository.shared
    @State private var isHovered = false

    private var sampleTime: Double {
        max(0, min(asset.duration.seconds - 0.04, asset.duration.seconds * 0.45))
    }

    private var thumbnailRequestID: String { "\(asset.path)|\(sampleTime)" }

    var body: some View {
        let _ = thumbnails.revision
        VStack(alignment: .leading, spacing: 5) {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(LinearGradient(colors: [.black.opacity(0.7), .gray.opacity(0.32)], startPoint: .topLeading, endPoint: .bottomTrailing))
                if asset.width > 0, !isMissing, let image = thumbnails.image(for: asset.path, at: sampleTime) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .clipped()
                } else {
                    VStack(spacing: 5) {
                        if asset.width > 0, !isMissing, thumbnails.isLoading(path: asset.path, at: sampleTime) {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white.opacity(0.82))
                        } else {
                            Image(systemName: isMissing ? "exclamationmark.triangle.fill" : (asset.width > 0 ? (thumbnails.thumbnailFailed(for: asset.path, at: sampleTime) ? "film.slash" : "film") : "waveform"))
                                .font(.system(size: 21, weight: .light))
                            if asset.width > 0, !isMissing, thumbnails.thumbnailFailed(for: asset.path, at: sampleTime) {
                                Text("THUMBNAIL UNAVAILABLE")
                                    .font(.system(size: 7, weight: .semibold))
                                    .tracking(0.35)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                        }
                    }
                    .foregroundStyle(isMissing ? .orange : .white.opacity(0.72))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                HStack(spacing: 4) {
                    Image(systemName: asset.width > 0 ? "film" : "waveform")
                    Spacer(minLength: 2)
                    Text(formatTime(asset.duration.seconds))
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                }
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 3)
                .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 4))
                .padding(4)
                if isMissing {
                    Text("MISSING")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(.red, in: RoundedRectangle(cornerRadius: 3))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(4)
                }
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(selected ? Color.accentColor : .white.opacity(isHovered ? 0.25 : 0.08), lineWidth: selected ? 2 : 1))

            Text(asset.name)
                .font(.system(size: 10, weight: selected ? .semibold : .medium))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 25, alignment: .topLeading)

            if asset.width > 0 {
                Text("\(asset.width) × \(asset.height)")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            } else {
                Text("Audio")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(5)
        .background(selected ? Color.accentColor.opacity(0.10) : (isHovered ? .white.opacity(0.035) : .clear), in: RoundedRectangle(cornerRadius: 8))
        .onHover { isHovered = $0 }
        .contentShape(Rectangle())
        .task(id: thumbnailRequestID) {
            guard asset.width > 0, !isMissing else { return }
            await thumbnails.load(path: asset.path, at: [sampleTime])
        }
    }
}

struct MonitorPanel: View {
    let player: AVPlayer
    let hasMedia: Bool
    let placeholder: String
    var caption: Caption? = nil
    var onSelectCaption: ((UUID) -> Void)? = nil
    var titleOverlay: TitleOverlay? = nil
    var captionStyle = CaptionStyle()
    var previewStatus = "Ready"
    var previewWarnings: [String] = []
    var onRetry: (() -> Void)? = nil
    var emptyStateActionTitle: String? = nil
    var onEmptyStateAction: (() -> Void)? = nil
    var videoAspectRatio: Double = 16.0 / 9.0
    var showsNativeControls = true

    private var previewNeedsAttention: Bool {
        !previewWarnings.isEmpty
            || (previewStatus != "Ready" && previewStatus != "No media selected" && previewStatus != "No timeline clip")
    }

    private var previewTitle: String {
        if !previewWarnings.isEmpty { return "Some media is unavailable" }
        return switch previewStatus {
        case "Taking longer than expected": "Still preparing preview"
        case "Media is missing": "Media is missing"
        case "Building preview", "Preparing", "Preparing player": "Preparing preview"
        default:
            previewStatus.hasPrefix("Unavailable:") ? "Preview unavailable" : previewStatus
        }
    }

    private var previewDetail: String {
        if !previewWarnings.isEmpty {
            let count = previewWarnings.count
            return "\(count) media \(count == 1 ? "item could not" : "items could not") be loaded. Use Relink in the Media Pool to restore the missing picture."
        }
        if previewStatus == "Taking longer than expected" {
            return "Framewise is still preparing this preview. You can keep editing while it loads."
        }
        if previewStatus == "Media is missing" {
            return "Relink the source in the Media Pool to preview it."
        }
        if previewStatus.hasPrefix("Unavailable:") {
            return String(previewStatus.dropFirst("Unavailable: ".count))
        }
        return "The picture will appear here when the preview is ready."
    }

    private var previewIsLoading: Bool {
        ["Building preview", "Preparing", "Preparing player", "Taking longer than expected"].contains(previewStatus)
    }

    var body: some View {
        GeometryReader { geometry in
                let aspectRatio = CGFloat(max(videoAspectRatio, 0.01))
                let panelWidth = max(0, geometry.size.width)
                let panelHeight = max(0, geometry.size.height)
                let videoWidth = min(panelWidth, panelHeight * aspectRatio)
                let videoHeight = videoWidth / aspectRatio
                ZStack {
                    Color.black
                    NativePlayerView(player: player, showsControls: showsNativeControls)
                        .frame(width: videoWidth, height: videoHeight)
                    if hasMedia, let caption {
                        let fontSize = max(10, videoHeight * captionStyle.fontScale)
                        let captionHeight = fontSize * 3.1
                        let horizontalMargin = videoWidth * captionStyle.horizontalMarginFraction
                        Button {
                            onSelectCaption?(caption.id)
                        } label: {
                            Text(caption.text)
                            .font(.custom(captionStyle.fontName, size: fontSize))
                            .fontWeight(.semibold)
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                            .foregroundStyle(previewColor(captionStyle.foreground))
                            .shadow(color: .black.opacity(0.88), radius: fontSize * 0.14, x: 0, y: 1)
                            .padding(.horizontal, 6)
                            .frame(width: videoWidth - horizontalMargin * 2, height: captionHeight)
                            .background(previewColor(captionStyle.background), in: RoundedRectangle(cornerRadius: fontSize * 0.18))
                        }
                        .buttonStyle(.plain)
                        .help("Select this caption in the timeline")
                        .accessibilityLabel("Caption: \(caption.text)")
                        .accessibilityHint("Select this caption in the timeline")
                        .accessibilityAddTraits(.isButton)
                            .position(
                                x: geometry.size.width / 2,
                                y: (geometry.size.height - videoHeight) / 2
                                    + videoHeight * (1 - captionStyle.bottomMarginFraction) - captionHeight / 2
                            )
                    }
                    if hasMedia, let titleOverlay {
                        let fontSize = max(10, videoHeight * titleOverlay.fontScale)
                        let titleHeight = fontSize * 3.1
                        let horizontalMargin = videoWidth * titleOverlay.horizontalMarginFraction
                        Text(titleOverlay.text)
                            .font(.custom(titleOverlay.fontName, size: fontSize))
                            .fontWeight(.semibold)
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                            .foregroundStyle(previewColor(titleOverlay.foreground))
                            .padding(.horizontal, 6)
                            .frame(width: videoWidth - horizontalMargin * 2, height: titleHeight)
                            .background(
                                titleOverlay.background.alpha > 0 ? previewColor(titleOverlay.background) : .clear,
                                in: RoundedRectangle(cornerRadius: fontSize * 0.18)
                            )
                            .position(
                                x: geometry.size.width / 2,
                                y: (geometry.size.height - videoHeight) / 2
                                    + videoHeight * (1 - titleOverlay.verticalPositionFraction)
                            )
                            .allowsHitTesting(false)
                    }
                    if hasMedia, previewNeedsAttention {
                        VStack(spacing: 8) {
                            if previewIsLoading {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(.white.opacity(0.92))
                            } else {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 17, weight: .medium))
                                    .foregroundStyle(.orange)
                            }
                            Text(previewTitle)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                            Text(previewDetail)
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.78))
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                            if !previewIsLoading, previewWarnings.isEmpty, let onRetry {
                                Button("Retry Preview", action: onRetry)
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    .tint(.white)
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .frame(maxWidth: 320)
                        .background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 9))
                        .overlay {
                            RoundedRectangle(cornerRadius: 9)
                                .stroke(.white.opacity(0.12), lineWidth: 1)
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    if !hasMedia {
                        VStack(spacing: 8) {
                            Image(systemName: "play.rectangle").font(.system(size: 30)).foregroundStyle(.gray)
                            Text(placeholder).font(.system(size: 11)).foregroundStyle(.secondary)
                            if let emptyStateActionTitle, let onEmptyStateAction {
                                Button(action: onEmptyStateAction) {
                                    Label(
                                        emptyStateActionTitle,
                                        systemImage: emptyStateActionTitle.hasPrefix("Import")
                                            ? "square.and.arrow.down"
                                            : "plus"
                                    )
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .padding(.top, 3)
                            }
                        }
                    }
                }
                .frame(width: panelWidth, height: panelHeight)
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.28))
    }
}

/// Keeps playhead-driven caption changes inside the viewer subtree. Parents can
/// compose this view without reading `playheadFrame` during workspace layout.
struct FramewiseProgramMonitor: View {
    @Bindable var store: EditorStore
    let placeholder: String
    var onImportMedia: (() -> Void)? = nil

    private var emptyStatePlaceholder: String {
        if let asset = store.selectedAsset {
            return asset.width > 0 && asset.height > 0
                ? "Add the selected clip to start editing"
                : "Add the selected audio to start editing"
        }
        if store.project.mediaAssets.isEmpty {
            return onImportMedia == nil ? placeholder : "Import media to start editing"
        }
        return "Choose media in the Media Pool to start editing"
    }

    private var emptyStateActionTitle: String? {
        if let asset = store.selectedAsset {
            return asset.width > 0 && asset.height > 0
                ? "Add Selected Clip to Timeline"
                : "Add Selected Audio to Timeline"
        }
        if store.project.mediaAssets.isEmpty, onImportMedia != nil { return "Import Media…" }
        return nil
    }

    private var emptyStateAction: (() -> Void)? {
        if store.selectedAsset != nil {
            return { store.addSelectedMediaToTimeline() }
        }
        if store.project.mediaAssets.isEmpty { return onImportMedia }
        return nil
    }

    var body: some View {
        MonitorPanel(
            player: store.programPlayer,
            hasMedia: !store.project.clips.isEmpty,
            placeholder: emptyStatePlaceholder,
            caption: store.visibleCaption,
            onSelectCaption: store.selectTranscriptCaption,
            titleOverlay: store.visibleTitle,
            captionStyle: store.project.captionStyle ?? CaptionStyle(),
            previewStatus: store.programPreviewStatus,
            previewWarnings: store.programPreviewWarnings,
            onRetry: store.retryProgramPreview,
            emptyStateActionTitle: emptyStateActionTitle,
            onEmptyStateAction: emptyStateAction,
            videoAspectRatio: store.programAspectRatio,
            showsNativeControls: false
        )
    }
}

/// Owns the fast-changing playback time and meter bindings so a playing clip
/// does not invalidate the editor's full workspace composition.
private struct EditorViewerTransport: View {
    @Bindable var store: EditorStore
    let sourceMode: Bool

    private var framesPerSecond: Double { max(store.project.frameRate.framesPerSecond, 1) }
    private var duration: Double {
        sourceMode
            ? max(store.selectedAsset?.duration.seconds ?? 0, 1)
            : max(Double(store.project.durationFrames) / framesPerSecond, 1)
    }
    private var currentSeconds: Double {
        sourceMode ? store.sourcePlayheadSeconds : Double(store.playheadFrame) / framesPerSecond
    }
    private var isPlaying: Bool {
        (sourceMode ? store.sourcePlayer : store.programPlayer).timeControlStatus == .playing
    }
    private var transportAvailable: Bool {
        sourceMode ? store.selectedAsset != nil : store.project.durationFrames > 0
    }

    var body: some View {
        let playheadSeconds = currentSeconds
        let totalDuration = duration
        HStack(spacing: 10) {
            Text(formatTime(playheadSeconds))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .frame(minWidth: 76, alignment: .leading)

            Spacer(minLength: 4)

            Button { seek(by: -15) } label: { Image(systemName: "gobackward.15") }
                .disabled(!transportAvailable)
                .accessibilityLabel("Skip back 15 seconds")
                .help("Skip back 15 seconds")
            Button {
                if sourceMode { store.stepSourcePlayhead(byFrames: -1) }
                else { store.stepPlayhead(byFrames: -1) }
            } label: { Image(systemName: "backward.frame.fill") }
                .disabled(!transportAvailable)
                .accessibilityLabel(sourceMode ? "Previous source frame" : "Previous timeline frame")
                .help(sourceMode ? "Previous source frame · Left Arrow" : "Previous timeline frame · Left Arrow")
            Button {
                if sourceMode { store.toggleSourcePlayback() }
                else { store.toggleProgramPlayback() }
            } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 26, height: 22)
            }
            .disabled(!transportAvailable)
            .help(sourceMode ? "Play or pause source · Space" : "Play or pause · Space")
            Button {
                if sourceMode { store.stepSourcePlayhead(byFrames: 1) }
                else { store.stepPlayhead(byFrames: 1) }
            } label: { Image(systemName: "forward.frame.fill") }
                .disabled(!transportAvailable)
                .accessibilityLabel(sourceMode ? "Next source frame" : "Next timeline frame")
                .help(sourceMode ? "Next source frame · Right Arrow" : "Next timeline frame · Right Arrow")
            Button { seek(by: 15) } label: { Image(systemName: "goforward.15") }
                .disabled(!transportAvailable)
                .accessibilityLabel("Skip forward 15 seconds")
                .help("Skip forward 15 seconds")

            Spacer(minLength: 4)

            Slider(value: Binding(get: { playheadSeconds }, set: seek(to:)), in: 0...totalDuration, onEditingChanged: { isEditing in
                if !sourceMode { store.isProgramPlayheadScrubbing = isEditing }
            })
                .frame(maxWidth: 220)
                .disabled(sourceMode && store.selectedAsset == nil)
                .accessibilityLabel(sourceMode ? "Scrub the source clip" : "Scrub the project playhead")
                .help(sourceMode ? "Scrub the source clip" : "Scrub the project playhead")

            Text(formatTime(totalDuration))
                .font(.system(size: 10, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(minWidth: 76, alignment: .trailing)

            if !sourceMode {
                AudioMeterView(reading: store.audioMeterReading)
                    .padding(.leading, 6)
            }
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(.bar)
    }

    private func seek(by offset: Double) {
        seek(to: min(duration, max(0, currentSeconds + offset)))
    }

    private func seek(to seconds: Double) {
        if sourceMode { store.setSourcePlayhead(seconds: seconds) }
        else { store.setPlayhead(seconds: seconds) }
    }
}

func previewColor(_ color: RGBAColor) -> Color {
    Color(.sRGB, red: color.red, green: color.green, blue: color.blue, opacity: color.alpha)
}

private struct NativePlayerView: NSViewRepresentable {
    let player: AVPlayer
    var showsControls = true

    final class Coordinator {
        var itemID: ObjectIdentifier?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = showsControls ? .inline : .none
        view.videoGravity = .resizeAspect
        context.coordinator.itemID = player.currentItem.map(ObjectIdentifier.init)
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        view.controlsStyle = showsControls ? .inline : .none
        let itemID = player.currentItem.map(ObjectIdentifier.init)
        if view.player !== player || context.coordinator.itemID != itemID {
            view.player = player
            context.coordinator.itemID = itemID
        }
    }
}

/// Hosts the timeline content in a native scroll view. Smooth playback follow
/// moves the clip view at display refresh using AVPlayer's playback clock.
/// Playback-only changes update a lightweight AppKit playhead overlay and never
/// replace the hosted clips, filmstrips or waveforms.
private struct TimelineNativeContentSignature: Equatable {
    let revision: UInt64
    let contentWidth: CGFloat
    let contentHeight: CGFloat
    let pixelsPerSecond: Double
    let trackHeight: CGFloat
    let trackIDs: [UUID]
    let trackFrames: [UUID: CGRect]
    let snappingEnabled: Bool
    let editingTool: TimelineEditTool
    let isExpanded: Bool
}

@MainActor
private struct TimelineNativeHorizontalScrollView<Content: View>: NSViewRepresentable {
    let content: Content
    let contentSignature: TimelineNativeContentSignature
    let contentWidth: CGFloat
    let contentHeight: CGFloat
    let viewportWidth: CGFloat
    let pixelsPerSecond: Double
    let rulerHeight: CGFloat
    let mode: TimelineScrollMode
    let isScrubbing: Bool
    let player: AVPlayer
    let controller: TimelinePlaybackScrollController

    func makeCoordinator() -> Coordinator {
        let coordinator = Coordinator()
        coordinator.controller = controller
        return coordinator
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.backgroundColor = .clear
        scrollView.borderType = .noBorder
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = false
        scrollView.horizontalScrollElasticity = .none
        scrollView.verticalScrollElasticity = .none

        let hostingView = NSHostingView(rootView: hostedContent)
        hostingView.sizingOptions = []
        hostingView.frame = NSRect(x: 0, y: 0, width: contentWidth, height: contentHeight)
        scrollView.documentView = hostingView
        context.coordinator.hostingView = hostingView
        context.coordinator.contentSignature = contentSignature

        let playheadOverlay = TimelinePlayheadOverlayView(frame: scrollView.contentView.frame)
        playheadOverlay.autoresizingMask = [.width, .height]
        scrollView.addSubview(playheadOverlay, positioned: .above, relativeTo: scrollView.contentView)
        context.coordinator.playheadOverlay = playheadOverlay

        controller.attach(to: scrollView, player: player, overlay: playheadOverlay)
        controller.configure(
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            pixelsPerSecond: pixelsPerSecond,
            mode: mode,
            isScrubbing: isScrubbing,
            rulerHeight: rulerHeight
        )
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        if context.coordinator.contentSignature != contentSignature {
            context.coordinator.hostingView?.rootView = hostedContent
            context.coordinator.contentSignature = contentSignature
        }
        let hostingFrame = NSRect(x: 0, y: 0, width: contentWidth, height: contentHeight)
        if context.coordinator.hostingView?.frame != hostingFrame {
            context.coordinator.hostingView?.frame = hostingFrame
        }
        controller.attach(to: scrollView, player: player, overlay: context.coordinator.playheadOverlay)
        controller.configure(
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            pixelsPerSecond: pixelsPerSecond,
            mode: mode,
            isScrubbing: isScrubbing,
            rulerHeight: rulerHeight
        )
    }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
        coordinator.hostingView = nil
        coordinator.playheadOverlay?.removeFromSuperview()
        coordinator.playheadOverlay = nil
        coordinator.controller?.detach(from: scrollView)
    }

    private var hostedContent: AnyView {
        AnyView(content.frame(width: contentWidth, height: contentHeight, alignment: .topLeading))
    }

    final class Coordinator {
        var hostingView: NSHostingView<AnyView>?
        var playheadOverlay: TimelinePlayheadOverlayView?
        var contentSignature: TimelineNativeContentSignature?
        weak var controller: TimelinePlaybackScrollController?
    }
}

/// A tiny AppKit overlay keeps the moving playhead out of the SwiftUI clip
/// hierarchy. It is redrawn in a viewport-sized layer, not across the timeline.
@MainActor
private final class TimelinePlayheadOverlayView: NSView {
    private var viewportX: CGFloat = -.greatestFiniteMagnitude
    private var rulerHeight: CGFloat = 25

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func update(contentX: Double, scrollOffset: Double, rulerHeight: CGFloat) {
        let nextX = CGFloat(contentX - scrollOffset)
        guard nextX.isFinite else { return }
        guard abs(nextX - viewportX) >= 0.08 || self.rulerHeight != rulerHeight else { return }
        viewportX = nextX
        self.rulerHeight = rulerHeight
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard viewportX >= -1, viewportX <= bounds.width + 1 else { return }
        NSColor.systemRed.setFill()
        NSBezierPath(rect: NSRect(x: viewportX - 0.7, y: rulerHeight - 2, width: 1.4, height: max(0, bounds.height - rulerHeight + 2))).fill()
        let head = NSBezierPath()
        head.move(to: NSPoint(x: viewportX - 5, y: 0))
        head.line(to: NSPoint(x: viewportX + 5, y: 0))
        head.line(to: NSPoint(x: viewportX, y: 8))
        head.close()
        head.fill()
    }
}

@MainActor
private final class TimelinePlaybackScrollController: NSObject {
    private weak var scrollView: NSScrollView?
    private weak var player: AVPlayer?
    private weak var overlay: TimelinePlayheadOverlayView?
    private var displayLink: CADisplayLink?
    private var playerStatusObservation: NSKeyValueObservation?
    private var boundsObserver: NSObjectProtocol?
    private var contentWidth = 0.0
    private var viewportWidth = 0.0
    private var pixelsPerSecond = 18.0
    private var mode = TimelineScrollMode.pageScroll
    private var isScrubbing = false
    private var rulerHeight = 25.0
    private var lastPlayheadSeconds = 0.0

    func attach(to scrollView: NSScrollView, player: AVPlayer, overlay: TimelinePlayheadOverlayView?) {
        if self.scrollView === scrollView, self.player === player {
            self.overlay = overlay
            return
        }
        detach(from: self.scrollView)
        self.scrollView = scrollView
        self.player = player
        self.overlay = overlay
        scrollView.contentView.postsBoundsChangedNotifications = true
        boundsObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: scrollView.contentView,
            queue: .main
        ) { [weak self] _ in
            // The notification queue is explicitly main. Updating the tiny
            // AppKit playhead overlay synchronously avoids enqueueing another
            // main-actor task for every display-link scroll tick.
            MainActor.assumeIsolated { self?.updateOverlay() }
        }

        let displayLink = scrollView.displayLink(target: self, selector: #selector(displayLinkDidRefresh(_:)))
        displayLink.add(to: .main, forMode: .common)
        displayLink.isPaused = true
        self.displayLink = displayLink

        playerStatusObservation = player.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self] player, _ in
            DispatchQueue.main.async { [weak self, weak player] in
                guard let self, let player else { return }
                self.refreshDisplayLinkState(isPlaying: player.timeControlStatus == .playing)
            }
        }
    }

    func configure(
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        pixelsPerSecond: Double,
        mode: TimelineScrollMode,
        isScrubbing: Bool,
        rulerHeight: CGFloat
    ) {
        self.contentWidth = Double(contentWidth)
        self.viewportWidth = Double(viewportWidth)
        self.pixelsPerSecond = pixelsPerSecond
        self.mode = mode
        self.isScrubbing = isScrubbing
        self.rulerHeight = Double(rulerHeight)
        refreshDisplayLinkState(isPlaying: player?.timeControlStatus == .playing)
    }

    var currentOffset: Double {
        Double(scrollView?.contentView.bounds.origin.x ?? 0)
    }

    func scrollToStart() {
        scroll(to: 0)
    }

    func scrollPlayheadToLeading(_ contentX: Double) {
        scroll(to: contentX)
    }

    func detach(from scrollView: NSScrollView?) {
        guard self.scrollView === scrollView || scrollView == nil else { return }
        displayLink?.invalidate()
        displayLink = nil
        playerStatusObservation?.invalidate()
        playerStatusObservation = nil
        if let boundsObserver { NotificationCenter.default.removeObserver(boundsObserver) }
        boundsObserver = nil
        self.scrollView = nil
        player = nil
        overlay = nil
    }

    private func refreshDisplayLinkState(isPlaying: Bool) {
        // All modes use the display link for the playhead marker. Only Smooth
        // Scroll moves the timeline viewport on every refresh.
        displayLink?.isPaused = isScrubbing || !isPlaying
    }

    func setPlayhead(seconds: Double, rulerHeight: CGFloat) {
        guard seconds.isFinite else { return }
        lastPlayheadSeconds = max(0, seconds)
        self.rulerHeight = Double(rulerHeight)
        updateOverlay()
    }

    private func scroll(to contentX: Double) {
        guard let scrollView else { return }
        let targetOffset = min(max(0, contentX), max(0, contentWidth - viewportWidth))
        let clipView = scrollView.contentView
        clipView.scroll(to: NSPoint(x: targetOffset, y: clipView.bounds.origin.y))
        scrollView.reflectScrolledClipView(clipView)
        updateOverlay()
    }

    @objc private func displayLinkDidRefresh(_ displayLink: CADisplayLink) {
        guard !isScrubbing, let player, player.timeControlStatus == .playing else {
            displayLink.isPaused = true
            return
        }

        let seconds = player.currentTime().seconds
        guard seconds.isFinite else { return }
        lastPlayheadSeconds = max(0, seconds)
        if mode == .smoothScroll, let scrollView {
            let targetOffset = TimelinePlaybackFollowPolicy.smoothFollowOffset(
                playheadSeconds: seconds,
                pixelsPerSecond: pixelsPerSecond,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth
            )
            let clipView = scrollView.contentView
            if abs(Double(clipView.bounds.origin.x) - targetOffset) >= 0.05 {
                clipView.scroll(to: NSPoint(x: targetOffset, y: clipView.bounds.origin.y))
            }
        }
        updateOverlay()
    }

    private func updateOverlay() {
        let offset = Double(scrollView?.contentView.bounds.origin.x ?? 0)
        overlay?.update(
            contentX: lastPlayheadSeconds * pixelsPerSecond,
            scrollOffset: offset,
            rulerHeight: CGFloat(rulerHeight)
        )
    }
}

private extension TimelineScrollMode {
    var toolbarTitle: String {
        switch self {
        case .noScroll: "No Scroll"
        case .pageScroll: "Page"
        case .smoothScroll: "Smooth"
        }
    }

    var symbol: String {
        switch self {
        case .noScroll: "pause"
        case .pageScroll: "arrow.right.to.line"
        case .smoothScroll: "arrow.left.and.right"
        }
    }
}

private enum TimelineEditTool: String, Equatable {
    case select
    case trim
    case blade

    var shortcut: Character {
        switch self {
        case .select: "a"
        case .trim: "t"
        case .blade: "b"
        }
    }

    var title: String {
        switch self {
        case .select: "Selection"
        case .trim: "Trim"
        case .blade: "Blade"
        }
    }
}

private enum TimelineTrackTint {
    static func color(for kind: TimelineTrack.Kind) -> Color {
        switch kind {
        case .video: Color(red: 0.12, green: 0.46, blue: 0.88)
        case .audio: Color(red: 0.16, green: 0.68, blue: 0.34)
        case .titles: Color(red: 0.76, green: 0.20, blue: 0.76)
        case .captions: Color(red: 0.98, green: 0.52, blue: 0.14)
        }
    }
}

private struct TimelineToolbar: View {
    @Bindable var store: EditorStore
    @Binding var pixelsPerSecond: Double
    @Binding var snappingEnabled: Bool
    @Binding var scrollModeRawValue: String
    @Binding var editingTool: TimelineEditTool
    let onFitTimeline: () -> Void
    let isExpanded: Bool
    let onToggleExpanded: (() -> Void)?

    private var selectedClip: TimelineClip? {
        store.project.clips.first(where: { $0.id == store.selectedClipID })
    }
    private var playheadInsideSelectedClip: Bool {
        guard let selectedClip else { return false }
        return store.playheadFrame > selectedClip.timelineStartFrame
            && store.playheadFrame < selectedClip.timelineEndFrame
    }

    private var scrollMode: TimelineScrollMode {
        TimelineScrollMode(rawValue: scrollModeRawValue) ?? .pageScroll
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                heading
                Divider().frame(height: 16)
                toolControls
                Divider().frame(height: 16)
                editControls
                Spacer(minLength: 8)
                navigationControls
            }
            VStack(spacing: 4) {
                HStack(spacing: 8) {
                    heading
                    toolControls
                    editControls
                }
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    navigationControls
                }
            }
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
    }

    private var heading: some View {
        Text("TIMELINE")
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(.secondary)
            .fixedSize()
    }

    private var editControls: some View {
        HStack(spacing: 6) {
            Button { store.splitSelectedClip() } label: { Image(systemName: "scissors") }
                .help("Split selected clip at playhead · ⌘B")
                .disabled(!playheadInsideSelectedClip)
            Button { store.trimSelectedClipEndToPlayhead() } label: { Image(systemName: "arrow.left.to.line") }
                .help("Trim selected clip end to playhead")
                .disabled(!playheadInsideSelectedClip)
            Button {
                if selectedClip != nil {
                    store.deleteSelectedClip()
                } else if store.selectedTitleID != nil {
                    store.deleteSelectedTitle()
                }
            } label: { Image(systemName: "trash") }
                .disabled(selectedClip == nil && store.selectedTitleID == nil)
                .accessibilityLabel("Delete selected item")
                .help("Remove selected clip or title · Delete")
            Divider().frame(height: 16)
            Button { store.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                .disabled(!store.canUndo)
                .help("Undo")
            Button { store.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                .disabled(!store.canRedo)
                .help("Redo")
            Menu {
                Button("Add Video Track") { store.addTrack(kind: .video) }
                Button("Add Audio Track") { store.addTrack(kind: .audio) }
                Button("Add Titles Track") { store.addTrack(kind: .titles) }
                    .disabled(store.project.titleTrack != nil)
            } label: {
                Label("Track", systemImage: "plus").fixedSize()
            }
            .help("Add a video or audio lane")
            Button { store.addTitle() } label: { Label("Title", systemImage: "textformat") }
                .font(.system(size: 10, weight: .medium))
            .disabled(!store.project.clips.contains { clip in
                store.project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video
            })
            .accessibilityLabel("Add title")
            .help("Add a four-second editable title at the playhead")
            Button { store.addTimelineMarker() } label: {
                Image(systemName: "bookmark")
            }
            .disabled(store.isBusy)
            .help("Add a review marker at the playhead · ⌥M")
            Toggle(isOn: $snappingEnabled) { Image(systemName: "dot.radiowaves.left.and.right") }
                .toggleStyle(.button)
                .help("Snap clips to playhead and neighboring clip edges")
            if let onToggleExpanded {
                Button(action: onToggleExpanded) {
                    Image(systemName: isExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                }
                .accessibilityLabel(isExpanded ? "Restore timeline layout" : "Maximize timeline")
                .help(isExpanded ? "Restore Edit workspace" : "Maximize timeline · ⇧⌘F")
                .keyboardShortcut("f", modifiers: [.shift, .command])
            }
        }
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: true, vertical: false)
    }

    private var toolControls: some View {
        HStack(spacing: 2) {
            toolButton(.select, symbol: "arrow.up.left", shortcut: TimelineEditTool.select.shortcut)
            toolButton(.trim, symbol: "arrow.left.and.right", shortcut: TimelineEditTool.trim.shortcut)
            toolButton(.blade, symbol: "scissors", shortcut: TimelineEditTool.blade.shortcut)
        }
        .padding(1)
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 3))
        .accessibilityLabel("Timeline tools")
    }

    private func toolButton(_ tool: TimelineEditTool, symbol: String, shortcut: Character) -> some View {
        Button {
            editingTool = tool
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(editingTool == tool ? .white : Color(nsColor: .secondaryLabelColor))
                .frame(width: 27, height: 26)
                .background(
                    editingTool == tool ? Color.blue.opacity(0.72) : .clear,
                    in: RoundedRectangle(cornerRadius: 3)
                )
                .contentShape(RoundedRectangle(cornerRadius: 2))
        }
        .buttonStyle(.plain)
        .help("\(tool.title) tool · \(String(shortcut).uppercased())")
        .accessibilityLabel("\(tool.title) tool")
        .accessibilityValue(editingTool == tool ? "Selected" : "")
    }

    private var navigationControls: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(TimelineScrollMode.allCases) { mode in
                    Button {
                        scrollModeRawValue = mode.rawValue
                    } label: {
                        if scrollMode == mode {
                            Label(mode.title, systemImage: "checkmark")
                        } else {
                            Text(mode.title)
                        }
                    }
                }
            } label: {
                Label(scrollMode.toolbarTitle, systemImage: scrollMode.symbol)
            }
            .accessibilityLabel("Timeline scrolling mode")
            .accessibilityValue(scrollMode.title)
            .help("Choose No Scroll, Page Scroll or Smooth Scroll. Playback follow does not affect manual scrubbing.")
            Button(action: onFitTimeline) { Label("Fit", systemImage: "arrow.left.and.right") }
                .keyboardShortcut("z", modifiers: .shift)
                .help("Fit the entire sequence in the timeline · ⇧Z")
            Button { store.jumpToPreviousMarker() } label: { Image(systemName: "backward.end") }
                .disabled(!store.canJumpToPreviousMarker)
                .help("Previous marker")
            Button { store.jumpToNextMarker() } label: { Image(systemName: "forward.end") }
                .disabled(!store.canJumpToNextMarker)
                .help("Next marker")
            Divider().frame(height: 16)
            Text("Zoom")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Slider(value: $pixelsPerSecond, in: 1...72)
                .frame(width: 120)
                .help("Timeline zoom")
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

struct TimelinePanel: View {
    @Bindable var store: EditorStore
    var focus: TimelineDisplayFocus = .all
    var trackHeight: CGFloat = 42
    var isExpanded = false
    var onToggleExpanded: (() -> Void)? = nil
    @AppStorage("Framewise.Timeline.pixelsPerSecond") private var pixelsPerSecond = 18.0
    @AppStorage("Framewise.Timeline.snappingEnabled") private var snappingEnabled = true
    @AppStorage("Framewise.Timeline.scrollMode") private var scrollModeRawValue = TimelineScrollMode.pageScroll.rawValue
    @State private var trackFrames: [UUID: CGRect] = [:]
    @State private var timelineViewportWidth = 0.0
    @State private var fitRequestID = 0
    @State private var editingTool = TimelineEditTool.select
    @State private var playbackScrollController = TimelinePlaybackScrollController()
    @FocusState private var timelineHasKeyboardFocus: Bool

    private var framesPerSecond: Double { store.project.frameRate.framesPerSecond }
    private var durationSeconds: Double { Double(max(store.project.durationFrames, 1)) / framesPerSecond }
    private var timelineWidth: Double { max(600, (durationSeconds + 10) * pixelsPerSecond) }
    private var trackRailWidth: CGFloat { 148 }
    private var orderedTracks: [TimelineTrack] {
        let video = store.project.tracks.filter { $0.kind == .video }.reversed()
        switch focus {
        case .all:
            let titles = store.project.tracks.filter { $0.kind == .titles }
            let audio = store.project.tracks.filter { $0.kind == .audio }
            let captions = store.project.tracks.filter { $0.kind == .captions }
            return Array(video) + titles + audio + captions
        case .picture:
            return Array(video) + store.project.tracks.filter { $0.kind == .titles }
        case .audio:
            return store.project.tracks.filter { $0.kind == .audio }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            TimelineToolbar(
                store: store,
                pixelsPerSecond: $pixelsPerSecond,
                snappingEnabled: $snappingEnabled,
                scrollModeRawValue: $scrollModeRawValue,
                editingTool: $editingTool,
                onFitTimeline: fitTimeline,
                isExpanded: isExpanded,
                onToggleExpanded: onToggleExpanded
            )
            Divider()
            GeometryReader { geometry in
                // Use the available timeline viewport for the track stack in
                // every workspace. Fixed row heights left a dead band below
                // short Color and Audio timelines as well as maximized Edit.
                let expandedChromeHeight: CGFloat = 36 + 34 + 8
                let trackCount = CGFloat(max(1, orderedTracks.count))
                // Fairlight's audio lanes need enough vertical room for clear
                // waveforms. Fit two lanes to the available viewport so a
                // typical A1/A2 mix does not leave a dead band underneath.
                // With one lane, keep it to half the viewport instead of
                // stretching a single track across the entire workspace.
                let audioTrackHeight = min(240, max(76, (geometry.size.height - expandedChromeHeight) / max(trackCount, 2)))
                let fittedTrackHeight = isExpanded
                    ? min(156, max(64, (geometry.size.height - expandedChromeHeight) / trackCount))
                    : focus == .audio
                        ? audioTrackHeight
                        : min(76, max(trackHeight, (geometry.size.height - 78) / trackCount))
                let visibleTrackHeight = fittedTrackHeight
                let activeScrollMode = TimelineScrollMode(rawValue: scrollModeRawValue) ?? .pageScroll
                let horizontalViewportWidth = max(180, geometry.size.width - trackRailWidth)
                let rulerHeight: CGFloat = isExpanded ? 36 : 25
                let timelineContentHeight = rulerHeight + 2 + visibleTrackHeight * trackCount
                ScrollView(.vertical) {
                    HStack(alignment: .top, spacing: 0) {
                        VStack(spacing: 0) {
                            Text("TRACKS")
                                .font(.system(size: isExpanded ? 11 : 9, weight: .semibold))
                                .tracking(0.7)
                                .foregroundStyle(.tertiary)
                                .frame(maxWidth: .infinity, minHeight: isExpanded ? 34 : 23, alignment: .leading)
                                .padding(.leading, 9)

                            ForEach(orderedTracks) { track in
                                TimelineTrackHeader(
                                    track: track,
                                    onToggleMute: store.toggleTrackMuted,
                                    onToggleHidden: store.toggleTrackHidden,
                                    trackHeight: visibleTrackHeight,
                                    isExpanded: isExpanded
                                )
                                .frame(height: visibleTrackHeight)
                                .background {
                                    GeometryReader { rowGeometry in
                                        Color.clear.preference(
                                            key: TimelineTrackFramePreferenceKey.self,
                                            value: [track.id: rowGeometry.frame(in: .global)]
                                        )
                                    }
                                }
                            }
                        }
                        // Resolve uses a compact, fixed track-control rail beside the time ruler.
                        .frame(width: trackRailWidth)
                        .background(Color(nsColor: .controlBackgroundColor).opacity(0.32))
                        .overlay(alignment: .trailing) { Rectangle().fill(.white.opacity(0.08)).frame(width: 1) }

                        TimelineNativeHorizontalScrollView(
                            content: timelineContent(
                                timelineWidth: timelineWidth,
                                trackHeight: visibleTrackHeight,
                                isExpanded: isExpanded
                            ),
                            contentSignature: TimelineNativeContentSignature(
                                revision: store.timelineRenderRevision,
                                contentWidth: CGFloat(timelineWidth + 12),
                                contentHeight: timelineContentHeight,
                                pixelsPerSecond: pixelsPerSecond,
                                trackHeight: visibleTrackHeight,
                                trackIDs: orderedTracks.map(\.id),
                                trackFrames: trackFrames,
                                snappingEnabled: snappingEnabled,
                                editingTool: editingTool,
                                isExpanded: isExpanded
                            ),
                            contentWidth: CGFloat(timelineWidth + 12),
                            contentHeight: timelineContentHeight,
                            viewportWidth: horizontalViewportWidth,
                            pixelsPerSecond: pixelsPerSecond,
                            rulerHeight: rulerHeight,
                            mode: activeScrollMode,
                            isScrubbing: store.isProgramPlayheadScrubbing,
                            player: store.programPlayer,
                            controller: playbackScrollController
                        )
                            .frame(width: horizontalViewportWidth, height: timelineContentHeight, alignment: .leading)
                            .onChange(of: fitRequestID) { _, _ in
                                playbackScrollController.scrollToStart()
                            }
                            .overlay {
                                TimelinePlaybackFollowObserver(
                                    store: store,
                                    framesPerSecond: framesPerSecond,
                                    pixelsPerSecond: pixelsPerSecond,
                                    viewportWidth: Double(horizontalViewportWidth),
                                    rulerHeight: rulerHeight,
                                    mode: activeScrollMode,
                                    controller: playbackScrollController
                                )
                                .frame(width: 0, height: 0)
                            }
                    }
                    .frame(minWidth: geometry.size.width, alignment: .leading)
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.hidden)
                .background(Color(nsColor: .textBackgroundColor).opacity(0.055))
                .onAppear {
                    let width = Double(geometry.size.width)
                    timelineViewportWidth = width
                    store.prepareTimelineAudioWaveforms()
                    fitTimelineOnFirstOpenIfNeeded(availableWidth: width)
                }
                .onChange(of: geometry.size.width) { _, width in
                    let availableWidth = Double(width)
                    timelineViewportWidth = availableWidth
                    fitTimelineOnFirstOpenIfNeeded(availableWidth: availableWidth)
                }
            }
            TimelineStatusStrip(store: store, framesPerSecond: framesPerSecond)
        }
        .focusable()
        .focused($timelineHasKeyboardFocus)
        .simultaneousGesture(TapGesture().onEnded { timelineHasKeyboardFocus = true })
        .onKeyPress(.init("a")) { editingTool = .select; return .handled }
        .onKeyPress(.init("t")) { editingTool = .trim; return .handled }
        .onKeyPress(.init("b")) { editingTool = .blade; return .handled }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.38))
        .onPreferenceChange(TimelineTrackFramePreferenceKey.self) { frames in
            guard trackFrames != frames else { return }
            DispatchQueue.main.async { trackFrames = frames }
        }
    }

    private func fitTimeline() {
        fitTimeline(availableWidth: timelineViewportWidth)
    }

    private func fitTimelineOnFirstOpenIfNeeded(availableWidth: Double) {
        guard availableWidth >= 400 else { return }
        let key = "Framewise.Timeline.initialFit.\(store.project.id.uuidString)"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        fitTimeline(availableWidth: availableWidth)
        UserDefaults.standard.set(true, forKey: key)
    }

    private func timelineContent(
        timelineWidth: Double,
        trackHeight: CGFloat,
        isExpanded: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TimelineRuler(
                store: store,
                framesPerSecond: framesPerSecond,
                pixelsPerSecond: pixelsPerSecond,
                durationSeconds: durationSeconds,
                contentWidth: timelineWidth,
                height: isExpanded ? 36 : 25
            )
            .frame(width: timelineWidth, height: isExpanded ? 36 : 25)

            ForEach(orderedTracks) { track in
                TimelineTrackRow(
                    track: track,
                    clips: store.project.clips.filter { $0.trackID == track.id },
                    captions: track.kind == .captions ? store.project.captions : [],
                    titles: track.kind == .titles ? (store.project.titles ?? []).filter { $0.trackID == track.id } : [],
                    assets: store.project.mediaAssets,
                    authorizedAssetIDs: Set(store.project.mediaAssets.filter { store.isMediaAuthorized(assetID: $0.id) }.map(\.id)),
                    waveformPeaks: store.waveformPeaks,
                    selectedClipID: store.selectedClipID,
                    selectedTitleID: store.selectedTitleID,
                    selectedCaptionID: store.selectedCaptionID,
                    frameRate: framesPerSecond,
                    pixelsPerSecond: pixelsPerSecond,
                    trackHeight: trackHeight,
                    isExpanded: isExpanded,
                    contentWidth: timelineWidth,
                    snappingEnabled: snappingEnabled,
                    editingTool: editingTool,
                    trackFrames: trackFrames,
                    currentPlayheadFrame: { store.playheadFrame },
                    onSelect: { store.selectClip($0) },
                    onBladeSplit: { clip, frame in
                        store.selectClip(clip)
                        store.setPlayhead(seconds: Double(frame) / framesPerSecond)
                        store.splitSelectedClip()
                    },
                    onSelectCaption: { store.selectTranscriptCaption($0.id) },
                    onTrim: store.trimClip,
                    onSelectTitle: store.selectTitle,
                    onMoveTitle: store.moveTitle,
                    onResizeTitle: store.resizeTitle,
                    onDeleteTitle: { title in
                        store.selectTitle(title)
                        store.deleteSelectedTitle()
                    },
                    onMoveClip: { clipID, delta, destinationTrackID in
                        guard let clip = store.project.clips.first(where: { $0.id == clipID }) else { return }
                        guard delta != 0 || destinationTrackID != clip.trackID else { return }
                        store.moveClip(
                            clipID,
                            by: delta,
                            toTrackID: destinationTrackID,
                            snapping: snappingEnabled,
                            toleranceFrames: Int64((7 / pixelsPerSecond * framesPerSecond).rounded())
                        )
                    },
                    onDeleteClip: { clip in
                        store.selectClip(clip)
                        store.deleteSelectedClip()
                    },
                    onDropAsset: { assetID, frame in
                        store.addMediaToTimeline(assetID: assetID, trackID: track.id, at: frame)
                    },
                    onDropClip: { clipID, proposedStartFrame in
                        guard let clip = store.project.clips.first(where: { $0.id == clipID }) else { return }
                        store.moveClip(
                            clipID,
                            by: proposedStartFrame - clip.timelineStartFrame,
                            toTrackID: track.id,
                            snapping: snappingEnabled,
                            toleranceFrames: Int64((7 / pixelsPerSecond * framesPerSecond).rounded())
                        )
                    }
                )
            }
        }
        .padding(.trailing, 12)
    }

    private func fitTimeline(availableWidth: Double) {
        let laneViewportWidth = max(180, availableWidth - Double(trackRailWidth) - 12)
        pixelsPerSecond = TimelineRulerScale.fittedPixelsPerSecond(
            availableWidth: laneViewportWidth,
            durationSeconds: durationSeconds
        )
        fitRequestID += 1
    }

}

private struct TimelineStatusStrip: View {
    @Bindable var store: EditorStore
    let framesPerSecond: Double

    private var message: String {
        if store.isBusy { return store.status }
        if store.status.hasPrefix("Opened ") { return "Ready" }
        if store.status.hasPrefix("Saved ") { return "Saved" }
        if store.status.hasPrefix("Recovered ") { return "Recovered" }
        return store.status.isEmpty ? "Ready" : store.status
    }

    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(store.isBusy ? Color.orange : Color.green).frame(width: 7, height: 7)
            Text(message).lineLimit(1)
            Spacer(minLength: 10)
            Text("\(framesPerSecond.formatted(.number.precision(.fractionLength(0...3)))) fps")
            Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1, height: 13)
            Text(formatTime(Double(store.playheadFrame) / framesPerSecond)).monospacedDigit()
        }
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .frame(height: 23)
        .background(FramewiseStudioPalette.chrome)
        .overlay(alignment: .top) { FramewiseStudioPalette.separator.frame(height: 1) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Timeline status: \(message), \(framesPerSecond) frames per second, playhead at \(formatTime(Double(store.playheadFrame) / framesPerSecond))")
    }
}

private struct TimelinePlaybackFollowObserver: View {
    @Bindable var store: EditorStore
    let framesPerSecond: Double
    let pixelsPerSecond: Double
    let viewportWidth: Double
    let rulerHeight: CGFloat
    let mode: TimelineScrollMode
    let controller: TimelinePlaybackScrollController

    var body: some View {
        Color.clear
            .onChange(of: store.playheadFrame, initial: true) { previousFrame, frame in
                controller.setPlayhead(
                    seconds: Double(frame) / framesPerSecond,
                    rulerHeight: rulerHeight
                )
                guard TimelinePlaybackFollowPolicy.isContinuousPlayback(
                    frame: frame,
                    previousFrame: previousFrame,
                    framesPerSecond: framesPerSecond,
                    isPlaying: store.programPlayer.timeControlStatus == .playing,
                    isScrubbing: store.isProgramPlayheadScrubbing
                ) else { return }

                let contentX = Double(frame) / framesPerSecond * pixelsPerSecond
                let playheadX = contentX - controller.currentOffset
                switch mode.followAction(
                    playheadX: playheadX,
                    viewportWidth: viewportWidth,
                    isPlaybackAdvance: true
                ) {
                case .none, .smooth:
                    break
                case .page:
                    controller.scrollPlayheadToLeading(contentX)
                }
            }
    }
}

private struct TimelineTrackFramePreferenceKey: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]

    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct TimelineTrackHeader: View {
    let track: TimelineTrack
    let onToggleMute: (UUID) -> Void
    let onToggleHidden: (UUID) -> Void
    let trackHeight: CGFloat
    let isExpanded: Bool

    private var tint: Color {
        TimelineTrackTint.color(for: track.kind)
    }

    private var kindName: String {
        switch track.kind {
        case .video: "VIDEO"
        case .audio: "AUDIO"
        case .titles: "TITLES"
        case .captions: "CAPTIONS"
        }
    }

    var body: some View {
        HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 2)
                .fill(tint)
                .frame(width: 4, height: min(trackHeight - 12, 30))
            VStack(alignment: .leading, spacing: 3) {
                Text(track.name)
                .font(.system(size: isExpanded ? 13 : 12, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(kindName)
                    .font(.system(size: 9, weight: .medium))
                    .tracking(isExpanded ? 0.7 : 0.6)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 2)
            if track.kind == .video || track.kind == .titles {
                Button { onToggleHidden(track.id) } label: {
                    Image(systemName: track.isHidden ? "eye.slash" : "eye")
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.borderless)
                .help(track.isHidden ? "Show track" : "Hide track")
                .accessibilityLabel(track.isHidden ? "Show \(track.name)" : "Hide \(track.name)")
            } else if track.kind == .audio {
                Button { onToggleMute(track.id) } label: {
                    Image(systemName: track.isMuted ? "speaker.slash" : "speaker.wave.2")
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.borderless)
                .help(track.isMuted ? "Unmute track" : "Mute track")
                .accessibilityLabel(track.isMuted ? "Unmute \(track.name)" : "Mute \(track.name)")
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(FramewiseStudioPalette.accent)
        .background(tint.opacity(0.13))
        .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.10)).frame(height: 1) }
    }
}

private struct TimelineRuler: View {
    @Bindable var store: EditorStore
    let framesPerSecond: Double
    let pixelsPerSecond: Double
    let durationSeconds: Double
    let contentWidth: Double
    let height: CGFloat

    private var scale: TimelineRulerScale {
        TimelineRulerScale(pixelsPerSecond: pixelsPerSecond, durationSeconds: durationSeconds + 10)
    }

    var body: some View {
        let majorTickTimes = scale.majorTickSeconds(through: durationSeconds + 10)
        let minorTickTimes = scale.minorTickSeconds(through: durationSeconds + 10)

        ZStack(alignment: .topLeading) {
            Color(nsColor: .controlBackgroundColor).opacity(0.48)
            Canvas { context, size in
                var minorTickPath = Path()
                for seconds in minorTickTimes {
                    let x = seconds * pixelsPerSecond
                    minorTickPath.addRect(CGRect(x: x, y: size.height - 5, width: 1, height: 5))
                }
                context.fill(minorTickPath, with: .color(.primary.opacity(0.12)))

                var majorTickPath = Path()
                for seconds in majorTickTimes {
                    let x = seconds * pixelsPerSecond
                    majorTickPath.addRect(CGRect(x: x, y: size.height - 9, width: 1, height: 9))
                }
                context.fill(majorTickPath, with: .color(.primary.opacity(0.32)))
            }

            Rectangle()
                .fill(.clear)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            store.isProgramPlayheadScrubbing = true
                            store.setPlayhead(seconds: max(0, value.location.x / pixelsPerSecond))
                        }
                        .onEnded { _ in
                            store.isProgramPlayheadScrubbing = false
                        }
                )

            ForEach(Array(majorTickTimes.enumerated()), id: \.offset) { _, seconds in
                Text(formatTime(seconds))
                    .font(.system(size: height >= 34 ? 10 : 9, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .offset(x: seconds * pixelsPerSecond, y: 0)
                    .fixedSize()
            }

            ForEach((store.project.markers ?? []).sorted { $0.frame < $1.frame }) { marker in
                Button { store.selectTimelineMarker(marker) } label: {
                    Image(systemName: "bookmark.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(marker.id == store.selectedTimelineMarkerID ? .orange : .yellow)
                        .frame(width: 14, height: 17)
                }
                .buttonStyle(.plain)
                .help("\(marker.name) · \(formatTime(Double(marker.frame) / framesPerSecond))")
                .accessibilityLabel("\(marker.name), \(formatTime(Double(marker.frame) / framesPerSecond))")
                .offset(x: max(0, Double(marker.frame) / framesPerSecond * pixelsPerSecond - 7), y: 0)
            }

        }
        .frame(width: contentWidth, height: height, alignment: .leading)
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Timeline ruler")
    }
}

private struct TimelineTrackRow: View {
    let track: TimelineTrack
    let clips: [TimelineClip]
    let captions: [Caption]
    let titles: [TitleOverlay]
    let assets: [MediaAsset]
    let authorizedAssetIDs: Set<UUID>
    let waveformPeaks: [UUID: [Float]]
    let selectedClipID: UUID?
    let selectedTitleID: UUID?
    let selectedCaptionID: UUID?
    let frameRate: Double
    let pixelsPerSecond: Double
    let trackHeight: CGFloat
    let isExpanded: Bool
    let contentWidth: Double
    let snappingEnabled: Bool
    let editingTool: TimelineEditTool
    let trackFrames: [UUID: CGRect]
    let currentPlayheadFrame: () -> Int64
    let onSelect: (TimelineClip) -> Void
    let onBladeSplit: (TimelineClip, Int64) -> Void
    let onSelectCaption: (Caption) -> Void
    let onTrim: (UUID, EditorStore.ClipTrimEdge, Int64) -> Void
    let onSelectTitle: (TitleOverlay) -> Void
    let onMoveTitle: (UUID, Int64, UUID?) -> Void
    let onResizeTitle: (UUID, EditorStore.ClipTrimEdge, Int64) -> Void
    let onDeleteTitle: (TitleOverlay) -> Void
    let onMoveClip: (UUID, Int64, UUID) -> Void
    let onDeleteClip: (TimelineClip) -> Void
    let onDropAsset: (UUID, Int64) -> Void
    let onDropClip: (UUID, Int64) -> Void

    private var pixelsPerFrame: Double { pixelsPerSecond / frameRate }
    private var tint: Color {
        TimelineTrackTint.color(for: track.kind)
    }

    var body: some View {
        let clipHeight = max(32, trackHeight - (isExpanded ? 12 : 10))
        let clipY = (trackHeight - clipHeight) / 2
        ZStack(alignment: .topLeading) {
            Color(nsColor: .controlBackgroundColor).opacity(0.23)
            tint.opacity(0.045)
            Canvas { context, size in
                let scale = TimelineRulerScale(
                    pixelsPerSecond: pixelsPerSecond,
                    durationSeconds: contentWidth / max(0.001, pixelsPerSecond)
                )
                var grid = Path()
                for seconds in scale.majorTickSeconds(through: contentWidth / max(0.001, pixelsPerSecond)) {
                    let x = seconds * pixelsPerSecond
                    grid.move(to: CGPoint(x: x, y: 0))
                    grid.addLine(to: CGPoint(x: x, y: size.height))
                }
                context.stroke(grid, with: .color(.white.opacity(0.055)), lineWidth: 1)
            }
            ForEach(clips.sorted(by: { $0.timelineStartFrame < $1.timelineStartFrame })) { clip in
                ClipBlock(
                    clip: clip,
                    asset: assets.first(where: { $0.id == clip.assetID }),
                    mediaAuthorized: authorizedAssetIDs.contains(clip.assetID),
                    waveformPeaks: track.kind == .audio ? waveformPeaks[clip.assetID] : nil,
                    showsFilmstrip: track.kind == .video,
                    selected: clip.id == selectedClipID,
                    tint: tint,
                    frameRate: frameRate,
                    pixelsPerFrame: pixelsPerFrame,
                    height: clipHeight,
                    editingTool: editingTool,
                    onSelect: { onSelect(clip) },
                    onBladeSplit: { frame in onBladeSplit(clip, frame) },
                    onTrim: { edge, delta in onTrim(clip.id, edge, delta) },
                    trackName: track.name,
                    currentPlayheadFrame: currentPlayheadFrame,
                    onDelete: { onDeleteClip(clip) },
                    onMove: { delta, location in
                        let destinationTrackID = trackFrames.first(where: {
                            location.y >= $0.value.minY && location.y < $0.value.maxY
                        })?.key ?? track.id
                        onMoveClip(clip.id, delta, destinationTrackID)
                    }
                )
                .offset(x: max(0, Double(clip.timelineStartFrame) * pixelsPerFrame), y: clipY)
            }
            ForEach(captions.sorted(by: { $0.startFrame < $1.startFrame })) { caption in
                let captionWidth = max(4, Double(caption.endFrame - caption.startFrame) * pixelsPerFrame)
                Button {
                    onSelectCaption(caption)
                } label: {
                    ZStack(alignment: .leading) {
                        if captionWidth >= 58 {
                            Text(caption.text)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .font(.system(size: 9))
                                .padding(.horizontal, 6)
                        }
                    }
                    .frame(width: captionWidth, height: min(48, max(22, clipHeight - 8)))
                    .background(TimelineTrackTint.color(for: .captions).opacity(caption.id == selectedCaptionID ? 0.38 : 0.17))
                    .overlay(Rectangle().stroke(TimelineTrackTint.color(for: .captions).opacity(caption.id == selectedCaptionID ? 0.95 : 0.56), lineWidth: caption.id == selectedCaptionID ? 1.5 : 1))
                }
                .buttonStyle(.plain)
                .help("\(caption.text) · Select caption and move the playhead to its start")
                .accessibilityLabel("Caption: \(caption.text)")
                .offset(x: max(0, Double(caption.startFrame) * pixelsPerFrame), y: (trackHeight - min(48, max(22, clipHeight - 8))) / 2)
            }
            ForEach(titles.sorted(by: { $0.startFrame < $1.startFrame })) { title in
                TitleBlock(
                    title: title,
                    selected: title.id == selectedTitleID,
                    pixelsPerFrame: pixelsPerFrame,
                    currentPlayheadFrame: currentPlayheadFrame,
                    height: clipHeight,
                    onSelect: { onSelectTitle(title) },
                    onResize: { edge, delta in onResizeTitle(title.id, edge, delta) },
                    onDelete: { onDeleteTitle(title) }
                )
                .offset(x: max(0, Double(title.startFrame) * pixelsPerFrame), y: clipY)
            }
        }
        .frame(width: contentWidth, height: trackHeight, alignment: .leading)
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { values, location in
            guard let value = values.first else { return false }
            let frame = max(0, Int64((location.x / pixelsPerSecond * frameRate).rounded()))
            if value.hasPrefix("title:"), track.kind == .titles,
               let payload = TimelineDragPayload(value), let id = payload.id {
                onMoveTitle(id, EditEngine.dropStartFrame(at: frame, grabOffsetFrames: payload.grabOffsetFrames), track.id)
                return true
            }
            guard track.kind == .video || track.kind == .audio else { return false }
            if value.hasPrefix("asset:"), let id = UUID(uuidString: String(value.dropFirst(6))) {
                onDropAsset(id, frame)
                return true
            }
            if value.hasPrefix("clip:"), let payload = TimelineDragPayload(value), let id = payload.id {
                onDropClip(id, EditEngine.dropStartFrame(at: frame, grabOffsetFrames: payload.grabOffsetFrames))
                return true
            }
            return false
        }
    }
}

private struct TitleBlock: View {
    let title: TitleOverlay
    let selected: Bool
    let pixelsPerFrame: Double
    let currentPlayheadFrame: () -> Int64
    let height: CGFloat
    let onSelect: () -> Void
    let onResize: (EditorStore.ClipTrimEdge, Int64) -> Void
    let onDelete: () -> Void
    @State private var dragGrabOffsetFrames: Int64 = 0

    private var width: Double { max(36, Double(title.endFrame - title.startFrame) * pixelsPerFrame) }
    private func trimGesture(_ edge: EditorStore.ClipTrimEdge) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onEnded { value in
                onResize(edge, Int64((value.translation.width / pixelsPerFrame).rounded()))
            }
    }

    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(.white.opacity(0.28)).frame(width: 7)
                .contentShape(Rectangle())
                .gesture(trimGesture(.start))
            Text(title.text)
                .lineLimit(1)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .draggable("title:\(title.id.uuidString):\(dragGrabOffsetFrames)")
            Rectangle().fill(.white.opacity(0.28)).frame(width: 7)
                .contentShape(Rectangle())
                .gesture(trimGesture(.end))
        }
        .frame(width: width, height: height)
        .background(TimelineTrackTint.color(for: .titles).opacity(0.58), in: RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(selected ? Color.white : TimelineTrackTint.color(for: .titles).opacity(0.9), lineWidth: selected ? 2 : 1))
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .onContinuousHover { phase in
            guard case .active(let location) = phase else { return }
            dragGrabOffsetFrames = min(title.endFrame - title.startFrame - 1, max(0, Int64((location.x / pixelsPerFrame).rounded())))
        }
        .contextMenu {
            Button("Select Title", action: onSelect)
            Button("Trim End to Playhead") {
                let frame = currentPlayheadFrame()
                guard frame > title.startFrame, frame < title.endFrame else { return }
                onResize(.end, frame - title.endFrame)
            }
            Divider()
            Button("Remove Title", role: .destructive, action: onDelete)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Title, \(title.text), starts at frame \(title.startFrame), duration \(title.endFrame - title.startFrame) frames")
        .accessibilityHint("Select the title. Drag to move it; drag either edge to resize it. Right-click for title actions.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default) { onSelect() }
        .help("Drag to move. Drag either edge to resize. Right-click for title actions.")
    }
}

private struct ClipBlock: View {
    let clip: TimelineClip
    let asset: MediaAsset?
    let mediaAuthorized: Bool
    let waveformPeaks: [Float]?
    let showsFilmstrip: Bool
    let selected: Bool
    let tint: Color
    let frameRate: Double
    let pixelsPerFrame: Double
    let height: CGFloat
    let editingTool: TimelineEditTool
    let onSelect: () -> Void
    let onBladeSplit: (Int64) -> Void
    let onTrim: (EditorStore.ClipTrimEdge, Int64) -> Void
    let trackName: String
    let currentPlayheadFrame: () -> Int64
    let onDelete: () -> Void
    let onMove: (Int64, CGPoint) -> Void
    @State private var isHovered = false

    private var width: Double { max(25, Double(clip.durationFrames) * pixelsPerFrame) }
    // Keep short clips easy to move: fixed-size trim zones can consume most of
    // a clip at the default zoom and make an ordinary body drag look like a trim.
    private var trimHandleWidth: Double { min(7, max(3, width * 0.10)) }
    private var visibleWaveform: [Float] {
        guard let waveformPeaks, !waveformPeaks.isEmpty,
              let asset, asset.duration.seconds > 0 else { return [] }
        let start = max(0, min(0.999_999, clip.sourceIn.seconds / asset.duration.seconds))
        let endTime = clip.sourceIn.seconds + Double(clip.durationFrames) / frameRate
        let end = max(start, min(1, endTime / asset.duration.seconds))
        let lower = min(waveformPeaks.count - 1, Int(start * Double(waveformPeaks.count)))
        let upper = min(waveformPeaks.count, max(lower + 1, Int(ceil(end * Double(waveformPeaks.count)))))
        return Array(waveformPeaks[lower..<upper])
    }
    private func trimGesture(_ edge: EditorStore.ClipTrimEdge) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onEnded { value in
                onTrim(edge, Int64((value.translation.width / pixelsPerFrame).rounded()))
            }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2).fill(tint.opacity(showsFilmstrip ? 0.12 : 0.34))
            if showsFilmstrip, let asset, asset.width > 0 {
                TimelineFilmstrip(
                    asset: asset,
                    sourceIn: clip.sourceIn.seconds,
                    duration: Double(clip.durationFrames) / frameRate,
                    width: width,
                    canReadMedia: mediaAuthorized,
                    tileWidth: 128
                )
                .opacity(0.96)
                RoundedRectangle(cornerRadius: 2).fill(.black.opacity(0.08))
            }
            if width >= 88 {
                VStack(alignment: .leading, spacing: 1) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 4) {
                            Text(asset?.name ?? "Missing media")
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer(minLength: 2)
                            if !showsFilmstrip && width >= 160 {
                                Text(formatTime(Double(clip.durationFrames) / frameRate))
                                    .font(.system(size: 8, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.76))
                            }
                        }
                        .font(.system(size: 9, weight: .semibold))
                        if showsFilmstrip && width >= 160 {
                            Text(formatTime(Double(clip.durationFrames) / frameRate))
                                .font(.system(size: 8, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.76))
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(.black.opacity(showsFilmstrip ? 0.46 : 0.12))
                    if !visibleWaveform.isEmpty {
                        WaveformBars(peaks: visibleWaveform)
                            .frame(height: min(34, max(17, height * 0.34)))
                            .opacity(0.9)
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 2)
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .allowsHitTesting(false)
            } else if !visibleWaveform.isEmpty && width >= 30 {
                WaveformBars(peaks: visibleWaveform)
                    .frame(height: 16)
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .allowsHitTesting(false)
            }
            HStack(spacing: 0) {
                Rectangle().fill(selected || editingTool == .trim || isHovered ? .white.opacity(0.42) : .clear).frame(width: trimHandleWidth)
                    .contentShape(Rectangle())
                    .gesture(trimGesture(.start))
                Rectangle().fill(.clear)
                    .contentShape(Rectangle())
                    .highPriorityGesture(
                        DragGesture(minimumDistance: 3, coordinateSpace: .global)
                            .onEnded { value in
                                guard abs(value.translation.width) >= 3 || abs(value.translation.height) >= 3 else { return }
                                let delta = Int64((value.translation.width / pixelsPerFrame).rounded())
                                switch editingTool {
                                case .select:
                                    onMove(delta, value.location)
                                case .trim:
                                    onTrim(value.startLocation.x < width / 2 ? .start : .end, delta)
                                case .blade:
                                    break
                                }
                            }
                    )
                Rectangle().fill(selected || editingTool == .trim || isHovered ? .white.opacity(0.42) : .clear).frame(width: trimHandleWidth)
                    .contentShape(Rectangle())
                    .gesture(trimGesture(.end))
            }
            .clipShape(RoundedRectangle(cornerRadius: 2))
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .overlay(RoundedRectangle(cornerRadius: 2).stroke(selected ? tint : tint.opacity(0.92), lineWidth: selected ? 2 : 1))
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(count: 1, coordinateSpace: .local) { location in
            if editingTool == .blade {
                let offset = Int64((location.x / pixelsPerFrame).rounded())
                let frame = clip.timelineStartFrame + min(clip.durationFrames - 1, max(1, offset))
                onBladeSplit(frame)
            } else {
                onSelect()
            }
        }
        .contextMenu {
            Button("Select Clip", action: onSelect)
            Divider()
            Button("Split at Playhead") {
                let frame = currentPlayheadFrame()
                guard frame > clip.timelineStartFrame, frame < clip.timelineEndFrame else { return }
                onBladeSplit(frame)
            }
            Button("Trim End to Playhead") {
                let frame = currentPlayheadFrame()
                guard frame > clip.timelineStartFrame, frame < clip.timelineEndFrame else { return }
                onTrim(.end, frame - clip.timelineEndFrame)
            }
            Divider()
            Button("Delete Clip", role: .destructive, action: onDelete)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(asset?.name ?? "Missing media") on \(trackName), starts at frame \(clip.timelineStartFrame), duration \(clip.durationFrames) frames")
        .accessibilityValue(selected ? "Selected" : "")
        .accessibilityHint(editingTool == .blade
            ? "Click inside the clip to split it at that frame."
            : (editingTool == .trim ? "Drag the left or right half to trim that edge." : "Select the clip. Drag to move it; drag either edge to trim it. Right-click for edit actions."))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default) { onSelect() }
        .help(editingTool == .blade ? "Click to split at this frame." : (editingTool == .trim ? "Drag left or right to trim." : "Drag to move. Drag either edge to trim. Right-click for edit actions."))
    }
}

private struct TimelineDragPayload {
    var id: UUID?
    var grabOffsetFrames: Int64

    init?(_ value: String) {
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count >= 2, let id = UUID(uuidString: String(parts[1])) else { return nil }
        self.id = id
        self.grabOffsetFrames = parts.count >= 3 ? max(0, Int64(parts[2]) ?? 0) : 0
    }
}

private struct WaveformBars: View {
    let peaks: [Float]

    var body: some View {
        Canvas { context, size in
            guard !peaks.isEmpty else { return }
            let barCount = min(peaks.count, max(1, Int(size.width / 2)))
            let midY = size.height / 2
            for bar in 0..<barCount {
                let lower = bar * peaks.count / barCount
                let upper = max(lower + 1, (bar + 1) * peaks.count / barCount)
                let peak = Double(peaks[lower..<min(upper, peaks.count)].max() ?? 0)
                let displayAmplitude = sqrt(min(1, max(0, peak)))
                let halfHeight = max(1, displayAmplitude * size.height * 0.46)
                let x = (Double(bar) + 0.5) * size.width / Double(barCount)
                var path = Path()
                path.move(to: CGPoint(x: x, y: midY - halfHeight))
                path.addLine(to: CGPoint(x: x, y: midY + halfHeight))
                context.stroke(path, with: .color(.white.opacity(0.88)), lineWidth: 1)
            }
        }
        .accessibilityLabel("Audio waveform")
    }
}

@MainActor
struct ColorShotBrowser: View {
    @Bindable var store: EditorStore

    private var shots: [(clip: TimelineClip, asset: MediaAsset, track: TimelineTrack)] {
        store.project.clips
            .compactMap { clip in
                guard let track = store.project.tracks.first(where: { $0.id == clip.trackID }),
                      track.kind == .video,
                      let asset = store.project.mediaAssets.first(where: { $0.id == clip.assetID }) else { return nil }
                return (clip, asset, track)
            }
            .sorted {
                if $0.clip.timelineStartFrame != $1.clip.timelineStartFrame {
                    return $0.clip.timelineStartFrame < $1.clip.timelineStartFrame
                }
                return $0.track.name.localizedStandardCompare($1.track.name) == .orderedAscending
            }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "rectangle.stack")
                    .foregroundStyle(FramewiseStudioPalette.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Shots").font(.system(size: 12, weight: .semibold))
                    Text("\(shots.count) timeline clips")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Text("V1–V\(max(1, store.project.tracks.filter { $0.kind == .video }.count))")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(FramewiseStudioPalette.chrome)

            Divider()

            if shots.isEmpty {
                ContentUnavailableView(
                    "No Picture Clips",
                    systemImage: "film.stack",
                    description: Text("Add video clips to the timeline to review and correct individual shots.")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 5) {
                        ForEach(Array(shots.enumerated()), id: \.element.clip.id) { index, item in
                            ColorShotRow(
                                number: index + 1,
                                clip: item.clip,
                                asset: item.asset,
                                track: item.track,
                                selected: store.selectedClipID == item.clip.id,
                                mediaAvailable: store.mediaIsAvailable(item.asset),
                                frameRate: store.project.frameRate
                            ) {
                                store.selectClip(item.clip)
                            }
                        }
                    }
                    .padding(7)
                }
                .accessibilityLabel("Timeline shot browser")
            }
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .trailing) { Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1) }
    }
}

private struct ColorShotRow: View {
    let number: Int
    let clip: TimelineClip
    let asset: MediaAsset
    let track: TimelineTrack
    let selected: Bool
    let mediaAvailable: Bool
    let frameRate: FrameRate
    let onSelect: () -> Void

    private var sourceIn: Double { max(0, clip.sourceIn.seconds) }
    private var sourceDuration: Double {
        min(Double(clip.durationFrames) / frameRate.framesPerSecond, max(0, asset.duration.seconds - sourceIn))
    }
    private var timelineStart: Double { Double(clip.timelineStartFrame) / frameRate.framesPerSecond }

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 5) {
                ZStack(alignment: .topLeading) {
                    if asset.width > 0, sourceDuration > 0, mediaAvailable {
                        TimelineFilmstrip(asset: asset, sourceIn: sourceIn, duration: sourceDuration, width: 210, canReadMedia: true)
                    } else {
                        Rectangle()
                            .fill(Color.black.opacity(0.4))
                            .overlay {
                                Image(systemName: asset.width > 0 ? "exclamationmark.triangle" : "waveform")
                                    .foregroundStyle(asset.width > 0 ? .orange : .secondary)
                            }
                    }
                    Text(String(format: "%02d", number))
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(.black.opacity(0.76), in: RoundedRectangle(cornerRadius: 3))
                        .padding(4)
                }
                .frame(height: 46)
                .clipShape(RoundedRectangle(cornerRadius: 4))

                HStack(spacing: 5) {
                    Text(asset.name)
                        .font(.system(size: 9, weight: selected ? .semibold : .medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 2)
                    Text(track.name)
                        .font(.system(size: 8, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 5) {
                    Text(formatTime(timelineStart))
                    Text("·")
                    Text(formatTime(Double(clip.durationFrames) / frameRate.framesPerSecond))
                    Spacer(minLength: 2)
                    if !clip.enabled || track.isHidden {
                        Image(systemName: clip.enabled ? "eye.slash" : "slash.circle")
                            .foregroundStyle(.secondary)
                    }
                    if !mediaAvailable {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                }
                .font(.system(size: 8, weight: .regular, design: .monospaced))
                .foregroundStyle(.tertiary)
            }
            .padding(5)
            .background(selected ? FramewiseStudioPalette.accent.opacity(0.15) : FramewiseStudioPalette.raisedPanel.opacity(0.66), in: RoundedRectangle(cornerRadius: 5))
            .overlay {
                RoundedRectangle(cornerRadius: 5)
                    .stroke(selected ? FramewiseStudioPalette.accent : FramewiseStudioPalette.separator, lineWidth: selected ? 1.5 : 0.7)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Select shot \(number) on \(track.name) at \(formatTime(timelineStart))")
        .accessibilityLabel("Shot \(number), \(asset.name), track \(track.name), starts at \(formatTime(timelineStart)), duration \(formatTime(Double(clip.durationFrames) / frameRate.framesPerSecond))")
        .accessibilityValue(selected ? "Selected" : "")
        .accessibilityHint("Selects the clip, seeks the program viewer and opens its color adjustments.")
    }
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "00:00.000" }
    let milliseconds = Int64((seconds * 1_000).rounded())
    let hours = milliseconds / 3_600_000
    let minutes = (milliseconds / 60_000) % 60
    let remainder = Double(milliseconds % 60_000) / 1_000
    if hours > 0 { return String(format: "%02lld:%02lld:%06.3f", hours, minutes, remainder) }
    return String(format: "%02lld:%06.3f", minutes, remainder)
}

func formatBytes(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}
