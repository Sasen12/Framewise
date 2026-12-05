import AVKit
import AppKit
import FramewiseCore
import SwiftUI

/// A purpose-built editing shell. Each page has its own workbench layout;
/// editing continues through EditorStore and the shared timeline engine.
struct FramewiseStudioShell: View {
    @Bindable var store: EditorStore
    @Binding var pageRawValue: String
    @Binding var showMediaBrowser: Bool
    @Binding var showInspector: Bool
    @Binding var showAssistant: Bool
    @Binding var mediaPanelWidth: Double
    @Binding var inspectorPanelWidth: Double
    @Binding var assistantPanelWidth: Double
    @Binding var timelinePanelHeight: Double
    let assistantSession: CreativeAssistantSession
    let onCloseProject: () -> Void
    let onImportMedia: () -> Void
    let onImportCaptions: () -> Void
    let onExport: () -> Void

    @State private var editMonitor = StudioMonitorChoice.program
    @State private var timelineExpanded = false
    @State private var audioTimelineHeight: CGFloat?

    private var page: EditorWorkspacePage {
        EditorWorkspacePage(rawValue: pageRawValue) ?? .edit
    }

    private var missingMediaCount: Int {
        let referenced = Set(store.project.clips.map(\.assetID))
        return store.project.mediaAssets.filter {
            referenced.contains($0.id) && !store.mediaIsAvailable($0)
        }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Group {
                    switch page {
                    case .media: mediaWorkbench
                    case .cut: cutWorkbench
                    case .edit: editWorkbench
                    case .color: colorWorkbench
                    case .audio: audioWorkbench
                    case .deliver: deliverWorkbench
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if page != .edit && showAssistant {
                    WorkspaceResizeHandle(axis: .horizontal, initialValue: CGFloat(assistantPanelWidth)) {
                        assistantPanelWidth = Double(min(470, max(255, $0)))
                    }
                    CreativeAssistantPanel(store: store, session: assistantSession, workspacePage: page) {
                        showAssistant = false
                    }
                    .frame(width: CGFloat(assistantPanelWidth))
                    .frame(maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if !(page == .edit && timelineExpanded) {
                studioDock
            }
        }
        .background(FramewiseStudioPalette.canvas)
        .accessibilityIdentifier("framewise-studio-shell")
        .onChange(of: pageRawValue) { _, value in
            if value != EditorWorkspacePage.edit.rawValue {
                timelineExpanded = false
            }
        }
    }

    // MARK: Media — ingest, source viewing, bins and metadata

    private var mediaWorkbench: some View {
        GeometryReader { g in
            let upperHeight = max(250, g.size.height * 0.56)
            let storageWidth = min(290, max(210, CGFloat(mediaPanelWidth) * 0.76))
            let meterWidth = min(230, max(175, CGFloat(inspectorPanelWidth) * 0.70))
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ResolveMediaStoragePanel(store: store, onImport: onImportMedia)
                        .frame(width: storageWidth)
                    WorkspaceResizeHandle(axis: .horizontal, initialValue: storageWidth) {
                        mediaPanelWidth = Double(min(420, max(205, $0)))
                    }
                    VStack(spacing: 0) {
                        ResolvePanelHeader(title: "Source Viewer", detail: store.selectedAsset?.name ?? "No clip selected")
                        sourceMonitor
                        ResolveTransportBar(store: store, mode: .source)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    WorkspaceResizeHandle(axis: .horizontal, initialValue: meterWidth) {
                        inspectorPanelWidth = Double(min(330, max(175, $0)))
                    }
                    ResolveEmbeddedAudioPanel(store: store)
                        .frame(width: meterWidth)
                }
                .frame(height: upperHeight)

                Rectangle().fill(FramewiseStudioPalette.separator).frame(height: 1)

                HStack(spacing: 0) {
                    if showMediaBrowser {
                        VStack(spacing: 0) {
                            ResolvePanelHeader(
                                title: "Master",
                                detail: "\(store.project.mediaAssets.count) clips",
                                trailing: {
                                    HStack(spacing: 5) {
                                        Button(action: onImportMedia) { Image(systemName: "plus") }
                                            .accessibilityLabel("Import media")
                                            .help("Import media")
                                        Button(action: onImportCaptions) { Image(systemName: "captions.bubble") }
                                            .accessibilityLabel("Import captions")
                                            .help("Import captions")
                                    }
                                }
                            )
                            MediaBrowser(store: store)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    if showInspector {
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: CGFloat(inspectorPanelWidth)) {
                            inspectorPanelWidth = Double(min(410, max(220, $0)))
                        }
                        ResolveMediaMetadataPanel(store: store)
                            .frame(width: min(410, max(220, CGFloat(inspectorPanelWidth))))
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .background(FramewiseStudioPalette.canvas)
    }

    // MARK: Cut — compare source and program, then assemble below

    private var cutWorkbench: some View {
        GeometryReader { g in
            let timelineHeight = min(max(275, CGFloat(timelinePanelHeight)), g.size.height * 0.47)
            let mediaWidth = min(max(230, CGFloat(mediaPanelWidth)), g.size.width * 0.25)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    if showMediaBrowser {
                        VStack(spacing: 0) {
                            ResolvePanelHeader(title: "Media Pool", detail: "\(store.project.mediaAssets.count) clips")
                            MediaBrowser(store: store)
                        }
                        .frame(width: mediaWidth)
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: mediaWidth) {
                            mediaPanelWidth = Double(min(440, max(220, $0)))
                        }
                    }
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            ResolvePanelHeader(title: "Source", detail: store.selectedAsset?.name ?? "Select a clip")
                            sourceMonitor
                            ResolveTransportBar(store: store, mode: .source)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1)
                        VStack(spacing: 0) {
                            ResolvePanelHeader(title: "Program", detail: store.project.name)
                            programMonitor
                            ResolveTransportBar(store: store, mode: .program)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(maxHeight: .infinity)

                ResolveCutToolbar(store: store)
                WorkspaceResizeHandle(axis: .vertical, initialValue: timelineHeight) {
                    timelinePanelHeight = Double(min(max(235, $0), g.size.height * 0.60))
                }
                TimelinePanel(store: store)
                    .frame(height: timelineHeight)
            }
        }
        .background(FramewiseStudioPalette.canvas)
    }

    // MARK: Edit — one large viewer, contextual dock and full-width timeline

    private var editWorkbench: some View {
        GeometryReader { g in
            if timelineExpanded {
                TimelinePanel(
                    store: store,
                    trackHeight: min(96, max(72, (g.size.height - 100) / CGFloat(max(1, store.project.tracks.count)))),
                    isExpanded: true,
                    onToggleExpanded: { timelineExpanded = false }
                )
                .frame(width: g.size.width, height: g.size.height)
            } else {
            let timelineHeight = min(max(280, CGFloat(timelinePanelHeight)), g.size.height * 0.44)
            let mediaWidth = min(max(300, CGFloat(mediaPanelWidth)), g.size.width * 0.31)
            let inspectorWidth = min(max(320, CGFloat(inspectorPanelWidth)), g.size.width * 0.30)
            let assistantWidth = min(max(300, CGFloat(assistantPanelWidth)), g.size.width * 0.27)
            let compactDock = g.size.width < 1_680 && showInspector && showAssistant
            let compactWidth = min(max(320, CGFloat(inspectorPanelWidth)), g.size.width * 0.28)
            let dockWidth = compactDock ? compactWidth
                : (showInspector ? inspectorWidth + 8 : 0) + (showAssistant ? assistantWidth + 8 : 0)
            let leftWidth = showMediaBrowser ? mediaWidth + 8 : 0
            let rightWidth = (showInspector || showAssistant) ? dockWidth + 8 : 0
            let viewerWidth = max(360, g.size.width - leftWidth - rightWidth)

            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    if showMediaBrowser {
                        VStack(spacing: 0) {
                            ResolvePanelHeader(title: "Media Pool", detail: "\(store.project.mediaAssets.count) clips")
                            MediaBrowser(store: store)
                        }
                        .frame(width: mediaWidth)
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: mediaWidth) {
                            mediaPanelWidth = Double(min(470, max(215, $0)))
                        }
                    }
                    VStack(spacing: 0) {
                        ResolvePanelHeader(
                            title: editMonitor == .source ? "Source Viewer" : "Timeline Viewer",
                            detail: editMonitor == .source ? (store.selectedAsset?.name ?? "Select a clip") : store.project.name,
                            trailing: {
                                HStack(spacing: 5) {
                                    Picker("Viewer", selection: $editMonitor) {
                                        Text("Source").tag(StudioMonitorChoice.source)
                                        Text("Timeline").tag(StudioMonitorChoice.program)
                                    }
                                    .pickerStyle(.segmented)
                                    .controlSize(.small)
                                    .frame(width: 150)
                                    Button { showMediaBrowser.toggle() } label: {
                                        Image(systemName: showMediaBrowser ? "sidebar.left" : "sidebar.right")
                                    }
                                    .help(showMediaBrowser ? "Hide Media Pool" : "Show Media Pool")
                                    .accessibilityLabel(showMediaBrowser ? "Hide Media Pool" : "Show Media Pool")
                                    Button { showInspector.toggle() } label: {
                                        Image(systemName: "slider.horizontal.3")
                                    }
                                    .foregroundStyle(showInspector ? Color.white : Color.secondary)
                                    .help(showInspector ? "Hide Inspector" : "Show Inspector")
                                    .accessibilityLabel(showInspector ? "Hide Inspector" : "Show Inspector")
                                    Button { showAssistant.toggle() } label: {
                                        Image(systemName: "text.bubble")
                                    }
                                    .foregroundStyle(showAssistant ? Color.white : Color.secondary)
                                    .help(showAssistant ? "Hide Editing Mentor" : "Show Editing Mentor")
                                    .accessibilityLabel(showAssistant ? "Hide Editing Mentor" : "Show Editing Mentor")
                                }
                                .buttonStyle(.borderless)
                            }
                        )
                        if editMonitor == .source { sourceMonitor } else { programMonitor }
                        ResolveTransportBar(
                            store: store,
                            mode: editMonitor == .source ? .source : .program
                        )
                    }
                    .frame(width: viewerWidth)
                    .frame(maxHeight: .infinity)

                    if showInspector || showAssistant {
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: dockWidth) {
                            if showInspector { inspectorPanelWidth = Double(min(430, max(235, $0))) }
                            if showAssistant { assistantPanelWidth = Double(min(470, max(255, $0))) }
                        }
                        WorkspaceRightDock(
                            store: store,
                            session: assistantSession,
                            workspacePage: page,
                            showInspector: $showInspector,
                            showAssistant: $showAssistant,
                            usesCompactTabs: compactDock,
                            inspectorWidth: compactDock ? compactWidth : inspectorWidth,
                            assistantWidth: assistantWidth,
                            onResizeCompact: { inspectorPanelWidth = Double($0) },
                            onResizeInspector: { inspectorPanelWidth = Double($0) },
                            onResizeAssistant: { assistantPanelWidth = Double($0) }
                        )
                        .frame(width: dockWidth)
                    }
                }
                .frame(maxHeight: .infinity)

                WorkspaceResizeHandle(axis: .vertical, initialValue: timelineHeight) {
                    timelinePanelHeight = Double(min(max(250, $0), g.size.height * 0.66))
                }
                TimelinePanel(
                    store: store,
                    onToggleExpanded: { timelineExpanded = true }
                )
                    .frame(height: timelineHeight)
            }
            }
        }
        .background(FramewiseStudioPalette.canvas)
    }

    // MARK: Color — viewer, scopes and primary-grading deck

    private var colorWorkbench: some View {
        GeometryReader { g in
            let stripHeight = min(112, max(82, g.size.height * 0.13))
            let scopeWidth = min(max(230, CGFloat(inspectorPanelWidth) * 0.78), g.size.width * 0.25)
            let gradingHeight = max(310, g.size.height * 0.43)
            VStack(spacing: 0) {
                if showMediaBrowser {
                    ResolveColorFilmstrip(store: store)
                        .frame(height: stripHeight)
                }
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        ResolvePanelHeader(title: "Color Viewer", detail: store.project.name)
                        programMonitor
                        ResolveTransportBar(store: store, mode: .program)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if showInspector {
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: scopeWidth) {
                            inspectorPanelWidth = Double(min(420, max(230, $0 * 1.28)))
                        }
                        ResolveColorScopesPanel(store: store)
                            .frame(width: scopeWidth)
                    }
                }
                .frame(maxHeight: .infinity)
                WorkspaceResizeHandle(axis: .vertical, initialValue: gradingHeight) {
                    timelinePanelHeight = Double(min(max(280, $0), g.size.height * 0.56))
                }
                ResolveColorGradePanel(store: store)
                    .frame(height: gradingHeight)
            }
        }
        .background(FramewiseStudioPalette.canvas)
    }

    // MARK: Audio — wide timeline, compact monitor and vertical channel console

    private var audioWorkbench: some View {
        GeometryReader { g in
            let consoleWidth = min(max(292, CGFloat(inspectorPanelWidth) * 0.82), g.size.width * 0.29)
            let monitorHeight = min(max(124, g.size.height * 0.20), 190)
            let availableTimelineHeight = max(280, g.size.height - monitorHeight - 8)
            let timelineHeight = min(max(280, audioTimelineHeight ?? availableTimelineHeight), availableTimelineHeight)
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        ResolveAudioMeterBridge(store: store)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        VStack(spacing: 0) {
                            ResolvePanelHeader(title: "Picture Reference", detail: "Audio workspace")
                            programMonitor
                            ResolveTransportBar(store: store, mode: .program)
                        }
                        .frame(width: min(340, max(250, g.size.width * 0.25)), height: monitorHeight)
                    }
                    .frame(height: monitorHeight)
                    WorkspaceResizeHandle(axis: .vertical, initialValue: timelineHeight) {
                        audioTimelineHeight = min(max(280, $0), availableTimelineHeight)
                    }
                    TimelinePanel(store: store, focus: .audio)
                        .frame(height: timelineHeight)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                WorkspaceResizeHandle(axis: .horizontal, initialValue: consoleWidth) {
                    inspectorPanelWidth = Double(min(470, max(290, $0 / 0.82)))
                }
                ResolveAudioMixer(store: store, onAddTrack: { store.addTrack(kind: .audio) })
                    .frame(width: consoleWidth)
            }
        }
        .background(FramewiseStudioPalette.canvas)
    }

    // MARK: Deliver — export settings, preview and review timeline

    private var deliverWorkbench: some View {
        GeometryReader { g in
            let timelineHeight = min(max(240, CGFloat(timelinePanelHeight) * 0.78), g.size.height * 0.37)
            let summaryWidth = min(330, max(260, CGFloat(inspectorPanelWidth) * 0.78))
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ResolveDeliveryProfile(
                        store: store,
                        missingMediaCount: missingMediaCount,
                        onExport: onExport,
                        onOpenMedia: {
                            pageRawValue = EditorWorkspacePage.media.rawValue
                            showMediaBrowser = true
                        }
                    )
                    .frame(width: 305)
                    Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1)
                    VStack(spacing: 0) {
                        ResolvePanelHeader(title: "Timeline Viewer", detail: store.project.name)
                        programMonitor
                        ResolveTransportBar(store: store, mode: .program)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    WorkspaceResizeHandle(axis: .horizontal, initialValue: summaryWidth) {
                        inspectorPanelWidth = Double(min(420, max(250, $0)))
                    }
                    ResolveDeliverySummary(store: store, missingMediaCount: missingMediaCount)
                        .frame(width: summaryWidth)
                }
                .frame(maxHeight: .infinity)
                WorkspaceResizeHandle(axis: .vertical, initialValue: timelineHeight) {
                    timelinePanelHeight = Double(min(max(220, $0), g.size.height * 0.55))
                }
                TimelinePanel(store: store)
                    .frame(height: timelineHeight)
            }
        }
        .background(FramewiseStudioPalette.canvas)
    }

    private var sourceMonitor: some View {
        MonitorPanel(
            player: store.sourcePlayer,
            hasMedia: store.selectedAsset != nil,
            placeholder: "Choose a clip in the Media Pool",
            previewStatus: store.sourcePreviewStatus,
            onRetry: store.retrySourcePreview,
            videoAspectRatio: store.selectedMediaAspectRatio,
            showsNativeControls: false
        )
    }

    private var programMonitor: some View {
        FramewiseProgramMonitor(
            store: store,
            placeholder: "Add a video clip to the timeline",
            onImportMedia: onImportMedia
        )
    }

    private var dockStatus: String {
        if store.isBusy { return store.status }
        if missingMediaCount > 0 { return "\(missingMediaCount) media unavailable" }
        if store.status.hasPrefix("Opened ") || store.status.hasPrefix("Saved ") { return "Ready" }
        return store.status
    }

    private var studioDock: some View {
        HStack(spacing: 0) {
            Button(action: onCloseProject) {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 15))
                    .frame(width: 36, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Project Manager · ⇧⌘W")
            .accessibilityLabel("Project Manager")
            Text(store.project.name)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 164, alignment: .leading)
            Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1, height: 25)
            Spacer(minLength: 10)

            HStack(spacing: 0) {
                ForEach(EditorWorkspacePage.allCases) { item in
                    Button { pageRawValue = item.rawValue } label: {
                        VStack(spacing: 2) {
                            Image(systemName: dockSymbol(for: item))
                                .font(.system(size: 14, weight: page == item ? .semibold : .regular))
                            Text(item.title.uppercased())
                                .font(.system(size: 8, weight: page == item ? .semibold : .medium))
                                .tracking(0.35)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(page == item ? Color.white : Color.white.opacity(0.56))
                        .frame(width: 70, height: 44)
                            .contentShape(Rectangle())
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(page == item ? FramewiseStudioPalette.accent : .clear).frame(height: 2)
                            }
                    }
                    .buttonStyle(.plain)
                    .help("\(item.title) workspace · ⇧⌘\(item.shortcutNumber)")
                    .accessibilityLabel("\(item.title) workspace")
                    .accessibilityValue(page == item ? "Current workspace" : "Available")
                }
            }

            if page != .edit {
                Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1, height: 25)
                Button { showAssistant.toggle() } label: {
                    Image(systemName: showAssistant ? "bubble.left.and.bubble.right.fill" : "bubble.left.and.bubble.right")
                        .font(.system(size: 14, weight: showAssistant ? .semibold : .regular))
                        .foregroundStyle(showAssistant ? Color.white : Color.white.opacity(0.56))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(showAssistant ? FramewiseStudioPalette.accent : .clear).frame(height: 2)
                        }
                }
                .buttonStyle(.plain)
                .help(showAssistant ? "Hide Editing Mentor" : "Show Editing Mentor")
                .accessibilityLabel(showAssistant ? "Hide Editing Mentor" : "Show Editing Mentor")
            }

            Spacer(minLength: 10)
            Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1, height: 25)
            HStack(spacing: 7) {
                Circle().fill(store.isBusy || missingMediaCount > 0 ? Color.orange : Color.green).frame(width: 7, height: 7)
                Text(dockStatus).lineLimit(1).frame(maxWidth: 170, alignment: .leading)
                Text("\(store.project.frameRate.framesPerSecond.formatted(.number.precision(.fractionLength(0...3)))) fps")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                Text(framewiseTime(Double(store.project.durationFrames) / store.project.frameRate.framesPerSecond))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.leading, 14)
            .frame(minWidth: 265, alignment: .trailing)
            .padding(.trailing, 16)
        }
        .frame(height: 44)
        .background(Color(red: 0.045, green: 0.047, blue: 0.050))
        .overlay(alignment: .top) { Rectangle().fill(Color.black.opacity(0.9)).frame(height: 1) }
    }

    private func dockSymbol(for page: EditorWorkspacePage) -> String {
        switch page {
        case .media: "rectangle.stack"
        case .cut: "scissors"
        case .edit: "timeline.selection"
        case .color: "circle.lefthalf.filled"
        case .audio: "waveform"
        case .deliver: "square.and.arrow.up"
        }
    }
}

