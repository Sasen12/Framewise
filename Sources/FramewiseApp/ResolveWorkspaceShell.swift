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

    private var page: EditorWorkspacePage {
        EditorWorkspacePage(rawValue: pageRawValue) ?? .edit
    }

    private var missingMediaCount: Int {
        let referenced = Set(store.project.clips.map(\.assetID))
        return store.project.mediaAssets.filter {
            referenced.contains($0.id) && !FileManager.default.fileExists(atPath: $0.path)
        }.count
    }

    var body: some View {
        VStack(spacing: 0) {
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
            studioDock
        }
        .background(FramewiseStudioPalette.canvas)
        .accessibilityIdentifier("framewise-studio-shell")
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

    // MARK: Color — shot browser above the picture timeline

    private var colorWorkbench: some View {
        GeometryReader { g in
            let timelineHeight = min(max(245, CGFloat(timelinePanelHeight)), g.size.height * 0.40)
            let inspectorWidth = min(max(280, CGFloat(inspectorPanelWidth)), g.size.width * 0.27)
            VStack(spacing: 0) {
                if showMediaBrowser {
                    ResolveColorFilmstrip(store: store)
                        .frame(height: min(118, max(86, g.size.height * 0.13)))
                }
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        ResolvePanelHeader(title: "Timeline Viewer", detail: store.project.name)
                        programMonitor
                        ResolveTransportBar(store: store, mode: .program)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if showInspector {
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: inspectorWidth) {
                            inspectorPanelWidth = Double(min(430, max(250, $0)))
                        }
                        VStack(spacing: 0) {
                            ResolveColorGradePanel(store: store)
                        }
                        .frame(width: inspectorWidth)
                    }
                }
                .frame(maxHeight: .infinity)
                WorkspaceResizeHandle(axis: .vertical, initialValue: timelineHeight) {
                    timelinePanelHeight = Double(min(max(220, $0), g.size.height * 0.55))
                }
                TimelinePanel(store: store, focus: .picture)
                    .frame(height: timelineHeight)
            }
        }
        .background(FramewiseStudioPalette.canvas)
    }

    // MARK: Audio — mixer, controls and audio-focused timeline

    private var audioWorkbench: some View {
        GeometryReader { g in
            let timelineHeight = min(max(330, CGFloat(timelinePanelHeight)), g.size.height * 0.60)
            let mixerWidth = min(max(250, CGFloat(mediaPanelWidth)), g.size.width * 0.23)
            let inspectorWidth = min(max(270, CGFloat(inspectorPanelWidth)), g.size.width * 0.23)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    if showMediaBrowser {
                        ResolveAudioMixer(store: store, onAddTrack: { store.addTrack(kind: .audio) })
                            .frame(width: mixerWidth)
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: mixerWidth) {
                            mediaPanelWidth = Double(min(430, max(230, $0)))
                        }
                    }
                    VStack(spacing: 0) {
                        ResolvePanelHeader(title: "Program Monitor", detail: store.project.name)
                        programMonitor
                        ResolveTransportBar(store: store, mode: .program)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if showInspector {
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: inspectorWidth) {
                            inspectorPanelWidth = Double(min(420, max(240, $0)))
                        }
                        VStack(spacing: 0) {
                            ResolvePanelHeader(title: "Inspector", detail: "Audio")
                            InspectorPanel(store: store, initialSection: "audio")
                        }
                        .frame(width: inspectorWidth)
                    }
                }
                .frame(maxHeight: .infinity)
                WorkspaceResizeHandle(axis: .vertical, initialValue: timelineHeight) {
                    timelinePanelHeight = Double(min(max(280, $0), g.size.height * 0.72))
                }
                TimelinePanel(store: store, focus: .audio)
                    .frame(height: timelineHeight)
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
        MonitorPanel(
            player: store.programPlayer,
            hasMedia: !store.project.clips.isEmpty,
            placeholder: "Add a video clip to the timeline",
            caption: store.visibleCaption,
            onSelectCaption: store.selectTranscriptCaption,
            titleOverlay: store.visibleTitle,
            captionStyle: store.project.captionStyle ?? CaptionStyle(),
            previewStatus: store.programPreviewStatus,
            previewWarnings: store.programPreviewWarnings,
            onRetry: store.retryProgramPreview,
            videoAspectRatio: store.programAspectRatio,
            showsNativeControls: false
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
        HStack(spacing: 9) {
            Text(framewiseTime(current))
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
            Slider(value: Binding(get: { current }, set: seek(to:)), in: 0...max(duration, 0.001))
                .controlSize(.mini)
                .tint(FramewiseStudioPalette.accent)
                .accessibilityLabel(isSource ? "Scrub source clip" : "Scrub timeline")
            Text(framewiseTime(duration))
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

    private var folders: [(url: URL, count: Int)] {
        let grouped = Dictionary(grouping: store.project.mediaAssets, by: { URL(fileURLWithPath: $0.path).deletingLastPathComponent() })
        return grouped.map { (url: $0.key, count: $0.value.count) }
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
                                guard FileManager.default.fileExists(atPath: folder.url.path) else { return }
                                NSWorkspace.shared.open(folder.url)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: FileManager.default.fileExists(atPath: folder.url.path) ? "folder" : "folder.badge.questionmark")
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
                            .disabled(!FileManager.default.fileExists(atPath: folder.url.path))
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
                        if !FileManager.default.fileExists(atPath: asset.path) {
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
                        .disabled(!FileManager.default.fileExists(atPath: asset.path))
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
                                        width: 140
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

private struct ResolveColorGradePanel: View {
    @Bindable var store: EditorStore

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
            ResolvePanelHeader(title: "Primary", detail: selectedName)

            if selectedVideoClip != nil {
                ScrollView {
                    VStack(alignment: .leading, spacing: 13) {
                        HStack(spacing: 5) {
                            Menu {
                                Button("Warm Balance") {
                                    store.applyColorAdjustmentToSelectedClip(
                                        ColorAdjustment(temperature: 850, tint: 4),
                                        status: "Applied warm balance"
                                    )
                                }
                                Button("Cool Balance") {
                                    store.applyColorAdjustmentToSelectedClip(
                                        ColorAdjustment(temperature: -850, tint: -4),
                                        status: "Applied cool balance"
                                    )
                                }
                                Button("Punchy") {
                                    store.applyColorAdjustmentToSelectedClip(
                                        ColorAdjustment(contrast: 1.15, saturation: 1.08),
                                        status: "Applied Punchy look"
                                    )
                                }
                                Button("Monochrome") {
                                    store.applyColorAdjustmentToSelectedClip(
                                        ColorAdjustment(saturation: 0),
                                        status: "Applied monochrome look"
                                    )
                                }
                            } label: {
                                Label("Looks", systemImage: "sparkles")
                            }
                            .menuStyle(.borderlessButton)
                            .help("Apply an editable starting grade to this shot")

                            Button { store.copySelectedColorAdjustment() } label: {
                                Image(systemName: "doc.on.doc")
                            }
                            .buttonStyle(.borderless)
                            .disabled(selectedVideoClip == nil)
                            .help("Copy this shot’s grade")
                            .accessibilityLabel("Copy color grade")

                            Button { store.pasteColorAdjustmentToSelectedClip() } label: {
                                Image(systemName: "document.on.clipboard")
                            }
                            .buttonStyle(.borderless)
                            .disabled(!store.canPasteColorAdjustment || selectedVideoClip == nil)
                            .help("Paste the copied grade onto this shot")
                            .accessibilityLabel("Paste color grade")

                            Spacer(minLength: 0)
                            Button { store.resetSelectedColorAdjustment() } label: {
                                Image(systemName: "arrow.counterclockwise")
                            }
                            .buttonStyle(.borderless)
                            .disabled(selectedVideoClip?.colorAdjustment == nil || store.isBusy)
                            .help("Reset this shot’s grade")
                            .accessibilityLabel("Reset shot grade")
                        }
                        .font(.system(size: 10, weight: .medium))

                        colorSection("LIGHT") {
                            ResolveColorGradeSlider(
                                title: "Exposure",
                                value: $store.selectedExposure,
                                range: -2...2,
                                valueLabel: String(format: "%+.2f EV", store.selectedExposure),
                                isModified: abs(store.selectedExposure) > 0.001,
                                onEditingChanged: colorEditingChanged,
                                onReset: { resetColorValue(0, value: $store.selectedExposure) }
                            )
                            ResolveColorGradeSlider(
                                title: "Contrast",
                                value: $store.selectedContrast,
                                range: 0.5...1.5,
                                valueLabel: String(format: "%.2f", store.selectedContrast),
                                isModified: abs(store.selectedContrast - 1) > 0.001,
                                onEditingChanged: colorEditingChanged,
                                onReset: { resetColorValue(1, value: $store.selectedContrast) }
                            )
                            ResolveColorGradeSlider(
                                title: "Saturation",
                                value: $store.selectedSaturation,
                                range: 0...2,
                                valueLabel: String(format: "%.2f", store.selectedSaturation),
                                isModified: abs(store.selectedSaturation - 1) > 0.001,
                                onEditingChanged: colorEditingChanged,
                                onReset: { resetColorValue(1, value: $store.selectedSaturation) }
                            )
                        }

                        colorSection("WHITE BALANCE") {
                            ResolveColorGradeSlider(
                                title: "Temperature",
                                value: $store.selectedTemperature,
                                range: -2_500...2_500,
                                valueLabel: String(format: "%.0f K", 6_500 + store.selectedTemperature),
                                isModified: abs(store.selectedTemperature) > 0.5,
                                onEditingChanged: colorEditingChanged,
                                onReset: { resetColorValue(0, value: $store.selectedTemperature) }
                            )
                            ResolveColorGradeSlider(
                                title: "Tint",
                                value: $store.selectedTint,
                                range: -100...100,
                                valueLabel: String(format: "%+.0f", store.selectedTint),
                                isModified: abs(store.selectedTint) > 0.1,
                                onEditingChanged: colorEditingChanged,
                                onReset: { resetColorValue(0, value: $store.selectedTint) }
                            )
                        }

                        colorSection("TONAL RANGE") {
                            ResolveColorGradeSlider(
                                title: "Highlight Recovery",
                                value: $store.selectedHighlightRecovery,
                                range: 0...1,
                                valueLabel: "\(Int((store.selectedHighlightRecovery * 100).rounded()))%",
                                isModified: store.selectedHighlightRecovery > 0.001,
                                onEditingChanged: colorEditingChanged,
                                onReset: { resetColorValue(0, value: $store.selectedHighlightRecovery) }
                            )
                            ResolveColorGradeSlider(
                                title: "Shadow Lift",
                                value: $store.selectedShadowLift,
                                range: 0...1,
                                valueLabel: "\(Int((store.selectedShadowLift * 100).rounded()))%",
                                isModified: store.selectedShadowLift > 0.001,
                                onEditingChanged: colorEditingChanged,
                                onReset: { resetColorValue(0, value: $store.selectedShadowLift) }
                            )
                        }

                        Label("Applied in preview and video export", systemImage: "checkmark.circle")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(10)
                }
            } else {
                ContentUnavailableView(
                    "Select a Video Clip",
                    systemImage: "circle.lefthalf.filled",
                    description: Text("Select a shot in the clip strip or timeline to make a non-destructive primary grade.")
                )
                .font(.callout)
            }
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .leading) { Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1) }
        .onDisappear { store.endSelectedColorAdjustmentEditing() }
    }

    private func colorSection<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(title)
                    .font(.system(size: 8, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            content()
        }
        .padding(9)
        .background(FramewiseStudioPalette.raisedPanel.opacity(0.7), in: RoundedRectangle(cornerRadius: 4))
        .overlay {
            RoundedRectangle(cornerRadius: 4)
                .stroke(FramewiseStudioPalette.separator.opacity(0.8), lineWidth: 1)
        }
    }

    private func colorEditingChanged(_ editing: Bool) {
        if editing { store.beginSelectedColorAdjustmentEditing() }
        else { store.endSelectedColorAdjustmentEditing() }
    }

    private func resetColorValue(_ value: Double, value binding: Binding<Double>) {
        store.beginSelectedColorAdjustmentEditing()
        binding.wrappedValue = value
        store.endSelectedColorAdjustmentEditing()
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

private struct ResolveAudioMixer: View {
    @Bindable var store: EditorStore
    let onAddTrack: () -> Void

    private var tracks: [TimelineTrack] { store.project.tracks.filter { $0.kind == .audio } }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mixer")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Track control")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: onAddTrack) { Image(systemName: "plus") }
                    .buttonStyle(.borderless)
                    .help("Add audio track")
            }
            .padding(.horizontal, 10)
            .frame(height: 38)
            Divider()

            HStack {
                Text("PROGRAM")
                    .font(.system(size: 8, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("dB")
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 9)
            .frame(height: 24)
            AudioMeterView(reading: store.audioMeterReading)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
            Divider()

            if tracks.isEmpty {
                ContentUnavailableView(
                    "No Audio Tracks",
                    systemImage: "waveform",
                    description: Text("Add audio media or create an audio track.")
                )
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        if tracks.contains(where: \.isSoloed) {
                            Label("SOLO ACTIVE · OTHER TRACKS MUTED", systemImage: "headphones")
                                .font(.system(size: 8, weight: .bold))
                                .tracking(0.35)
                                .foregroundStyle(FramewiseStudioPalette.accent)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 4)
                        }
                        ForEach(tracks) { track in
                            let clips = store.project.clips
                                .filter { $0.trackID == track.id }
                                .sorted { $0.timelineStartFrame < $1.timelineStartFrame }
                            VStack(spacing: 5) {
                                HStack(spacing: 5) {
                                Button {
                                    if let clip = clips.first { store.selectClip(clip) }
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "waveform")
                                            .foregroundStyle(FramewiseStudioPalette.accent)
                                            .frame(width: 17)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(track.name)
                                                .font(.system(size: 10, weight: .semibold))
                                                .lineLimit(1)
                                            Text("\(clips.count) clips")
                                                .font(.system(size: 8))
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(clips.isEmpty)

                                Button { store.toggleTrackSolo(track.id) } label: {
                                    Text("S")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundStyle(track.isSoloed ? FramewiseStudioPalette.canvas : .secondary)
                                        .frame(width: 22, height: 22)
                                        .background(track.isSoloed ? FramewiseStudioPalette.accent : Color.clear, in: RoundedRectangle(cornerRadius: 3))
                                }
                                .buttonStyle(.borderless)
                                .help(track.isSoloed ? "Unsolo \(track.name)" : "Solo \(track.name)")
                                .accessibilityLabel(track.isSoloed ? "Unsolo \(track.name)" : "Solo \(track.name)")

                                Button { store.toggleTrackMuted(track.id) } label: {
                                    Image(systemName: track.isMuted ? "speaker.slash.fill" : "speaker.wave.2")
                                        .foregroundStyle(track.isMuted ? .orange : .secondary)
                                        .frame(width: 28, height: 28)
                                }
                                .buttonStyle(.borderless)
                                .help(track.isMuted ? "Unmute \(track.name)" : "Mute \(track.name)")
                                }
                                HStack(spacing: 6) {
                                    Text(track.audioGainDB <= -60 ? "−∞" : String(format: "%+.1f", track.audioGainDB))
                                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 36, alignment: .trailing)
                                    Slider(
                                        value: Binding(
                                            get: { track.audioGainDB },
                                            set: { store.setAudioTrackGainDB($0, for: track.id) }
                                        ),
                                        in: -60...12,
                                        onEditingChanged: { editing in
                                            if editing { store.beginAudioTrackGainEditing(track.id) }
                                            else { store.endAudioTrackGainEditing() }
                                        }
                                    )
                                    .controlSize(.small)
                                    .tint(FramewiseStudioPalette.accent)
                                    .help("Set the level for all clips on \(track.name)")
                                    .accessibilityLabel("\(track.name) level")
                                    .accessibilityValue(track.audioGainDB <= -60 ? "minus infinity decibels" : String(format: "%+.1f dB", track.audioGainDB))
                                    Text("dB")
                                        .font(.system(size: 8, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(track.isSoloed ? FramewiseStudioPalette.accent.opacity(0.09) : Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 3))
                            .overlay(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 1)
                                    .fill(track.isMuted ? .orange : FramewiseStudioPalette.accent)
                                    .frame(width: 2)
                            }
                        }
                    }
                    .padding(7)
                }
            }
        }
        .background(FramewiseStudioPalette.panel)
        .overlay(alignment: .trailing) { Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1) }
        .onDisappear { store.endAudioTrackGainEditing() }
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
                    ProgressView()
                        .controlSize(.small)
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