private enum StudioMonitorChoice: String {
    case source
    case program
}


private struct ResolvePanelHeader<Trailing: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let trailing: Trailing

    init(title: String, detail: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.detail = detail
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
            if !detail.isEmpty {
                Text("·")
                    .foregroundStyle(.tertiary)
                Text(detail)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 4)
            trailing
        }
        .padding(.horizontal, 10)
        .frame(height: 31)
        .background(Color(red: 0.075, green: 0.078, blue: 0.082))
        .overlay(alignment: .bottom) { Rectangle().fill(FramewiseStudioPalette.separator).frame(height: 1) }
    }
}

private enum ResolveTransportMode {
    case source
    case program
}

private struct ResolveTransportBar: View {
    @Bindable var store: EditorStore
    let mode: ResolveTransportMode

    private var isSource: Bool { mode == .source }
    private var duration: Double {
        isSource
            ? max(0, store.selectedAsset?.duration.seconds ?? 0)
            : max(0, Double(store.project.durationFrames) / store.project.frameRate.framesPerSecond)
    }
    private var current: Double {
        isSource
            ? store.sourcePlayheadSeconds
            : Double(store.playheadFrame) / store.project.frameRate.framesPerSecond
    }
    private var isPlaying: Bool {
        (isSource ? store.sourcePlayer : store.programPlayer).timeControlStatus == .playing
    }

    var body: some View {
        let currentTime = current
        let totalDuration = duration
        HStack(spacing: 9) {
            Text(framewiseTime(currentTime))
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .frame(width: 78, alignment: .leading)
            Button { seek(by: -15) } label: { Image(systemName: "gobackward.15") }
                .help("Back 15 seconds")
            Button { seek(by: -1 / store.project.frameRate.framesPerSecond) } label: { Image(systemName: "backward.frame") }
                .help("Previous frame · ←")
            Button(action: togglePlayback) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 24, height: 23)
            }
            .help(isPlaying ? "Pause · Space" : "Play · Space")
            .keyboardShortcut(.space, modifiers: [])
            Button { seek(by: 1 / store.project.frameRate.framesPerSecond) } label: { Image(systemName: "forward.frame") }
                .help("Next frame · →")
            Button { seek(by: 15) } label: { Image(systemName: "goforward.15") }
                .help("Forward 15 seconds")
            Slider(value: Binding(get: { currentTime }, set: seek(to:)), in: 0...max(totalDuration, 0.001))
                .controlSize(.mini)
                .tint(FramewiseStudioPalette.accent)
                .accessibilityLabel(isSource ? "Scrub source clip" : "Scrub timeline")
            Text(framewiseTime(totalDuration))
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .frame(width: 78, alignment: .trailing)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.white.opacity(0.83))
        .padding(.horizontal, 10)
        .frame(height: 36)
        .background(Color(red: 0.045, green: 0.047, blue: 0.050))
        .overlay(alignment: .top) { Rectangle().fill(.black.opacity(0.9)).frame(height: 1) }
    }

    private func togglePlayback() {
        if isSource { store.toggleSourcePlayback() } else { store.toggleProgramPlayback() }
    }

    private func seek(by seconds: Double) {
        seek(to: min(duration, max(0, current + seconds)))
    }

    private func seek(to seconds: Double) {
        if isSource {
            store.setSourcePlayhead(seconds: seconds)
        } else {
            store.setPlayhead(seconds: seconds)
        }
    }
}

private struct ResolveMediaStoragePanel: View {
    @Bindable var store: EditorStore
    let onImport: () -> Void

    private var folders: [(url: URL, count: Int, hasAuthorizedMedia: Bool)] {
        let grouped = Dictionary(grouping: store.project.mediaAssets, by: { URL(fileURLWithPath: $0.path).deletingLastPathComponent() })
        return grouped.map { (url: $0.key, count: $0.value.count, hasAuthorizedMedia: $0.value.contains(where: store.mediaIsAvailable)) }
            .sorted { $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending }
    }

    var body: some View {
        VStack(spacing: 0) {
            ResolvePanelHeader(title: "Media Storage", detail: "Source folders")
            HStack(spacing: 6) {
                Button {} label: { Image(systemName: "chevron.left") }
                    .disabled(true)
                    .help("Back")
                Button {} label: { Image(systemName: "chevron.right") }
                    .disabled(true)
                    .help("Forward")
                Spacer()
                Button(action: onImport) {
                    Label("Import", systemImage: "plus")
                }
                .controlSize(.small)
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 9)
            .frame(height: 34)
            Divider()

            if folders.isEmpty {
                ContentUnavailableView(
                    "No Source Folders",
                    systemImage: "externaldrive",
                    description: Text("Import footage to browse its folder here.")
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("PROJECT SOURCES")
                            .font(.system(size: 8, weight: .bold))
                            .tracking(0.7)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.top, 10)

                        ForEach(folders, id: \.url.path) { folder in
                            Button {
                                guard folder.hasAuthorizedMedia else { return }
                                NSWorkspace.shared.open(folder.url)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: folder.hasAuthorizedMedia ? "folder" : "folder.badge.questionmark")
                                        .foregroundStyle(.secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(folder.url.lastPathComponent)
                                            .font(.system(size: 10, weight: .medium))
                                            .lineLimit(1)
                                        Text(folder.url.path)
                                            .font(.system(size: 8))
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                    Spacer(minLength: 4)
                                    Text("\(folder.count)")
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 8)
                                .frame(height: 38)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(!folder.hasAuthorizedMedia)
                            .help("Reveal this source folder in Finder")
                        }
                    }
                    .padding(.bottom, 8)
                }
            }
            Spacer(minLength: 0)
            HStack {
                Text("Original media stays in place")
                    .font(.system(size: 8))
                    .foregroundStyle(.tertiary)
                Spacer(minLength: 0)
            }
            .padding(8)
            .overlay(alignment: .top) { Rectangle().fill(FramewiseStudioPalette.separator).frame(height: 1) }
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .trailing) { Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1) }
    }
}

private struct ResolveEmbeddedAudioPanel: View {
    @Bindable var store: EditorStore

    var body: some View {
        VStack(spacing: 0) {
            ResolvePanelHeader(title: "Embedded Audio", detail: "Program output")
            HStack {
                Text("METERS")
                    .font(.system(size: 8, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("dB")
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 9)
            .frame(height: 27)
            AudioMeterView(reading: store.audioMeterReading)
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
            Divider()
            VStack(alignment: .leading, spacing: 7) {
                Label("Stereo", systemImage: "speaker.wave.2")
                Text("Meters reflect program playback.")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 10))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            Spacer()
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .leading) { Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1) }
    }
}

private struct ResolveMediaMetadataPanel: View {
    @Bindable var store: EditorStore

    var body: some View {
        VStack(spacing: 0) {
            ResolvePanelHeader(title: "Metadata", detail: store.selectedAsset?.name ?? "Nothing to inspect")
            if let asset = store.selectedAsset {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        metadata("Name", asset.name)
                        metadata("Duration", framewiseTime(asset.duration.seconds))
                        if asset.width > 0 {
                            metadata("Resolution", "\(asset.width) × \(asset.height)")
                            metadata("Frame rate", "\(asset.nominalFrameRate.formatted(.number.precision(.fractionLength(0...3)))) fps")
                        } else {
                            metadata("Type", "Audio")
                        }
                        if let size = asset.fileSize {
                            metadata("File size", ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                        }
                        metadata("Location", asset.path)
                        if !store.mediaIsAvailable(asset) {
                            Label("Media unavailable", systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                                .font(.system(size: 10, weight: .medium))
                        }
                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting([asset.url])
                        } label: {
                            Label("Reveal in Finder", systemImage: "folder")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderless)
                        .disabled(!store.mediaIsAvailable(asset))
                    }
                    .padding(11)
                }
            } else {
                ContentUnavailableView(
                    "Nothing to Inspect",
                    systemImage: "info.circle",
                    description: Text("Select a clip in the media pool to see its source properties.")
                )
            }
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .leading) { Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1) }
    }

    private func metadata(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(size: 8, weight: .bold))
                .tracking(0.55)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 10))
                .textSelection(.enabled)
                .lineLimit(label == "Location" ? 4 : 2)
                .truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ResolveCutToolbar: View {
    @Bindable var store: EditorStore

    private var playheadInsideSelection: Bool {
        guard let clip = store.selectedClip else { return false }
        return clip.timelineStartFrame < store.playheadFrame && store.playheadFrame < clip.timelineEndFrame
    }

    var body: some View {
        HStack(spacing: 6) {
            Text("SOURCE TAPE")
                .font(.system(size: 8, weight: .bold))
                .tracking(0.7)
                .foregroundStyle(.secondary)
            Divider().frame(height: 18)
            Button { store.addSelectedMediaToTimeline() } label: {
                Label("Append", systemImage: "arrow.down.to.line")
            }
            .disabled(store.selectedAsset == nil || store.isBusy)
            Button { store.splitSelectedClip() } label: {
                Label("Split", systemImage: "scissors")
            }
            .disabled(!playheadInsideSelection || store.isBusy)
            Button {
                store.addCrossDissolveBeforeSelected(
                    durationFrames: max(2, Int64((store.project.frameRate.framesPerSecond * 0.5).rounded()))
                )
            } label: {
                Label("Dissolve", systemImage: "circle.lefthalf.filled")
            }
            .disabled(store.selectedClip == nil || store.isBusy)
            Menu {
                Button("Video Track", systemImage: "film") { store.addTrack(kind: .video) }
                Button("Audio Track", systemImage: "waveform") { store.addTrack(kind: .audio) }
            } label: {
                Label("Track", systemImage: "plus")
            }
            Spacer()
            Button { store.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                .disabled(!store.canUndo || store.isBusy)
                .help("Undo · ⌘Z")
            Button { store.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                .disabled(!store.canRedo || store.isBusy)
                .help("Redo · ⇧⌘Z")
        }
        .font(.system(size: 10, weight: .medium))
        .buttonStyle(.borderless)
        .padding(.horizontal, 10)
        .frame(height: 36)
        .background(FramewiseStudioPalette.chrome)
        .overlay(alignment: .top) { Rectangle().fill(FramewiseStudioPalette.separator).frame(height: 1) }
    }
}

private struct ResolveColorFilmstrip: View {
    @Bindable var store: EditorStore

    private var shots: [(TimelineClip, MediaAsset)] {
        store.project.clips
            .filter { clip in
                store.project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video
            }
            .compactMap { clip in
                store.project.mediaAssets.first(where: { $0.id == clip.assetID }).map { (clip, $0) }
            }
            .sorted { $0.0.timelineStartFrame < $1.0.timelineStartFrame }
    }

    var body: some View {
        VStack(spacing: 0) {
            ResolvePanelHeader(title: "Clips", detail: "\(shots.count) timeline shots")
            if shots.isEmpty {
                ContentUnavailableView("No Clips", systemImage: "film", description: Text("Add picture clips to review them here."))
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        ForEach(Array(shots.enumerated()), id: \.element.0.id) { index, item in
                            Button { store.selectClip(item.0) } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    TimelineFilmstrip(
                                        asset: item.1,
                                        sourceIn: item.0.sourceIn.seconds,
                                        duration: Double(item.0.durationFrames) / store.project.frameRate.framesPerSecond,
                                        width: 140,
                                        canReadMedia: store.isMediaAuthorized(assetID: item.1.id)
                                    )
                                    .frame(width: 140, height: 54)
                                    Text(String(format: "%02d  %@", index + 1, item.1.name))
                                        .font(.system(size: 8, weight: .medium))
                                        .lineLimit(1)
                                        .frame(width: 140, alignment: .leading)
                                }
                                .padding(4)
                                .background(
                                    store.selectedClipID == item.0.id ? FramewiseStudioPalette.accent.opacity(0.16) : .clear,
                                    in: RoundedRectangle(cornerRadius: 3)
                                )
                                .overlay(alignment: .bottom) {
                                    Rectangle()
                                        .fill(store.selectedClipID == item.0.id ? FramewiseStudioPalette.accent : .clear)
                                        .frame(height: 2)
                                }
                            }
                            .buttonStyle(.plain)
                            .help("Select shot \(index + 1) · \(item.1.name)")
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                }
                .scrollIndicators(.hidden)
            }
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .bottom) { Rectangle().fill(FramewiseStudioPalette.separator).frame(height: 1) }
    }
}

private struct ColorScopeRequestKey: Hashable, Sendable {
    let timelineRevision: UInt64
    let frame: Int64
    let isBypassed: Bool
}

private struct ColorScopeRequest: Sendable {
    let key: ColorScopeRequestKey
    let project: ProjectDocument
}

private struct ResolveColorScopesPanel: View {
    @Bindable var store: EditorStore
    @State private var scopes: FramewiseVideoScopes?
    @State private var selectedScope: Scope = .waveform
    @State private var isLoading = false
    @State private var sampledFrame: Int64?
    @State private var sampledFrameRate: Double?
    @State private var sampledWasBypassed = false

    private enum Scope: String, CaseIterable, Identifiable {
        case waveform, vectorscope, histogram, parade
        var id: String { rawValue }
        var title: String { rawValue == "parade" ? "RGB" : rawValue.capitalized }
    }

    private var request: ColorScopeRequest? {
        let frame = (store.playheadFrame / 12) * 12
        let visibleVideoTrackIDs = Set(store.project.tracks
            .filter { $0.kind == .video && !$0.isHidden }
            .map(\.id))
        guard store.project.clips.contains(where: {
            $0.enabled && visibleVideoTrackIDs.contains($0.trackID)
                && $0.timelineStartFrame <= frame && frame < $0.timelineEndFrame
        }) else { return nil }
        return ColorScopeRequest(
            key: ColorScopeRequestKey(
                timelineRevision: store.timelineRenderRevision,
                frame: frame,
                isBypassed: store.colorPreviewBypassed
            ),
            project: store.project
        )
    }

    private var sampleTimecode: String? {
        guard let sampledFrame, let sampledFrameRate, sampledFrameRate > 0 else { return nil }
        let seconds = Double(sampledFrame) / sampledFrameRate
        let minutes = Int(seconds) / 60
        return String(format: "%02d:%05.2f", minutes, seconds - Double(minutes * 60))
    }

    var body: some View {
        VStack(spacing: 0) {
            ResolvePanelHeader(
                title: "Video Scopes",
                detail: sampleTimecode.map { "Program · \($0)" } ?? (isLoading ? "Sampling Program" : "Waiting for frame")
            )
            Picker("Scope", selection: $selectedScope) {
                ForEach(Scope.allCases) { scope in Text(scope.title).tag(scope) }
            }
            .pickerStyle(.segmented)
            .controlSize(.small)
            .labelsHidden()
            .padding(8)
            Group {
                if let scopes {
                    Canvas { context, size in
                        drawScope(scopes, in: &context, size: size)
                    }
                    .accessibilityLabel("\(selectedScope.title) scope from Program output at \(sampleTimecode ?? "the sampled frame")")
                } else if isLoading {
                    ProgressView("Analysing frame")
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ContentUnavailableView("No Video Under Playhead", systemImage: "waveform.path", description: Text("Move the playhead to a visible video clip."))
                        .font(.callout)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(8)
            HStack(spacing: 5) {
                Circle().fill(scopes == nil ? .secondary : FramewiseStudioPalette.accent).frame(width: 6, height: 6)
                Text(scopes == nil ? "No frame" : "Program sample · 256 px analysis · \(sampleTimecode ?? "time unavailable")")
                    .font(.system(size: 8, design: .monospaced)).foregroundStyle(.secondary)
                Spacer()
                Text(sampledWasBypassed ? "BYPASSED" : "GRADE INCLUDED")
                    .font(.system(size: 7, weight: .bold)).tracking(0.4).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 9).padding(.bottom, 7)
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .leading) { Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1) }
        .task(id: request?.key) { await refreshScopes(for: request) }
    }

    @MainActor
    private func refreshScopes(for request: ColorScopeRequest?) async {
        guard let request else {
            scopes = nil
            sampledFrame = nil
            sampledFrameRate = nil
            isLoading = false
            return
        }
        isLoading = true
        let result = await Task.detached(priority: .utility) { () -> FramewiseVideoScopes? in
            guard let frame = try? await VideoExporter.makeProgramFrame(
                request.project,
                atFrame: request.key.frame,
                maximumDimension: 256,
                applyColorAdjustments: !request.key.isBypassed
            ) else { return nil }
            return FramewiseColorScopeAnalyzer.shared.analyze(frame: frame, adjustment: ColorAdjustment())
        }.value
        guard !Task.isCancelled else { return }
        scopes = result
        sampledFrame = request.key.frame
        sampledFrameRate = request.project.frameRate.framesPerSecond
        sampledWasBypassed = request.key.isBypassed
        isLoading = false
    }

    private func drawScope(_ data: FramewiseVideoScopes, in context: inout GraphicsContext, size: CGSize) {
        let bounds = CGRect(origin: .zero, size: size)
        context.fill(Path(bounds), with: .color(.black.opacity(0.34)))
        for step in 1..<4 {
            let x = size.width * CGFloat(step) / 4
            let y = size.height * CGFloat(step) / 4
            var grid = Path(); grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height))
            grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(grid, with: .color(.white.opacity(0.13)), lineWidth: 0.6)
        }
        switch selectedScope {
        case .waveform:
            for y in 0..<data.waveformHeight {
                for x in 0..<data.waveformWidth {
                    let value = data.waveform[y * data.waveformWidth + x]
                    guard value > 0.015 else { continue }
                    let rect = CGRect(x: CGFloat(x) * size.width / CGFloat(data.waveformWidth), y: CGFloat(y) * size.height / CGFloat(data.waveformHeight), width: max(1, size.width / CGFloat(data.waveformWidth)), height: max(1, size.height / CGFloat(data.waveformHeight)))
                    context.fill(Path(rect), with: .color(Color(red: 0.32, green: 0.82, blue: 0.66).opacity(Double(value))))
                }
            }
        case .histogram:
            let maximum = data.histogram.max() ?? 1
            var path = Path()
            for index in data.histogram.indices {
                let x = CGFloat(index) * size.width / CGFloat(data.histogram.count)
                let y = size.height * (1 - CGFloat(data.histogram[index] / max(maximum, 0.001)))
                if index == data.histogram.startIndex { path.move(to: CGPoint(x: x, y: size.height)) }
                path.addLine(to: CGPoint(x: x, y: y))
            }
            path.addLine(to: CGPoint(x: size.width, y: size.height)); path.closeSubpath()
            context.fill(path, with: .color(.white.opacity(0.55)))
        case .vectorscope:
            let dimension = data.vectorscopeSize
            for y in 0..<dimension { for x in 0..<dimension {
                let value = data.vectorscope[y * dimension + x]
                guard value > 0.025 else { continue }
                let rect = CGRect(x: CGFloat(x) * size.width / CGFloat(dimension), y: CGFloat(y) * size.height / CGFloat(dimension), width: max(1.2, size.width / CGFloat(dimension)), height: max(1.2, size.height / CGFloat(dimension)))
                context.fill(Path(ellipseIn: rect), with: .color(.cyan.opacity(Double(value))))
            } }
            context.stroke(Path(ellipseIn: bounds.insetBy(dx: size.width * 0.12, dy: size.height * 0.12)), with: .color(.white.opacity(0.18)), lineWidth: 0.7)
        case .parade:
            let colors: [Color] = [.red, .green, .blue]
            for channel in 0..<3 {
                let xOffset = size.width * CGFloat(channel) / 3
                for y in 0..<data.paradeHeight { for x in 0..<data.paradeWidth {
                    let value = data.rgbParade[channel * data.paradeWidth * data.paradeHeight + y * data.paradeWidth + x]
                    guard value > 0.02 else { continue }
                    let rect = CGRect(x: xOffset + CGFloat(x) * size.width / CGFloat(data.paradeWidth * 3), y: CGFloat(y) * size.height / CGFloat(data.paradeHeight), width: max(1, size.width / CGFloat(data.paradeWidth * 3)), height: max(1, size.height / CGFloat(data.paradeHeight)))
                    context.fill(Path(rect), with: .color(colors[channel].opacity(Double(value))))
                } }
                if channel > 0 {
                    var divider = Path(); divider.move(to: CGPoint(x: xOffset, y: 0)); divider.addLine(to: CGPoint(x: xOffset, y: size.height))
                    context.stroke(divider, with: .color(.white.opacity(0.2)), lineWidth: 0.7)
                }
            }
        }
        context.stroke(Path(bounds), with: .color(FramewiseStudioPalette.separator), lineWidth: 1)
    }
}

private struct ResolveColorGradePanel: View {
    @Bindable var store: EditorStore
    @State private var palette: Palette = .primaries

    private enum Palette: String, CaseIterable, Identifiable {
        case primaries, curves
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    private var selectedVideoClip: TimelineClip? {
        guard let clip = store.selectedClip,
              store.project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video else { return nil }
        return clip
    }

    private var selectedName: String {
        guard let clip = selectedVideoClip else { return "Select a timeline shot" }
        return store.project.mediaAssets.first(where: { $0.id == clip.assetID })?.name ?? "Missing media"
    }

    var body: some View {
        VStack(spacing: 0) {
            ResolvePanelHeader(title: "Color Controls", detail: selectedName) {
                HStack(spacing: 8) {
                    Picker("Palette", selection: $palette) {
                        ForEach(Palette.allCases) { item in Text(item.title).tag(item) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                    .disabled(selectedVideoClip == nil)
                    colorActions
                }
            }
            if selectedVideoClip == nil {
                ContentUnavailableView(
                    "Select a Video Clip",
                    systemImage: "circle.lefthalf.filled",
                    description: Text("Select a shot in the clip strip or timeline to make a non-destructive primary grade.")
                )
                .font(.callout)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if palette == .primaries {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(ColorWheelKind.allCases) { kind in
                            ResolveColorWheelControl(
                                kind: kind,
                                value: Binding(
                                    get: { store.selectedColorWheel(kind) },
                                    set: { store.setSelectedColorWheel(kind, value: $0) }
                                ),
                                store: store
                            )
                            .frame(maxWidth: .infinity)
                        }
                    }
                    HStack(spacing: 12) {
                        compactSlider("EV", value: $store.selectedExposure, range: -2...2, text: String(format: "%+.2f", store.selectedExposure), reset: 0)
                        compactSlider("Temp", value: $store.selectedTemperature, range: -2_500...2_500, text: String(format: "%+.0f K", 6_500 + store.selectedTemperature), reset: 0)
                        compactSlider("Tint", value: $store.selectedTint, range: -100...100, text: String(format: "%+.0f", store.selectedTint), reset: 0)
                        compactSlider("Contrast", value: $store.selectedContrast, range: 0.5...1.5, text: String(format: "%.2f", store.selectedContrast), reset: 1)
                        compactSlider("Saturation", value: $store.selectedSaturation, range: 0...2, text: String(format: "%.2f", store.selectedSaturation), reset: 1)
                        compactSlider("Shadows", value: $store.selectedShadowLift, range: 0...1, text: "\(Int(store.selectedShadowLift * 100))%", reset: 0)
                        compactSlider("Highlights", value: $store.selectedHighlightRecovery, range: 0...1, text: "\(Int(store.selectedHighlightRecovery * 100))%", reset: 0)
                    }
                    .frame(height: 46)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            } else {
                HStack(spacing: 8) {
                    ForEach(ColorCurveChannel.allCases) { channel in
                        ResolveColorCurveEditor(
                            channel: channel,
                            points: Binding(
                                get: { store.selectedColorCurve(channel) },
                                set: { store.setSelectedColorCurve(channel, points: $0) }
                            ),
                            store: store
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .padding(10)
            }
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .top) { Rectangle().fill(FramewiseStudioPalette.separator).frame(height: 1) }
        .onDisappear { store.endSelectedColorAdjustmentEditing() }
    }

    @ViewBuilder
    private var colorActions: some View {
        Menu {
            Button("Warm Balance") { store.applyColorAdjustmentToSelectedClip(ColorAdjustment(temperature: 850, tint: 4), status: "Applied warm balance") }
            Button("Cool Balance") { store.applyColorAdjustmentToSelectedClip(ColorAdjustment(temperature: -850, tint: -4), status: "Applied cool balance") }
            Button("Punchy") { store.applyColorAdjustmentToSelectedClip(ColorAdjustment(contrast: 1.15, saturation: 1.08), status: "Applied Punchy look") }
            Button("Monochrome") { store.applyColorAdjustmentToSelectedClip(ColorAdjustment(saturation: 0), status: "Applied monochrome look") }
        } label: {
            Label("Looks", systemImage: "sparkles")
        }
        .menuStyle(.borderlessButton)
        .help("Apply an editable starting grade to this shot")

        Button { store.copySelectedColorAdjustment() } label: { Image(systemName: "doc.on.doc") }
            .buttonStyle(.borderless)
            .disabled(selectedVideoClip == nil)
            .help("Copy this shot’s grade")
            .accessibilityLabel("Copy color grade")
        Button { store.pasteColorAdjustmentToSelectedClip() } label: { Image(systemName: "document.on.clipboard") }
            .buttonStyle(.borderless)
            .disabled(!store.canPasteColorAdjustment || selectedVideoClip == nil)
            .help("Paste the copied grade")
            .accessibilityLabel("Paste color grade")
        Button { store.setColorPreviewBypassed(!store.colorPreviewBypassed) } label: {
            Image(systemName: store.colorPreviewBypassed ? "eye.slash" : "arrow.left.arrow.right")
        }
        .buttonStyle(.borderless)
        .help(store.colorPreviewBypassed ? "Show graded image" : "Compare original and graded image")
        .accessibilityLabel(store.colorPreviewBypassed ? "Show graded image" : "Bypass color grade")
        Button { store.resetSelectedColorAdjustment() } label: { Image(systemName: "arrow.counterclockwise") }
            .buttonStyle(.borderless)
            .disabled(selectedVideoClip?.colorAdjustment == nil || store.isBusy)
            .help("Reset this shot’s grade")
            .accessibilityLabel("Reset shot grade")
    }

    private func compactSlider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        text: String,
        reset: Double
    ) -> some View {
        VStack(spacing: 1) {
            HStack(spacing: 3) {
                Text(title).font(.system(size: 9, weight: .medium)).lineLimit(1)
                Spacer(minLength: 1)
                Text(text).font(.system(size: 8, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1)
                Button {
                    store.beginSelectedColorAdjustmentEditing()
                    value.wrappedValue = reset
                    store.endSelectedColorAdjustmentEditing()
                } label: {
                    Image(systemName: "arrow.counterclockwise").font(.system(size: 7))
                }
                .buttonStyle(.plain)
                .opacity(abs(value.wrappedValue - reset) > 0.0001 ? 0.75 : 0.15)
                .disabled(abs(value.wrappedValue - reset) <= 0.0001)
                .help("Reset \(title)")
            }
            Slider(value: value, in: range, onEditingChanged: { editing in
                if editing { store.beginSelectedColorAdjustmentEditing() }
                else { store.endSelectedColorAdjustmentEditing() }
            })
            .controlSize(.mini)
            .tint(FramewiseStudioPalette.accent)
            .accessibilityLabel(title)
            .accessibilityValue(text)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct ResolveColorWheelControl: View {
    let kind: ColorWheelKind
    @Binding var value: ColorWheelAdjustment
    let store: EditorStore
    private let wheelSize: CGFloat = 88

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 5) {
                Text(kind.title.uppercased())
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.65)
                Spacer()
                Text(String(format: "%+.2f", value.luminance))
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(.secondary)
                Button {
                    store.beginSelectedColorAdjustmentEditing()
                    value = .neutral
                    store.endSelectedColorAdjustmentEditing()
                } label: { Image(systemName: "arrow.counterclockwise").font(.system(size: 8)) }
                    .buttonStyle(.plain)
                    .disabled(value == .neutral)
                    .help("Reset \(kind.title) wheel")
            }
            GeometryReader { geometry in
                let diameter = min(wheelSize, geometry.size.width, geometry.size.height)
                let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
                let radius = diameter / 2
                ZStack {
                    Circle()
                        .fill(AngularGradient(
                            colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, Color(red: 1, green: 0, blue: 1), .red],
                            center: .center
                        ))
                        .frame(width: diameter, height: diameter)
                    Circle()
                        .fill(RadialGradient(
                            colors: [FramewiseStudioPalette.raisedPanel.opacity(0.05), FramewiseStudioPalette.panel.opacity(0.94)],
                            center: .center,
                            startRadius: 0,
                            endRadius: radius
                        ))
                        .frame(width: diameter - 12, height: diameter - 12)
                    Path { path in
                        path.move(to: CGPoint(x: center.x - radius + 9, y: center.y))
                        path.addLine(to: CGPoint(x: center.x + radius - 9, y: center.y))
                        path.move(to: CGPoint(x: center.x, y: center.y - radius + 9))
                        path.addLine(to: CGPoint(x: center.x, y: center.y + radius - 9))
                    }
                    .stroke(.white.opacity(0.25), lineWidth: 0.65)
                    Circle()
                        .fill(.white)
                        .frame(width: 9, height: 9)
                        .overlay(Circle().stroke(.black.opacity(0.55), lineWidth: 1))
                        .position(
                            x: center.x + value.x * (radius - 10),
                            y: center.y - value.y * (radius - 10)
                        )
                    Circle().stroke(.white.opacity(0.65), lineWidth: 0.7)
                        .frame(width: diameter, height: diameter)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Circle().size(width: diameter, height: diameter))
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { event in
                        store.beginSelectedColorAdjustmentEditing()
                        let dx = (event.location.x - center.x) / max(1, radius - 10)
                        let dy = (center.y - event.location.y) / max(1, radius - 10)
                        let length = sqrt(dx * dx + dy * dy)
                        let scale = length > 1 ? 1 / length : 1
                        value = ColorWheelAdjustment(x: dx * scale, y: dy * scale, luminance: value.luminance)
                    }
                    .onEnded { _ in store.endSelectedColorAdjustmentEditing() }
                )
            }
            .frame(height: wheelSize)
            HStack(spacing: 5) {
                Text("−").font(.system(size: 8, design: .monospaced)).foregroundStyle(.secondary)
                Slider(value: Binding(
                    get: { value.luminance },
                    set: { value = ColorWheelAdjustment(x: value.x, y: value.y, luminance: $0) }
                ), in: -1...1, onEditingChanged: { editing in
                    if editing { store.beginSelectedColorAdjustmentEditing() }
                    else { store.endSelectedColorAdjustmentEditing() }
                })
                .controlSize(.mini)
                .tint(.white)
                Text("+").font(.system(size: 8, design: .monospaced)).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(kind.title) luminance")
        }
        .padding(6)
        .background(Color.black.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(FramewiseStudioPalette.separator.opacity(0.8), lineWidth: 1))
    }
}

private struct ResolveColorCurveEditor: View {
    let channel: ColorCurveChannel
    @Binding var points: [ColorCurvePoint]
    let store: EditorStore
    private let identity = [ColorCurvePoint(x: 0, y: 0), ColorCurvePoint(x: 1, y: 1)]

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text(channel.title.uppercased())
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.65)
                    .foregroundStyle(channelColor)
                Spacer()
                Button {
                    store.beginSelectedColorAdjustmentEditing()
                    points = []
                    store.endSelectedColorAdjustmentEditing()
                } label: { Image(systemName: "arrow.counterclockwise").font(.system(size: 8)) }
                    .buttonStyle(.plain)
                    .disabled(points.isEmpty)
                    .help("Reset \(channel.title) curve")
            }
            GeometryReader { geometry in
                Canvas { context, size in
                    let rect = CGRect(origin: .zero, size: size)
                    context.fill(Path(rect), with: .color(.black.opacity(0.2)))
                    for step in 1..<4 {
                        let fraction = CGFloat(step) / 4
                        var grid = Path()
                        grid.move(to: CGPoint(x: size.width * fraction, y: 0))
                        grid.addLine(to: CGPoint(x: size.width * fraction, y: size.height))
                        grid.move(to: CGPoint(x: 0, y: size.height * fraction))
                        grid.addLine(to: CGPoint(x: size.width, y: size.height * fraction))
                        context.stroke(grid, with: .color(.white.opacity(0.11)), lineWidth: 0.6)
                    }
                    let shown = points.isEmpty ? identity : points
                    var curve = Path()
                    for (index, point) in shown.enumerated() {
                        let mapped = CGPoint(x: point.x * size.width, y: (1 - point.y) * size.height)
                        if index == 0 { curve.move(to: mapped) }
                        else { curve.addLine(to: mapped) }
                    }
                    context.stroke(curve, with: .color(channelColor.opacity(0.95)), lineWidth: 1.5)
                    for point in shown.dropFirst().dropLast() {
                        let center = CGPoint(x: point.x * size.width, y: (1 - point.y) * size.height)
                        context.fill(Path(ellipseIn: CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6)), with: .color(.white))
                    }
                }
                .overlay(Rectangle().stroke(FramewiseStudioPalette.separator, lineWidth: 1))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { event in
                        store.beginSelectedColorAdjustmentEditing()
                        let normalizedX = min(0.95, max(0.05, event.location.x / max(1, geometry.size.width)))
                        let y = min(1, max(0, 1 - event.location.y / max(1, geometry.size.height)))
                        var next = points.isEmpty ? identity : points
                        if next.count == 2 { next.insert(ColorCurvePoint(x: normalizedX, y: y), at: 1) }
                        if let index = next.indices.dropFirst().dropLast().min(by: { abs(next[$0].x - normalizedX) < abs(next[$1].x - normalizedX) }) {
                            let lower = next[index - 1].x + 0.01
                            let upper = next[index + 1].x - 0.01
                            next[index] = ColorCurvePoint(x: min(upper, max(lower, normalizedX)), y: y)
                        }
                        next.sort { $0.x < $1.x }
                        points = next
                    }
                    .onEnded { _ in store.endSelectedColorAdjustmentEditing() }
                )
            }
            .frame(minHeight: 110)
            Text("Drag to shape tonal response")
                .font(.system(size: 8))
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(7)
        .background(Color.black.opacity(0.11), in: RoundedRectangle(cornerRadius: 4))
    }

    private var channelColor: Color {
        switch channel {
        case .master: .white
        case .red: .red
        case .green: .green
        case .blue: .blue
        }
    }
}

private struct ResolveColorGradeSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let valueLabel: String
    let isModified: Bool
    let onEditingChanged: (Bool) -> Void
    let onReset: () -> Void

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text(valueLabel)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 42, alignment: .trailing)
                Button(action: onReset) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 8, weight: .medium))
                        .frame(width: 16, height: 16)
                }
                .buttonStyle(.borderless)
                .disabled(!isModified)
                .help("Reset \(title)")
                .accessibilityLabel("Reset \(title)")
            }
            Slider(value: $value, in: range, onEditingChanged: onEditingChanged)
                .controlSize(.small)
                .tint(FramewiseStudioPalette.accent)
                .help("Adjust \(title)")
                .accessibilityLabel(title)
                .accessibilityValue(valueLabel)
        }
    }
}

private struct ResolveAudioMeterBridge: View {
    @Bindable var store: EditorStore
    @State private var normalizationTargetLUFS = -16.0

    private var normalizableClip: TimelineClip? {
        guard let selected = store.selectedClip else { return nil }
        if store.project.tracks.first(where: { $0.id == selected.trackID })?.kind == .audio { return selected }
        guard let groupID = selected.linkedGroupID else { return nil }
        return store.project.clips.first { candidate in
            candidate.linkedGroupID == groupID
                && store.project.tracks.first(where: { $0.id == candidate.trackID })?.kind == .audio
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("TRACK PEAKS")
                        .font(.system(size: 9, weight: .bold)).tracking(0.8)
                    Text("MAX INDIVIDUAL · dBFS")
                        .font(.system(size: 8, design: .monospaced)).foregroundStyle(.secondary)
                }
                Spacer()
                Text(String(format: "L %5.1f   R %5.1f", store.audioMeterReading.leftPeakDBFS, store.audioMeterReading.rightPeakDBFS))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            AudioMeterView(reading: store.audioMeterReading)
            HStack(spacing: 5) {
                Circle().fill(store.programPreviewStatus == "Ready" ? .green : .secondary).frame(width: 6, height: 6)
                Text(store.programPreviewStatus == "Ready" ? "LIVE PREVIEW" : store.programPreviewStatus.uppercased())
                    .font(.system(size: 8, weight: .semibold, design: .monospaced)).foregroundStyle(.tertiary)
                Spacer()
                Text("TRACK PEAK MAX")
                    .font(.system(size: 8, weight: .semibold, design: .monospaced)).foregroundStyle(.tertiary)
            }
            HStack(spacing: 7) {
                Menu {
                    Button("−23 LUFS · Broadcast") { normalizationTargetLUFS = -23 }
                    Button("−16 LUFS · General") { normalizationTargetLUFS = -16 }
                    Button("−14 LUFS · Online") { normalizationTargetLUFS = -14 }
                } label: {
                    Text(String(format: "%.0f LUFS ▾", normalizationTargetLUFS))
                        .font(.system(size: 8, weight: .medium, design: .monospaced))
                        .frame(minWidth: 56, alignment: .leading)
                }
                .menuStyle(.borderlessButton)
                .help("Choose a loudness target")
                Button(store.normalizingClipID == normalizableClip?.id ? "Measuring…" : "Analyze & Normalize") {
                    store.normalizeSelectedAudio(targetLUFS: normalizationTargetLUFS)
                }
                .controlSize(.mini)
                .disabled(normalizableClip == nil || store.normalizingClipID != nil)
                .help("Measure integrated loudness and apply safe gain to the selected audio clip")
                if normalizableClip?.audioNormalizationGainDB != nil {
                    Button("Reset") { store.resetSelectedAudioNormalization() }
                        .controlSize(.mini)
                        .help("Remove loudness normalization from this clip")
                }
                Spacer(minLength: 0)
                if let loudness = normalizableClip?.integratedLoudnessLUFS {
                    Text(String(format: "%.1f LUFS", loudness))
                        .font(.system(size: 8, design: .monospaced)).foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.borderless)
            if let clip = normalizableClip {
                let maximumFrames = max(1, clip.durationFrames)
                HStack(spacing: 14) {
                    fadeControl("FADE IN", edge: .start, frames: clip.audioFadeInFrames ?? 0, maximumFrames: maximumFrames)
                    fadeControl("FADE OUT", edge: .end, frames: clip.audioFadeOutFrames ?? 0, maximumFrames: maximumFrames)
                }
            } else {
                Text("Select an audio clip to adjust its fade in and fade out")
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .bottom) { Rectangle().fill(FramewiseStudioPalette.separator).frame(height: 1) }
        .onDisappear { store.endSelectedAudioFadeEditing() }
    }

    private func fadeControl(
        _ title: String,
        edge: EditorStore.ClipTrimEdge,
        frames: Int64,
        maximumFrames: Int64
    ) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 48, alignment: .leading)
            Slider(value: Binding(
                get: { Double(frames) },
                set: { store.setSelectedAudioFadeFrames(Int64($0.rounded()), edge: edge) }
            ), in: 0...Double(maximumFrames), onEditingChanged: { editing in
                if editing { store.beginSelectedAudioFadeEditing() }
                else { store.endSelectedAudioFadeEditing() }
            })
            .controlSize(.mini)
            .tint(FramewiseStudioPalette.accent)
            .accessibilityLabel(title == "FADE IN" ? "Audio fade in duration" : "Audio fade out duration")
            .accessibilityValue(String(format: "%.2f seconds", Double(frames) / store.project.frameRate.framesPerSecond))
            Text(String(format: "%.1fs", Double(frames) / store.project.frameRate.framesPerSecond))
                .font(.system(size: 8, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .trailing)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct ResolveAudioMixer: View {
    @Bindable var store: EditorStore
    let onAddTrack: () -> Void

    private var tracks: [TimelineTrack] { store.project.tracks.filter { $0.kind == .audio } }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mixer").font(.system(size: 12, weight: .semibold))
                    Text("Track channels · master output").font(.system(size: 8)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 2)
                Button(action: onAddTrack) { Image(systemName: "plus") }
                    .buttonStyle(.borderless).help("Add audio track")
            }
            .padding(.horizontal, 9).frame(height: 38)
            Rectangle().fill(FramewiseStudioPalette.separator).frame(height: 1)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 3) {
                    ForEach(tracks) { track in
                        ResolveAudioChannelStrip(
                            track: track,
                            reading: store.audioTrackMeterReadings[track.id] ?? .silence,
                            store: store
                        )
                        .frame(width: 101)
                    }
                    ResolveAudioMasterStrip(store: store)
                        .frame(width: 104)
                }
                .padding(.horizontal, 5).padding(.top, 7).padding(.bottom, 5)
            }
            .scrollIndicators(.hidden)
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .leading) { Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1) }
        .onDisappear {
            store.endAudioTrackGainEditing()
            store.endMasterAudioGainEditing()
        }
    }
}

private struct ResolveAudioChannelStrip: View {
    let track: TimelineTrack
    let reading: AudioMeterReading
    @Bindable var store: EditorStore
    @State private var supportsStereoBalance: Bool?

    private var clips: [TimelineClip] {
        store.project.clips.filter { $0.trackID == track.id }.sorted { $0.timelineStartFrame < $1.timelineStartFrame }
    }

    private var audioSourceURLs: [URL] {
        let assetIDs = Set(clips.map(\.assetID))
        return store.project.mediaAssets.filter { assetIDs.contains($0.id) }.map(\.url)
    }

    var body: some View {
        VStack(spacing: 6) {
            Button {
                if let clip = clips.first { store.selectClip(clip) }
            } label: {
                VStack(spacing: 2) {
                    Text(track.name.uppercased()).font(.system(size: 10, weight: .bold, design: .monospaced))
                    HStack(spacing: 4) {
                        Text("\(clips.count) CLIP\(clips.count == 1 ? "" : "S")")
                            .font(.system(size: 7, design: .monospaced)).foregroundStyle(.secondary)
                        if reading.isClipping {
                            Text("OVER")
                                .font(.system(size: 7, weight: .heavy, design: .monospaced))
                                .foregroundStyle(.red)
                                .accessibilityLabel("Digital clipping")
                        }
                    }
                }
                .frame(maxWidth: .infinity).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(clips.isEmpty)
            .accessibilityLabel(reading.isClipping ? "\(track.name), \(clips.count) clips, digital clipping" : "\(track.name), \(clips.count) clips")
            HStack(alignment: .center, spacing: 2) {
                ResolveAudioVerticalMeter(reading: reading, channel: 0)
                ResolveAudioVerticalMeter(reading: reading, channel: 1)
                ResolveAudioFader(
                    value: Binding(get: { track.audioGainDB }, set: { store.setAudioTrackGainDB($0, for: track.id) }),
                    range: -60...12, label: "\(track.name) level",
                    onEditingChanged: { editing in
                        if editing { store.beginAudioTrackGainEditing(track.id) }
                        else { store.endAudioTrackGainEditing() }
                    }
                )
            }
            .frame(height: 188)
            Text(track.audioGainDB <= -60 ? "−∞ dB" : String(format: "%+.1f dB", track.audioGainDB))
                .font(.system(size: 8, weight: .medium, design: .monospaced)).foregroundStyle(.secondary)
            HStack(spacing: 4) {
                Text("BAL").font(.system(size: 7, weight: .bold, design: .monospaced)).foregroundStyle(.tertiary)
                Slider(value: Binding(get: { track.audioPan }, set: { store.setAudioTrackPan($0, for: track.id) }), in: -1...1, onEditingChanged: trackEditChanged)
                    .controlSize(.mini).tint(FramewiseStudioPalette.accent)
                    .disabled(supportsStereoBalance != true)
                    .help(balanceHelp)
                    .accessibilityLabel("\(track.name) stereo balance").accessibilityValue(String(format: "%+.0f%%", track.audioPan * 100))
            }
            HStack(spacing: 5) {
                Button { store.toggleTrackMuted(track.id) } label: {
                    Text("M").font(.system(size: 9, weight: .bold, design: .monospaced)).frame(maxWidth: .infinity, minHeight: 22)
                        .background(track.isMuted ? Color.orange.opacity(0.8) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 3))
                }.buttonStyle(.plain).help(track.isMuted ? "Unmute \(track.name)" : "Mute \(track.name)")
                Button { store.toggleTrackSolo(track.id) } label: {
                    Text("S").font(.system(size: 9, weight: .bold, design: .monospaced)).frame(maxWidth: .infinity, minHeight: 22)
                        .background(track.isSoloed ? FramewiseStudioPalette.accent : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 3))
                }.buttonStyle(.plain).help(track.isSoloed ? "Unsolo \(track.name)" : "Solo \(track.name)")
            }
            DisclosureGroup("3-band EQ") {
                VStack(spacing: 3) {
                    eqSlider("LOW", band: .low, value: track.audioLowEQDB)
                    eqSlider("MID", band: .mid, value: track.audioMidEQDB)
                    eqSlider("HIGH", band: .high, value: track.audioHighEQDB)
                }.padding(.vertical, 3)
            }
            .font(.system(size: 8, weight: .semibold))
            DisclosureGroup("Compressor") {
                VStack(spacing: 3) {
                    compactMixSlider("THR", value: track.audioCompressorThresholdDB, range: -60...0) { store.setAudioTrackCompressorThreshold($0, for: track.id) }
                    compactMixSlider("RATIO", value: track.audioCompressorRatio, range: 1...12) { store.setAudioTrackCompressorRatio($0, for: track.id) }
                }.padding(.vertical, 3)
            }
            .font(.system(size: 8, weight: .semibold))
        }
        .padding(5)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(track.isMuted ? Color.orange.opacity(0.07) : Color.white.opacity(0.025), in: RoundedRectangle(cornerRadius: 3))
        .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 2).fill(track.isMuted ? .orange : FramewiseStudioPalette.accent).frame(width: 2) }
        .task(id: audioSourceURLs) {
            supportsStereoBalance = await containsStereoAudio(in: audioSourceURLs)
        }
    }

    private var balanceHelp: String {
        switch supportsStereoBalance {
        case .some(true): "Balance the left and right channels of stereo clips on this track. Mono clips remain centered."
        case .some(false): "This track contains mono audio. Mono sources remain centered."
        case .none: "Checking the track's audio channel layout."
        }
    }

    private func containsStereoAudio(in urls: [URL]) async -> Bool {
        for url in urls {
            let asset = AVURLAsset(url: url)
            guard let audioTracks = try? await asset.loadTracks(withMediaType: .audio) else { continue }
            for audioTrack in audioTracks {
                guard let descriptions = try? await audioTrack.load(.formatDescriptions) else { continue }
                for description in descriptions {
                    guard let stream = CMAudioFormatDescriptionGetStreamBasicDescription(description) else { continue }
                    if stream.pointee.mChannelsPerFrame > 1 { return true }
                }
            }
        }
        return false
    }

    private func eqSlider(_ title: String, band: AudioEQBand, value: Double) -> some View {
        compactMixSlider(title, value: value, range: -12...12) { store.setAudioTrackEQ($0, band: band, for: track.id) }
    }

    private func compactMixSlider(_ title: String, value: Double, range: ClosedRange<Double>, set: @escaping @MainActor @Sendable (Double) -> Void) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.system(size: 7, weight: .bold, design: .monospaced)).foregroundStyle(.secondary)
                Spacer()
                Text(title == "RATIO" ? String(format: "%.1f:1", value) : String(format: "%+.0f", value))
                    .font(.system(size: 7, design: .monospaced)).foregroundStyle(.tertiary)
            }
            Slider(value: Binding(get: { value }, set: set), in: range, onEditingChanged: trackEditChanged)
                .controlSize(.mini).tint(FramewiseStudioPalette.accent)
                .accessibilityLabel("\(track.name) \(title.lowercased())")
        }
    }

    private func trackEditChanged(_ editing: Bool) {
        if editing { store.beginAudioTrackGainEditing(track.id) }
        else { store.endAudioTrackGainEditing() }
    }
}

private struct ResolveAudioMasterStrip: View {
    @Bindable var store: EditorStore
    @State private var mixPeakAnalysis: AudioMixSamplePeakAnalysis?
    @State private var mixScanError: String?
    @State private var isScanningMix = false

    var body: some View {
        VStack(spacing: 7) {
            Text("MASTER").font(.system(size: 9, weight: .bold, design: .monospaced))
            Text("OUTPUT GAIN").font(.system(size: 7, design: .monospaced)).foregroundStyle(.secondary)
            HStack(spacing: 3) {
                ResolveAudioVerticalMeter(reading: store.audioMeterReading, channel: 0)
                ResolveAudioVerticalMeter(reading: store.audioMeterReading, channel: 1)
                ResolveAudioFader(
                    value: Binding(get: { store.masterAudioGainDB }, set: { store.setMasterAudioGainDB($0) }),
                    range: -60...12, label: "Master output level",
                    onEditingChanged: { editing in
                        if editing { store.beginMasterAudioGainEditing() }
                        else { store.endMasterAudioGainEditing() }
                    }
                )
            }.frame(height: 188)
            Text(store.masterAudioGainDB <= -60 ? "−∞ dB" : String(format: "%+.1f dB", store.masterAudioGainDB))
                .font(.system(size: 8, weight: .medium, design: .monospaced)).foregroundStyle(.secondary)
            Text("LIVE · TRACK MAX")
                .font(.system(size: 6, weight: .bold, design: .monospaced)).foregroundStyle(.tertiary)
                .help("Live maximum of individual post-fader track peaks. This is not the summed master output.")
            Rectangle().fill(FramewiseStudioPalette.separator).frame(height: 1)
            VStack(spacing: 1) {
                Text("MIX · FULL TIMELINE")
                    .font(.system(size: 6, weight: .bold, design: .monospaced)).foregroundStyle(.secondary)
                Text("SAMPLE PEAK · dBFS")
                    .font(.system(size: 6, weight: .medium, design: .monospaced)).foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .help("Offline sample-peak scan of the full post-fader stereo mix. True peak is not measured.")
            if let mixPeakAnalysis {
                HStack(spacing: 2) {
                    Text(String(format: "L %.1f", mixPeakAnalysis.leftPeakDBFS))
                    Text(String(format: "R %.1f", mixPeakAnalysis.rightPeakDBFS))
                }
                .font(.system(size: 6, weight: .medium, design: .monospaced))
                .foregroundStyle(mixPeakAnalysis.isClipping ? .red : .secondary)
                if mixPeakAnalysis.isClipping {
                    Text("CLIP")
                        .font(.system(size: 7, weight: .heavy, design: .monospaced))
                        .foregroundStyle(.red)
                        .accessibilityLabel("Full timeline mix reaches or exceeds 0 dBFS sample peak")
                }
            } else if let mixScanError {
                Text("SCAN FAILED")
                    .font(.system(size: 6, weight: .bold, design: .monospaced)).foregroundStyle(.orange)
                    .help(mixScanError)
            } else {
                Text("NOT SCANNED")
                    .font(.system(size: 6, weight: .medium, design: .monospaced)).foregroundStyle(.tertiary)
            }
            Button(action: scanMix) {
                if isScanningMix {
                    ProgressView().controlSize(.mini).frame(maxWidth: .infinity)
                } else {
                    Text("SCAN MIX")
                        .font(.system(size: 7, weight: .bold, design: .monospaced)).frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered).controlSize(.mini).disabled(isScanningMix)
            .help("Measure post-clip, post-track and post-master sample peaks across the timeline")
            Spacer(minLength: 0)
        }
        .padding(5)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 3))
        .overlay(alignment: .leading) { Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1) }
        .onChange(of: store.timelineRenderRevision) { _, _ in
            mixPeakAnalysis = nil
            mixScanError = nil
        }
    }

    private func scanMix() {
        guard !isScanningMix else { return }
        let revision = store.timelineRenderRevision
        let project = store.project
        mixPeakAnalysis = nil
        mixScanError = nil
        isScanningMix = true
        Task {
            do {
                let result = try await VideoExporter.analyzeAudioMixSamplePeak(project)
                if store.timelineRenderRevision == revision { mixPeakAnalysis = result }
            } catch {
                if store.timelineRenderRevision == revision { mixScanError = error.localizedDescription }
            }
            isScanningMix = false
        }
    }
}

private struct ResolveAudioVerticalMeter: View {
    let reading: AudioMeterReading
    let channel: Int
    @State private var peakHold = AudioMeterPeakHold()
    private var level: Double { channel == 0 ? reading.leftPeakDBFS : reading.rightPeakDBFS }
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { timeline in
            GeometryReader { geometry in
                let fraction = min(1, max(0, (level + 60) / 60))
                let now = timeline.date.timeIntervalSinceReferenceDate
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 2).fill(Color.black.opacity(0.55))
                    VStack(spacing: 0) {
                        Rectangle().fill(.red.opacity(0.7)).frame(height: geometry.size.height * 0.08)
                        Rectangle().fill(.orange.opacity(0.65)).frame(height: geometry.size.height * 0.12)
                        Rectangle().fill(.yellow.opacity(0.55)).frame(height: geometry.size.height * 0.16)
                        Rectangle().fill(.green.opacity(0.45))
                    }
                    .frame(height: geometry.size.height * fraction)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    if let heldPeak = peakHold.displayedPeak(at: now) {
                        let markerY = geometry.size.height * (1 - min(1, max(0, (heldPeak + 60) / 60)))
                        Rectangle()
                            .fill(peakHold.isClippingHeld(at: now) ? Color.red : Color.white)
                            .frame(width: geometry.size.width, height: 2)
                            .position(x: geometry.size.width / 2, y: markerY)
                    }
                    RoundedRectangle(cornerRadius: 2).stroke(.white.opacity(0.12), lineWidth: 0.5)
                }
            }
        }
        .frame(width: 9, height: 174)
        .onAppear { peakHold.observe(level, at: Date().timeIntervalSinceReferenceDate) }
        .onChange(of: level) { _, newLevel in
            peakHold.observe(newLevel, at: Date().timeIntervalSinceReferenceDate)
        }
        .accessibilityLabel(channel == 0 ? "Left channel peak" : "Right channel peak")
        .accessibilityValue(String(format: "%.1f dBFS", level))
        .help(String(format: "%.1f dBFS", level))
    }
}

private struct ResolveAudioFader: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let label: String
    let onEditingChanged: (Bool) -> Void
    @State private var isDragging = false
    private let ticks = [-60.0, -30, -20, -10, 0, 6]

    var body: some View {
        GeometryReader { geometry in
            let h = max(1, geometry.size.height)
            ZStack(alignment: .topLeading) {
                ForEach(ticks, id: \.self) { tick in
                    let y = (1 - (tick - range.lowerBound) / (range.upperBound - range.lowerBound)) * h
                    HStack(spacing: 2) {
                        Text(tick == 0 ? "0" : (tick > 0 ? "+\(Int(tick))" : "\(Int(tick))"))
                            .font(.system(size: 6, design: .monospaced)).foregroundStyle(.tertiary).frame(width: 19, alignment: .trailing)
                        Rectangle().fill(.white.opacity(0.22)).frame(width: 5, height: 1)
                    }
                    .position(x: 15, y: min(h - 3, max(3, y)))
                }
                Capsule().fill(Color.black.opacity(0.65)).frame(width: 3, height: h - 8).position(x: 44, y: h / 2)
                Rectangle().fill(FramewiseStudioPalette.accent.opacity(0.6)).frame(width: 14, height: 1)
                    .position(x: 44, y: valueY(h))
                RoundedRectangle(cornerRadius: 3).fill(LinearGradient(colors: [Color(white: 0.82), Color(white: 0.42)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 22, height: 12)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(.black.opacity(0.65), lineWidth: 0.8))
                    .overlay(Capsule().fill(.black.opacity(0.45)).frame(width: 11, height: 1))
                    .position(x: 44, y: valueY(h))
                Rectangle().fill(Color.clear).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { event in
                            if !isDragging { isDragging = true; onEditingChanged(true) }
                            let fraction = min(1, max(0, 1 - event.location.y / h))
                            value = range.lowerBound + fraction * (range.upperBound - range.lowerBound)
                        }
                        .onEnded { _ in isDragging = false; onEditingChanged(false) }
                    )
                    .accessibilityElement()
                    .accessibilityLabel(label)
                    .accessibilityValue(String(format: "%+.1f dB", value))
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: value = min(range.upperBound, value + 1)
                        case .decrement: value = max(range.lowerBound, value - 1)
                        @unknown default: break
                        }
                    }
            }
        }
        .frame(width: 58)
        .help("Drag to adjust \(label); use VoiceOver increment and decrement for keyboard access")
    }

    private func valueY(_ height: CGFloat) -> CGFloat {
        let fraction = min(1, max(0, (value - range.lowerBound) / (range.upperBound - range.lowerBound)))
        return min(height - 8, max(8, (1 - fraction) * height))
    }
}

private struct ResolveDeliveryProfile: View {
    @Bindable var store: EditorStore
    let missingMediaCount: Int
    let onExport: () -> Void
    let onOpenMedia: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ResolvePanelHeader(title: "Render Settings", detail: "Framewise")
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    Text(store.project.name)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(2)
                    VStack(spacing: 0) {
                        deliveryRow("Format", "QuickTime Movie")
                        deliveryRow("Container", ".mov")
                        deliveryRow("Resolution", resolution)
                        deliveryRow("Frame rate", "\(store.project.frameRate.framesPerSecond.formatted(.number.precision(.fractionLength(0...3)))) fps")
                        deliveryRow("Duration", framewiseTime(Double(store.project.durationFrames) / store.project.frameRate.framesPerSecond))
                    }
                    .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 3))

                    Text("OUTPUT")
                        .font(.system(size: 8, weight: .bold))
                        .tracking(0.7)
                        .foregroundStyle(.secondary)
                    Label("Picture and mixed audio", systemImage: "film")
                        .font(.system(size: 10))
                    Label(store.project.captions.isEmpty ? "No caption cues" : "Captions burned into video", systemImage: "captions.bubble")
                        .font(.system(size: 10))
                    if !store.project.captions.isEmpty {
                        Label("Companion SRT file", systemImage: "doc.text")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }

                    if missingMediaCount > 0 {
                        Label("\(missingMediaCount) source items need relinking.", systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Open Media") { onOpenMedia() }
                            .controlSize(.small)
                    }
                    Spacer(minLength: 4)
                    Button(action: onExport) {
                        Label(store.isBusy ? "Rendering…" : "Export Video", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(FramewiseStudioPalette.accent)
                    .disabled(store.isBusy || store.project.clips.isEmpty || missingMediaCount > 0)
                    .help(missingMediaCount > 0 ? "Relink media before exporting" : "Open export settings")
                }
                .padding(12)
            }
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .trailing) { Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1) }
    }

    private var resolution: String {
        guard let asset = store.project.mediaAssets.first(where: { asset in
            store.project.clips.contains(where: { $0.assetID == asset.id })
        }), asset.width > 0, asset.height > 0 else { return "Timeline source" }
        return "\(asset.width) × \(asset.height)"
    }

    private func deliveryRow(_ title: String, _ value: String) -> some View {
        HStack(spacing: 5) {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(value)
                .foregroundStyle(.white.opacity(0.88))
        }
        .font(.system(size: 9))
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .overlay(alignment: .bottom) { Rectangle().fill(FramewiseStudioPalette.separator).frame(height: 1) }
    }
}

private struct ResolveDeliverySummary: View {
    @Bindable var store: EditorStore
    let missingMediaCount: Int

    var body: some View {
        VStack(spacing: 0) {
            ResolvePanelHeader(title: "Render Status", detail: store.isBusy ? "Active" : "Ready")
            if store.isBusy {
                VStack(alignment: .leading, spacing: 10) {
                    if let progress = store.exportProgress {
                        ProgressView(value: progress)
                    } else {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Text(store.status)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(12)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Label(
                        missingMediaCount == 0 ? "Ready to export" : "Media unavailable",
                        systemImage: missingMediaCount == 0 ? "checkmark.circle" : "exclamationmark.triangle.fill"
                    )
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(missingMediaCount == 0 ? .green : .orange)
                    Text(missingMediaCount == 0
                        ? "The current sequence can be rendered with the supported MOV profile."
                        : "Restore the missing sources in Media before rendering.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(12)
            }
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .leading) { Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1) }
    }
}

private func framewiseTime(_ seconds: Double) -> String {
    let bounded = max(0, seconds.isFinite ? seconds : 0)
    let minutes = Int(bounded / 60)
    let remainder = bounded - Double(minutes * 60)
    return String(format: "%02d:%06.3f", minutes, remainder)
}
