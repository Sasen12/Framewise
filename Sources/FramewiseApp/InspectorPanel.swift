import AppKit
import FramewiseCore
import Observation
import SwiftUI
import UniformTypeIdentifiers

private enum InspectorTab: String, CaseIterable, Identifiable {
    case clip
    case color
    case audio
    case text

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clip: "Clip"
        case .color: "Color"
        case .audio: "Audio"
        case .text: "Text"
        }
    }

    var symbol: String {
        switch self {
        case .clip: "film"
        case .color: "slider.horizontal.3"
        case .audio: "waveform"
        case .text: "textformat"
        }
    }
}

@MainActor
@Observable
final class CreativeAssistantSession {
    var draft = ""
    var messages: [CreativeAssistantMessage] = []
    var models: [LocalAIModel] = []
    var selectedModel = ""
    var isRefreshing = false
    var isGenerating = false
    var plan: CreativeEditPlan?
    var planRequest: CreativePlanRequest?
    var planMessageID: UUID?
    var status = "Refresh to check for installed local models."
}

struct CreativeAssistantMessage: Identifiable, Equatable {
    enum Role: Equatable { case user, assistant }
    var id = UUID()
    var role: Role
    var text: String
}

struct InspectorPanel: View {
    @Bindable var store: EditorStore
    @State private var titleDraft = ""
    @State private var markerDraft = ""
    @State private var normalizationTargetLUFS = -16.0
    @AppStorage("Framewise.Inspector.showQuietPauseReview") private var showsQuietPauseReview = false
    @AppStorage("Framewise.Workspace.inspectorSection") private var inspectorSectionRawValue = InspectorTab.clip.rawValue

    private var inspectorSection: InspectorTab {
        InspectorTab(rawValue: inspectorSectionRawValue) ?? .clip
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("INSPECTOR")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(1)
                .foregroundStyle(.secondary)

            Picker("Inspector Section", selection: $inspectorSectionRawValue) {
                ForEach(InspectorTab.allCases) { tab in
                    Label(tab.title, systemImage: tab.symbol)
                        .tag(tab.rawValue)
                        .help(tab.title)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .controlSize(.small)
            .accessibilityLabel("Inspector section")

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch inspectorSection {
                    case .clip:
                        clipInspectorContent
                    case .color:
                        colorInspectorContent
                    case .audio:
                        audioInspectorContent
                    case .text:
                        textInspectorContent
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
            }
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.35))
        .onChange(of: store.selectedTitleID) { _, _ in
            titleDraft = store.selectedTitle?.text ?? ""
        }
        .onChange(of: store.selectedTimelineMarkerID) { _, _ in
            markerDraft = store.selectedTimelineMarker?.name ?? ""
        }
        .onAppear {
            titleDraft = store.selectedTitle?.text ?? ""
            markerDraft = store.selectedTimelineMarker?.name ?? ""
        }
    }

    @ViewBuilder
    private var clipInspectorContent: some View {
        if let clip = store.selectedClip {
            let trackKind = store.project.tracks.first(where: { $0.id == clip.trackID })?.kind
            let linkedAudioExists = clip.linkedGroupID.map { groupID in
                store.project.clips.contains { candidate in
                    candidate.linkedGroupID == groupID
                        && store.project.tracks.first(where: { $0.id == candidate.trackID })?.kind == .audio
                }
            } ?? false

            if let asset = store.project.mediaAssets.first(where: { $0.id == clip.assetID }),
               !FileManager.default.fileExists(atPath: asset.path) {
                Label("Source media is missing", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                Button("Relink Source Media") { relinkMedia(asset) }
                    .buttonStyle(.bordered)
            }

            section("Selected Clip") {
                value("Media", store.project.mediaAssets.first(where: { $0.id == clip.assetID })?.name ?? "Missing")
                value("Track", store.project.tracks.first(where: { $0.id == clip.trackID })?.name ?? "—")
                value("Start", "frame \(clip.timelineStartFrame)")
                value("Duration", "\(clip.durationFrames) frames")
                value("Source in", String(format: "%.3f s", clip.sourceIn.seconds))
                if linkedAudioExists {
                    Label("Linked audio", systemImage: "link")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }

            Button("Remove from Timeline", role: .destructive) { store.deleteSelectedClip() }
                .buttonStyle(.bordered)

            if trackKind == .video {
                section("Image") {
                    let adjustment = clip.videoAdjustment ?? VideoAdjustment()
                    HStack {
                        Button("−") { store.adjustSelectedScale(by: 1 / 1.1) }
                            .help("Zoom out")
                        Text("Scale \(Int((adjustment.scale * 100).rounded()))%")
                            .font(.system(size: 10, design: .monospaced))
                        Button("+") { store.adjustSelectedScale(by: 1.1) }
                            .help("Zoom in")
                        Button("Center") { store.centerSelectedVideo() }
                    }
                    HStack {
                        Button("←") { store.adjustSelectedPosition(horizontal: -0.05) }
                            .help("Move video left")
                        Button("→") { store.adjustSelectedPosition(horizontal: 0.05) }
                            .help("Move video right")
                        Text(String(format: "X %+.2f", adjustment.offsetX))
                            .font(.system(size: 9, design: .monospaced))
                        Button("↑") { store.adjustSelectedPosition(vertical: 0.05) }
                            .help("Move video up")
                        Button("↓") { store.adjustSelectedPosition(vertical: -0.05) }
                            .help("Move video down")
                        Text(String(format: "Y %+.2f", adjustment.offsetY))
                            .font(.system(size: 9, design: .monospaced))
                    }
                    HStack {
                        Button("Opacity −") { store.adjustSelectedOpacity(by: -0.1) }
                        Text("\(Int((adjustment.opacity * 100).rounded()))%")
                            .font(.system(size: 10, design: .monospaced))
                        Button("Opacity +") { store.adjustSelectedOpacity(by: 0.1) }
                    }
                    HStack {
                        Button("Crop +5%") { store.adjustSelectedCrop(by: 0.05) }
                        Button("Reset Crop") { store.resetSelectedCrop() }
                    }
                    HStack {
                        Button("Fade In 0.5s") {
                            store.setSelectedFade(.video, edge: .start, durationFrames: Int64((store.project.frameRate.framesPerSecond * 0.5).rounded()))
                        }
                        Button("Fade Out 0.5s") {
                            store.setSelectedFade(.video, edge: .end, durationFrames: Int64((store.project.frameRate.framesPerSecond * 0.5).rounded()))
                        }
                    }
                }

                section("Transitions") {
                    Button("Cross Dissolve Before · 0.5s") {
                        store.addCrossDissolveBeforeSelected(durationFrames: Int64((store.project.frameRate.framesPerSecond * 0.5).rounded()))
                    }
                    .help("Overlap this clip with the previous clip and fade picture and linked audio across the cut")
                }
            }
        } else if let title = store.selectedTitle {
            section("Title Overlay") {
                value("Track", store.project.tracks.first(where: { $0.id == title.trackID })?.name ?? "T1")
                value("Start", "frame \(title.startFrame)")
                value("Duration", formatTime(Double(title.endFrame - title.startFrame) / store.project.frameRate.framesPerSecond))
                Button("Remove Title", role: .destructive) { store.deleteSelectedTitle() }
            }
            Label("Edit title wording and appearance in Text.", systemImage: "textformat")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        } else if let marker = store.selectedTimelineMarker {
            section("Timeline Marker") {
                TextField("Marker name", text: $markerDraft)
                    .onSubmit { store.renameSelectedTimelineMarker(markerDraft) }
                Button("Apply Name") { store.renameSelectedTimelineMarker(markerDraft) }
                    .disabled(markerDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || markerDraft == marker.name)
                value("Position", formatTime(Double(marker.frame) / store.project.frameRate.framesPerSecond))
                value("Frame", "\(marker.frame)")
                Button("Remove Marker", role: .destructive) { store.deleteSelectedTimelineMarker() }
            }
        } else if let asset = store.selectedAsset {
            if !FileManager.default.fileExists(atPath: asset.path) {
                Label("Source media is missing", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                Button("Relink Source Media") { relinkMedia(asset) }
                    .buttonStyle(.bordered)
            }
            section("Source Media") {
                value("Name", asset.name)
                value("Duration", formatTime(asset.duration.seconds))
                value("Video", "\(asset.width) × \(asset.height)")
                value("Frame rate", asset.nominalFrameRate > 0 ? String(format: "%.3f fps", asset.nominalFrameRate) : "Unknown")
                value("Size", asset.fileSize.map(formatBytes) ?? "Unknown")
            }
            Text(asset.path)
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .textSelection(.enabled)
        } else {
            ContentUnavailableView("Nothing Selected", systemImage: "slider.horizontal.3", description: Text("Select a media item or timeline clip to inspect it."))
                .font(.callout)
        }

        Divider()
        section("Project") {
            value("Frame rate", String(format: "%.3f fps", store.project.frameRate.framesPerSecond))
            value("Duration", formatTime(Double(store.project.durationFrames) / store.project.frameRate.framesPerSecond))
            value("Schema", "v\(store.project.schemaVersion)")
        }
    }

    @ViewBuilder
    private var colorInspectorContent: some View {
        if let clip = store.selectedClip,
           store.project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video {
            let color = clip.colorAdjustment ?? ColorAdjustment()
            section("Color") {
                HStack {
                    Button("Exposure −") { store.adjustSelectedExposure(by: -0.25) }
                    Text(String(format: "%+.2f EV", color.exposureEV))
                        .font(.system(size: 10, design: .monospaced))
                    Button("+") { store.adjustSelectedExposure(by: 0.25) }
                }
                HStack {
                    Button("Contrast −") { store.adjustSelectedContrast(by: -0.1) }
                    Text(String(format: "%.1f", color.contrast))
                        .font(.system(size: 10, design: .monospaced))
                    Button("+") { store.adjustSelectedContrast(by: 0.1) }
                }
                HStack {
                    Button("Saturation −") { store.adjustSelectedSaturation(by: -0.1) }
                    Text(String(format: "%.1f", color.saturation))
                        .font(.system(size: 10, design: .monospaced))
                    Button("+") { store.adjustSelectedSaturation(by: 0.1) }
                }
                Button("Reset Color") { store.resetSelectedColorAdjustment() }
                    .disabled(clip.colorAdjustment == nil)
            }
        } else {
            ContentUnavailableView("Select a Video Clip", systemImage: "slider.horizontal.3", description: Text("Exposure, contrast, and saturation controls appear here for the selected video clip."))
                .font(.callout)
        }
    }

    @ViewBuilder
    private var audioInspectorContent: some View {
        if let clip = store.selectedClip {
            let trackKind = store.project.tracks.first(where: { $0.id == clip.trackID })?.kind
            let audioClip = trackKind == .audio ? clip : audioCompanion(for: clip)

            if trackKind == .audio || audioClip != nil {
                section("Audio") {
                    let gain = audioClip?.audioGain ?? 1
                    Text(String(format: "Clip gain %.1f dB", 20 * log10(max(gain, 0.0001))))
                        .font(.system(size: 10, design: .monospaced))
                    if let measured = audioClip?.integratedLoudnessLUFS {
                        Text(String(format: "Source loudness %.1f LUFS", measured))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                        if let normalizationGain = audioClip?.audioNormalizationGainDB {
                            Text(String(format: "Normalization gain %+.1f dB · target %.1f LUFS", normalizationGain, audioClip?.normalizationTargetLUFS ?? normalizationTargetLUFS))
                                .font(.system(size: 10, design: .monospaced))
                        }
                    }
                    HStack {
                        Button("− 0.5 dB") { store.adjustSelectedAudioGain(by: -0.5) }
                        Button("+ 0.5 dB") { store.adjustSelectedAudioGain(by: 0.5) }
                    }
                    Picker("Target", selection: $normalizationTargetLUFS) {
                        Text("−23 LUFS").tag(-23.0)
                        Text("−16 LUFS").tag(-16.0)
                        Text("−14 LUFS").tag(-14.0)
                    }
                    .pickerStyle(.segmented)
                    .help("Select the integrated loudness target for this clip")
                    Button(store.normalizingClipID == audioClip?.id ? "Measuring…" : "Analyze & Normalize") {
                        store.normalizeSelectedAudio(targetLUFS: normalizationTargetLUFS)
                    }
                    .disabled(audioClip == nil || store.normalizingClipID != nil)
                    .help("Measure ITU-R integrated loudness and apply gain to the selected target")
                    if audioClip?.audioNormalizationGainDB != nil {
                        Button("Reset Normalization") { store.resetSelectedAudioNormalization() }
                    }
                    HStack {
                        Button("Fade In 0.5s") {
                            store.setSelectedFade(.audio, edge: .start, durationFrames: Int64((store.project.frameRate.framesPerSecond * 0.5).rounded()))
                        }
                        Button("Fade Out 0.5s") {
                            store.setSelectedFade(.audio, edge: .end, durationFrames: Int64((store.project.frameRate.framesPerSecond * 0.5).rounded()))
                        }
                    }
                    Divider()
                    DisclosureGroup(isExpanded: $showsQuietPauseReview) {
                        quietPauseReviewControls
                    } label: {
                        HStack(spacing: 6) {
                            Label("Quiet-Pause Review", systemImage: "waveform")
                                .font(.system(size: 11, weight: .semibold))
                            Spacer(minLength: 4)
                            if !store.silenceCutSuggestions.isEmpty {
                                Text("\(store.silenceCutSuggestions.count)")
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onChange(of: store.silenceCutSuggestions.count) { _, count in
                        if count > 0 { showsQuietPauseReview = true }
                    }
                    .onChange(of: store.silenceDetectionStatus) { _, status in
                        if !status.isEmpty { showsQuietPauseReview = true }
                    }
                }
            } else {
                ContentUnavailableView("No Linked Audio", systemImage: "waveform", description: Text("Select an audio clip or a video clip with linked audio to edit gain, fades, and loudness."))
                    .font(.callout)
            }
        } else {
            ContentUnavailableView("Select an Audio Clip", systemImage: "waveform", description: Text("Audio controls appear here when an audio clip or linked video audio is selected."))
                .font(.callout)
        }
    }

    @ViewBuilder
    private var quietPauseReviewControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Review each quiet region before removing it. A ripple cut moves later clips on every track.")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("No results in noisy audio? Raise the threshold carefully.")
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
            Text(String(format: "Quiet below %.0f dBFS", store.silenceThresholdDBFS))
                .font(.system(size: 10, weight: .medium))
            Slider(value: $store.silenceThresholdDBFS, in: -60 ... -24, step: 1)
                .accessibilityLabel("Silence threshold in dBFS")
            Text(String(format: "Minimum pause %.1f seconds", store.minimumSilenceDurationSeconds))
                .font(.system(size: 10, weight: .medium))
            Slider(value: $store.minimumSilenceDurationSeconds, in: 0.2 ... 3, step: 0.1)
                .accessibilityLabel("Minimum quiet pause duration")
            Button(store.isDetectingSilence ? "Scanning Audio…" : "Find Quiet Pauses") {
                store.detectSilenceInSelectedAudio()
            }
            .disabled(store.isDetectingSilence || store.isBusy)
            .help("Scan the selected clip's source audio for quiet pauses. Cutting a result ripples all timeline tracks.")
            Text(store.silenceDetectionStatus)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(store.silenceCutSuggestions) { suggestion in
                let startSeconds = Double(suggestion.timelineStartFrame) / store.project.frameRate.framesPerSecond
                let endSeconds = Double(suggestion.timelineEndFrame) / store.project.frameRate.framesPerSecond
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(formatTime(startSeconds)) – \(formatTime(endSeconds)) · \(String(format: "%.1f dBFS", suggestion.region.averageLevelDBFS))")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Review") { store.reviewQuietPause(suggestion) }
                            .disabled(!store.canReviewQuietPause(suggestion))
                        Button("Ripple Cut · \(formatTime(endSeconds - startSeconds))") {
                            store.rippleCutQuietPause(suggestion)
                        }
                        .disabled(!store.canApplySilenceCut(suggestion))
                        .help("Remove this reviewed interval from all tracks as one undoable ripple edit")
                    }
                    if store.canReviewQuietPause(suggestion) && !store.canApplySilenceCut(suggestion) {
                        Label("Ripple cut unavailable across a transition.", systemImage: "exclamationmark.triangle")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private var textInspectorContent: some View {
        if let title = store.selectedTitle {
            section("Title Overlay") {
                TextField("Title text", text: $titleDraft, axis: .vertical)
                    .lineLimit(2...4)
                Button("Apply Text") { store.updateSelectedTitleText(titleDraft) }
                    .disabled(titleDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || titleDraft == title.text)
                value("Track", store.project.tracks.first(where: { $0.id == title.trackID })?.name ?? "T1")
                value("Start", "frame \(title.startFrame)")
                value("Duration", formatTime(Double(title.endFrame - title.startFrame) / store.project.frameRate.framesPerSecond))
            }

            section("Title Style") {
                Picker("Font", selection: Binding(
                    get: { title.fontName },
                    set: { store.setSelectedTitleFontName($0) }
                )) {
                    ForEach(StylePalette.fontNames, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.menu)
                HStack {
                    Button("Text −") { store.adjustSelectedTitleSize(by: 1 / 1.1) }
                    Text("\(Int((title.fontScale * 100).rounded()))% frame")
                        .font(.system(size: 10, design: .monospaced))
                    Button("Text +") { store.adjustSelectedTitleSize(by: 1.1) }
                }
                HStack {
                    Button("Move Up") { store.adjustSelectedTitleVerticalPosition(by: 0.035) }
                    Button("Move Down") { store.adjustSelectedTitleVerticalPosition(by: -0.035) }
                }
                Button(title.background.alpha > 0 ? "Hide Backplate" : "Show Backplate") {
                    store.toggleSelectedTitleBackplate()
                }
                ColorPaletteRow(label: "Text", options: StylePalette.textColors, selection: title.foreground) {
                    store.setSelectedTitleForeground($0)
                }
                ColorPaletteRow(label: "Backplate", options: StylePalette.backplateColors, selection: title.background) {
                    store.setSelectedTitleBackground($0)
                }
            }
        }

        if !store.project.captions.isEmpty {
            let captionStyle = store.project.captionStyle ?? CaptionStyle()
            TranscriptEditingPanel(store: store)
            Divider()
            section("Caption Style") {
                Picker("Font", selection: Binding(
                    get: { captionStyle.fontName },
                    set: { store.setCaptionFontName($0) }
                )) {
                    ForEach(StylePalette.fontNames, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.menu)
                HStack {
                    Button("Text −") { store.adjustCaptionSize(by: 1 / 1.1) }
                    Text("\(Int((captionStyle.fontScale * 100).rounded()))% frame")
                        .font(.system(size: 10, design: .monospaced))
                    Button("Text +") { store.adjustCaptionSize(by: 1.1) }
                }
                Button(captionStyle.background.alpha > 0 ? "Hide Backplate" : "Show Backplate") {
                    store.toggleCaptionBackplate()
                }
                ColorPaletteRow(label: "Text", options: StylePalette.textColors, selection: captionStyle.foreground) {
                    store.setCaptionForeground($0)
                }
                ColorPaletteRow(label: "Backplate", options: StylePalette.backplateColors, selection: captionStyle.background) {
                    store.setCaptionBackground($0)
                }
            }
        } else if store.selectedTitle == nil {
            Label {
                VStack(alignment: .leading, spacing: 3) {
                    Text("No Text Items")
                        .font(.system(size: 11, weight: .semibold))
                    Text(store.selectedClip == nil
                        ? "Select a clip, import captions, or add a title."
                        : "Transcribe this clip or import captions to begin.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } icon: {
                Image(systemName: "text.bubble")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }

        if store.selectedClip == nil {
            Label("Select a timeline clip to enable transcription.", systemImage: "waveform.and.mic")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        SpeechTranscriptionPanel(store: store)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 12, weight: .semibold))
            content()
        }
    }

    private func value(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(value).multilineTextAlignment(.trailing).textSelection(.enabled)
        }
        .font(.system(size: 10))
    }

    private func audioCompanion(for clip: TimelineClip) -> TimelineClip? {
        guard let groupID = clip.linkedGroupID else { return nil }
        return store.project.clips.first { candidate in
            candidate.linkedGroupID == groupID
                && store.project.tracks.first(where: { $0.id == candidate.trackID })?.kind == .audio
        }
    }

    private func relinkMedia(_ asset: MediaAsset) {
        let panel = NSOpenPanel()
        panel.title = "Relink \(asset.name)"
        panel.message = "Choose the matching source file. Existing timeline edits will be preserved."
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            Task { await store.relinkMedia(asset, to: url) }
        }
    }
}

private struct TranscriptEditingPanel: View {
    @Bindable var store: EditorStore
    @State private var searchText = ""
    @State private var editDraft = ""

    private var filteredCaptions: [Caption] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let sorted = store.project.captions.sorted { $0.startFrame < $1.startFrame }
        guard !query.isEmpty else { return sorted }
        return sorted.filter { $0.text.localizedCaseInsensitiveContains(query) }
    }

    private var allFilteredCaptionsSelected: Bool {
        let visibleIDs = Set(filteredCaptions.map(\.id))
        return !visibleIDs.isEmpty && visibleIDs.isSubset(of: store.transcriptAssemblySelection)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Transcript Editing")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text("\(store.project.captions.count) cues")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            TextField("Find a spoken phrase…", text: $searchText)
                .textFieldStyle(.roundedBorder)
            HStack {
                Button { store.moveTranscriptSelection(by: -1) } label: {
                    Image(systemName: "chevron.up")
                }
                .buttonStyle(.borderless)
                .help("Select the previous transcript cue")
                Button { store.moveTranscriptSelection(by: 1) } label: {
                    Image(systemName: "chevron.down")
                }
                .buttonStyle(.borderless)
                .help("Select the next transcript cue")
                Text("Select a cue to seek the Program monitor.")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
            }
            HStack(spacing: 6) {
                Button(allFilteredCaptionsSelected ? "Clear Shown" : "Select Shown") {
                    store.setTranscriptAssemblyCues(filteredCaptions.map(\.id), selected: !allFilteredCaptionsSelected)
                }
                .disabled(filteredCaptions.isEmpty || store.isBusy)
                .help("Add or remove the currently shown cues from the new cut selection")
                Spacer(minLength: 0)
                Text("\(store.transcriptAssemblySelection.count) selected")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.secondary)
                if let passagePosition = store.selectedAssemblyPassagePosition {
                    Text("· \(passagePosition)/\(store.selectedAssemblyPassageCount) order")
                        .font(.system(size: 8, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Button { store.moveSelectedAssemblyPassage(by: -1) } label: {
                    Image(systemName: "arrow.up")
                }
                .buttonStyle(.borderless)
                .disabled(!store.canMoveSelectedAssemblyPassageEarlier || store.isBusy)
                .help("Move the selected transcript passage earlier in the new cut")
                .accessibilityLabel("Move selected passage earlier")
                Button { store.moveSelectedAssemblyPassage(by: 1) } label: {
                    Image(systemName: "arrow.down")
                }
                .buttonStyle(.borderless)
                .disabled(!store.canMoveSelectedAssemblyPassageLater || store.isBusy)
                .help("Move the selected transcript passage later in the new cut")
                .accessibilityLabel("Move selected passage later")
            }
            Button { store.selectImportantTranscriptCues() } label: {
                Label("Select Important", systemImage: "star.fill")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.borderless)
            .disabled(!store.project.captions.contains(where: \.isImportant) || store.isBusy)
            .help("Replace the new cut selection with transcript cues marked important")

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(filteredCaptions) { caption in
                        let isInAssembly = store.transcriptAssemblySelection.contains(caption.id)
                        HStack(alignment: .top, spacing: 3) {
                            Button {
                                store.toggleTranscriptAssemblyCue(caption.id)
                            } label: {
                                Image(systemName: isInAssembly ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 11))
                                    .foregroundStyle(isInAssembly ? Color.accentColor : Color.secondary)
                                    .frame(width: 14, height: 16)
                            }
                            .buttonStyle(.plain)
                            .help(isInAssembly ? "Remove this cue from the new cut" : "Include this cue in the new cut")
                            Button {
                                store.toggleTranscriptCaptionImportance(caption.id)
                            } label: {
                                Image(systemName: caption.isImportant ? "star.fill" : "star")
                                    .font(.system(size: 10))
                                    .foregroundStyle(caption.isImportant ? Color.yellow : Color.secondary)
                                    .frame(width: 14, height: 16)
                            }
                            .buttonStyle(.plain)
                            .disabled(store.isBusy)
                            .help(caption.isImportant ? "Remove the important mark" : "Mark this transcript cue as important")
                            Button {
                                store.selectTranscriptCaption(caption.id)
                            } label: {
                                HStack(alignment: .top, spacing: 5) {
                                Text(formatTime(store.project.frameRate.time(forFrame: caption.startFrame).seconds))
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 40, alignment: .leading)
                                Text(caption.text)
                                    .font(.system(size: 10))
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(2)
                                Spacer(minLength: 0)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Move the playhead to this spoken phrase")
                        }
                        .padding(.horizontal, 5)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            caption.id == store.selectedCaptionID
                                ? Color.accentColor.opacity(0.2)
                                : (isInAssembly ? Color.orange.opacity(0.12) : Color.clear),
                            in: RoundedRectangle(cornerRadius: 4)
                        )
                    }
                    if filteredCaptions.isEmpty {
                        Text("No transcript cues match this search.")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 6)
                    }
                }
            }
            .frame(maxHeight: 190)
            .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 5))

            Button {
                store.assembleTranscriptSelection()
            } label: {
                Label("Build New Cut · \(store.transcriptAssemblySelection.count)", systemImage: "film.stack")
                    .frame(maxWidth: .infinity)
            }
            .disabled(store.transcriptAssemblySelection.isEmpty || store.isBusy)
            .help("Join selected cues in source order in a separate project; Save opens a new file location so the source project is not overwritten")

            if let caption = store.selectedCaption {
                Text("\(formatTime(store.project.frameRate.time(forFrame: caption.startFrame).seconds))–\(formatTime(store.project.frameRate.time(forFrame: caption.endFrame).seconds))")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.secondary)
                TextField("Edit selected transcript cue", text: $editDraft, axis: .vertical)
                    .lineLimit(1...3)
                    .textFieldStyle(.roundedBorder)
                    .disabled(store.isBusy)
                HStack(spacing: 5) {
                    Button("Apply Text") { store.applySelectedTranscriptText(editDraft) }
                        .disabled(store.isBusy || editDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || editDraft == caption.text)
                        .help("Save this transcript edit to the project")
                    Button("Ripple Cut Phrase", systemImage: "scissors") {
                        store.rippleCutSelectedTranscriptPhrase()
                    }
                    .disabled(store.isBusy || !store.canRippleCutSelectedCaption)
                    .help("Remove this caption's time from every track, close the gap and remap later captions; undo restores the edit")
                }
                if !store.canRippleCutSelectedCaption {
                    Text("This cue crosses a dissolve or is outside the editable timeline range.")
                        .font(.system(size: 9))
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .onChange(of: store.selectedCaptionID) { _, _ in
            editDraft = store.selectedCaption?.text ?? ""
        }
        .onAppear {
            editDraft = store.selectedCaption?.text ?? ""
        }
    }
}

private struct SpeechTranscriptionPanel: View {
    @Bindable var store: EditorStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("On-device Transcription")
                    .font(.system(size: 12, weight: .semibold))
                Spacer(minLength: 4)
                Button {
                    Task { await store.refreshSpeechLanguages(force: true) }
                } label: {
                    if store.isRefreshingSpeechLanguages {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .buttonStyle(.plain)
                .disabled(store.isRefreshingSpeechLanguages || store.isInstallingSpeechLanguage)
                .help("Check languages supported by macOS on-device transcription")
                .accessibilityLabel("Refresh transcription languages")
            }

            if !store.speechLanguages.isEmpty {
                Text("Apple SpeechTranscriber · on-device")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)
                Picker("Language", selection: $store.selectedSpeechLanguageIdentifier) {
                    ForEach(store.speechLanguages) { language in
                        Text(language.name + (language.isInstalled ? " · Installed" : " · Download available"))
                            .tag(language.identifier)
                    }
                }
                .pickerStyle(.menu)

                if let language = store.selectedSpeechLanguage, language.isInstalled {
                    Label("On-device language ready", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.green)
                    Button {
                        store.startTranscriptionForSelectedClip()
                    } label: {
                        Label(store.isTranscribing ? "Transcribing…" : "Transcribe Selected Clip", systemImage: "waveform.and.mic")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.selectedClip == nil || store.isTranscribing || store.isInstallingSpeechLanguage || store.isBusy)
                    .help("Extract bounded audio chunks from the selected timeline clip and transcribe locally")
                } else if store.selectedSpeechLanguage != nil {
                    Button("Install On-device Language") {
                        store.installSelectedSpeechLanguage()
                    }
                    .buttonStyle(.bordered)
                    .disabled(store.isInstallingSpeechLanguage || store.isTranscribing || store.isBusy)
                    Text("macOS manages the language assets. Nothing downloads until you choose Install.")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(store.speechStatus)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if store.isInstallingSpeechLanguage {
                ProgressView(value: store.speechProgress)
                HStack {
                    Text(store.speechStatus)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Cancel") { store.cancelSpeechLanguageInstall() }
                        .buttonStyle(.borderless)
                        .font(.system(size: 10))
                }
            } else if store.isTranscribing {
                ProgressView(value: store.speechProgress)
                HStack {
                    Text(store.speechStatus)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Cancel") { store.cancelTranscription() }
                        .buttonStyle(.borderless)
                        .font(.system(size: 10))
                }
            } else if !store.speechLanguages.isEmpty {
                Text(store.speechStatus)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !store.transcriptDraft.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Review Transcript · \(store.transcriptDraft.count) cues")
                            .font(.system(size: 10, weight: .semibold))
                        Spacer()
                        Button("Discard") { store.discardTranscriptDraft() }
                            .buttonStyle(.borderless)
                            .font(.system(size: 9))
                    }
                    Text("Timed speech draft · review the wording before adding captions. Confidence scores are not supplied by this system model.")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(store.transcriptDraft) { cue in
                                HStack(alignment: .top, spacing: 5) {
                                    Text("\(formatTime(store.project.frameRate.time(forFrame: cue.startFrame).seconds))–\(formatTime(store.project.frameRate.time(forFrame: cue.endFrame).seconds))")
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 90, alignment: .leading)
                                    TextField("Recognized speech", text: Binding(
                                        get: { store.transcriptDraft.first(where: { $0.id == cue.id })?.text ?? "" },
                                        set: { store.updateTranscriptDraft(cue.id, text: $0) }
                                    ), axis: .vertical)
                                    .lineLimit(1...3)
                                    .textFieldStyle(.plain)
                                    if let confidence = cue.confidence {
                                        Text("\(Int((confidence * 100).rounded()))%")
                                            .font(.system(size: 8, design: .monospaced))
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                                .padding(.vertical, 3)
                                Divider()
                            }
                        }
                    }
                    .frame(maxHeight: 150)
                    Divider()
                    Text("Find specified filler words. Only individually timed, exact single-word spans are eligible; grouped phrases are skipped. Each cut removes time from every track.")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        TextField("um, uh, erm", text: $store.fillerWordTerms)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityLabel("Specified filler words")
                        Button("Find") { store.findSpecifiedFillerWords() }
                            .disabled(!store.canApplyTranscriptDraft || store.transcriptTimedSpans.isEmpty || !store.transcriptWordsMatchDraft)
                            .help("Find exact filler words only where on-device transcription returned an individual timed word")
                    }
                    Text(store.fillerWordStatus)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !store.fillerWordCutSuggestions.isEmpty {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 5) {
                                ForEach(store.fillerWordCutSuggestions) { suggestion in
                                    let start = store.project.frameRate.time(forFrame: suggestion.timelineStartFrame).seconds
                                    let end = store.project.frameRate.time(forFrame: suggestion.timelineEndFrame).seconds
                                    HStack(spacing: 5) {
                                        Text("“\(suggestion.match.word)” · \(formatTime(start))–\(formatTime(end))")
                                            .font(.system(size: 9, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                        Spacer(minLength: 2)
                                        Button("Review") { store.reviewFillerWord(suggestion) }
                                            .disabled(!store.canReviewFillerWord(suggestion))
                                        Button("Cut") { store.rippleCutFillerWord(suggestion) }
                                            .disabled(!store.canApplyFillerWordCut(suggestion))
                                            .help("Remove this timed word from all tracks as one undoable ripple edit")
                                    }
                                    Divider()
                                }
                            }
                        }
                        .frame(maxHeight: 110)
                    }
                    HStack(spacing: 5) {
                        Button("Replace Captions in Clip") {
                            store.applyTranscriptDraft(replacingOverlappingCaptions: true)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!store.canApplyTranscriptDraft)
                        .help("Replace existing captions that overlap this clip as one undoable edit")
                        Button("Add") {
                            store.applyTranscriptDraft(replacingOverlappingCaptions: false)
                        }
                        .buttonStyle(.bordered)
                        .disabled(!store.canApplyTranscriptDraft)
                        .help("Add the reviewed captions without removing existing ones")
                    }
                    Button("Save Draft as SRT", systemImage: "square.and.arrow.down") {
                        saveDraftAsSRT()
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 10))
                }
                .padding(7)
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 7))
            }
        }
        .task { await store.refreshSpeechLanguages() }
    }

    private func saveDraftAsSRT() {
        let panel = NSSavePanel()
        panel.title = "Save Transcript Draft"
        panel.nameFieldStringValue = "Transcript.srt"
        panel.allowedContentTypes = [UTType(filenameExtension: "srt") ?? .plainText]
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            store.saveTranscriptDraft(to: url)
        }
    }
}

private enum StylePalette {
    static let fontNames = ["Helvetica Neue", "Avenir Next", "Arial", "Georgia"]
    static let textColors = [
        StyleColorOption(name: "White", color: .white),
        StyleColorOption(name: "Warm Yellow", color: RGBAColor(red: 1, green: 0.82, blue: 0.3)),
        StyleColorOption(name: "Sky Blue", color: RGBAColor(red: 0.55, green: 0.82, blue: 1)),
        StyleColorOption(name: "Black", color: .black)
    ]
    static let backplateColors = [
        StyleColorOption(name: "Black", color: .black),
        StyleColorOption(name: "Navy", color: RGBAColor(red: 0.05, green: 0.12, blue: 0.25)),
        StyleColorOption(name: "Charcoal", color: RGBAColor(red: 0.16, green: 0.18, blue: 0.21)),
        StyleColorOption(name: "Burgundy", color: RGBAColor(red: 0.28, green: 0.07, blue: 0.13))
    ]
}

private struct StyleColorOption: Identifiable {
    let name: String
    let color: RGBAColor
    var id: String { name }
}

struct CreativeAssistantPanel: View {
    @Bindable var store: EditorStore
    @Bindable var session: CreativeAssistantSession
    let onClose: () -> Void

    private let provider = OllamaCreativePlanProvider()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI Assistant")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Local edit planning")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.borderless)
                .help("Close AI Assistant · ⌘⌥3")
                .accessibilityLabel("Close AI Assistant")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Divider()

            HStack(spacing: 6) {
                Label(store.selectedClip.map { clipName($0) } ?? "Select a timeline clip", systemImage: "film")
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(store.selectedClip == nil ? .secondary : .primary)
                Spacer(minLength: 2)
                Button {
                    Task { await refreshModels() }
                } label: {
                    if session.isRefreshing {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .buttonStyle(.borderless)
                .disabled(session.isRefreshing || session.isGenerating)
                .help("Refresh the installed Ollama models on this Mac")
                .accessibilityLabel("Refresh local Ollama models")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if session.messages.isEmpty {
                            assistantBubble("Describe a change to the selected clip. Framewise will show the exact proposed edits before anything is applied.")
                                .id("assistant-welcome")
                        }

                        ForEach(session.messages) { message in
                            if message.role == .user {
                                userBubble(message.text)
                                    .id(message.id)
                            } else {
                                assistantBubble(message.text)
                                    .id(message.id)
                                if session.planMessageID == message.id {
                                    planReview
                                        .padding(.leading, 26)
                                }
                            }
                        }

                        if session.isGenerating {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "sparkles")
                                    .foregroundStyle(Color.accentColor)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Preparing a reviewable plan")
                                        .font(.system(size: 11, weight: .medium))
                                    Text("The selected local model is working on this Mac.")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .id("assistant-working")
                        }
                    }
                    .padding(12)
                }
                .onChange(of: session.messages.count) { _, _ in
                    guard let lastMessage = session.messages.last else { return }
                    withAnimation(.easeOut(duration: 0.18)) {
                        proxy.scrollTo(lastMessage.id, anchor: .bottom)
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Picker("Local model", selection: $session.selectedModel) {
                    if session.models.isEmpty {
                        Text("No local model loaded").tag("")
                    }
                    ForEach(session.models) { model in
                        Text(modelLabel(model)).tag(model.name)
                    }
                }
                .labelsHidden()
                .disabled(session.models.isEmpty || session.isGenerating)
                .help("Choose an already installed Ollama model")

                HStack(alignment: .bottom, spacing: 8) {
                    TextField("Ask for a change to this clip…", text: $session.draft, axis: .vertical)
                        .lineLimit(2...5)
                        .textFieldStyle(.plain)
                        .disabled(store.selectedClip == nil || session.isGenerating)
                        .onSubmit(generatePlan)
                        .accessibilityLabel("Message the local AI assistant")
                        .accessibilityHint(inputHint)
                        .padding(.vertical, 7)
                        .padding(.leading, 9)

                    Button(action: generatePlan) {
                        if session.isGenerating {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.system(size: 23))
                                .foregroundStyle(canGenerate ? Color.accentColor : Color.secondary.opacity(0.58))
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(!canGenerate)
                    .help(inputHint)
                    .accessibilityLabel("Send message")
                    .padding(.trailing, 6)
                    .padding(.bottom, 5)
                }
                .background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.quaternary, lineWidth: 1))

                HStack(alignment: .top, spacing: 5) {
                    Image(systemName: "lock.shield")
                    Text(session.status)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .font(.system(size: 9))
                .foregroundStyle(statusTone)
            }
            .padding(10)
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.48))
        .onChange(of: store.selectedClipID) { _, _ in
            session.plan = nil
            session.planRequest = nil
            session.planMessageID = nil
        }
        .onChange(of: store.project.id) { _, _ in
            session.draft = ""
            session.messages.removeAll()
            session.plan = nil
            session.planRequest = nil
            session.planMessageID = nil
        }
    }

    private var canGenerate: Bool {
        store.selectedClip != nil
            && !session.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !session.selectedModel.isEmpty
            && !session.isGenerating
    }

    private var inputHint: String {
        if session.isGenerating { return "Wait for the current local plan to finish." }
        if store.selectedClip == nil { return "Select a timeline clip before asking for an edit." }
        if session.selectedModel.isEmpty { return "Refresh the installed Ollama models, then choose one." }
        if session.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Enter a request for the selected clip." }
        return "Create a local edit plan for the selected clip."
    }

    private func clipName(_ clip: TimelineClip) -> String {
        let name = store.project.mediaAssets.first(where: { $0.id == clip.assetID })?.name ?? "Selected clip"
        let track = store.project.tracks.first(where: { $0.id == clip.trackID })?.name ?? "Timeline"
        return "\(name) · \(track)"
    }

    private func userBubble(_ text: String) -> some View {
        HStack {
            Spacer(minLength: 28)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(9)
                .background(Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func assistantBubble(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "sparkles")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 18, height: 18)
                .background(Color.accentColor.opacity(0.12), in: Circle())
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 1)
            Spacer(minLength: 8)
        }
    }

    @ViewBuilder
    private var planReview: some View {
        if let reviewedPlan = session.plan {
            reviewCard(for: reviewedPlan)
        }
    }

    private func reviewCard(for reviewedPlan: CreativeEditPlan) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label("Review \(reviewedPlan.operations.count) proposed edits", systemImage: "checklist")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(reviewedPlan.summary)
                .font(.system(size: 10, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(reviewedPlan.operations.enumerated()), id: \.offset) { entry in
                Text("• \(operationDescription(entry.element))")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Apply Plan") { applyPlan() }
                    .buttonStyle(.borderedProminent)
                    .disabled(session.planRequest?.selectedClip.clipID != store.selectedClipID)
                    .help("Apply every validated action as one undoable change")
                Button("Discard") {
                    session.plan = nil
                    session.planRequest = nil
                    session.planMessageID = nil
                    session.status = "Plan discarded."
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(7)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 7))
    }

    @MainActor
    private func refreshModels() async {
        session.isRefreshing = true
        defer { session.isRefreshing = false }
        do {
            let found = try await provider.availableModels()
            session.models = found
            if !found.contains(where: { $0.name == session.selectedModel }) {
                session.selectedModel = found.first?.name ?? ""
            }
            session.status = found.isEmpty
                ? "Ollama is running locally, but no installed models were returned."
                : "\(found.count) local model\(found.count == 1 ? "" : "s") found. Nothing has been downloaded."
        } catch {
            session.models = []
            session.selectedModel = ""
            session.status = "Ollama is not reachable on this Mac: \(error.localizedDescription)"
        }
    }

    @MainActor
    private func generatePlan() {
        let prompt = session.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty,
              let request = store.creativePlanRequest(for: prompt),
              !session.selectedModel.isEmpty else { return }

        session.messages.append(CreativeAssistantMessage(role: .user, text: prompt))
        session.draft = ""
        session.isGenerating = true
        session.plan = nil
        session.planRequest = nil
        session.planMessageID = nil
        session.status = "Planning with \(session.selectedModel) on this Mac…"
        Task {
            defer { session.isGenerating = false }
            do {
                let generated = try await provider.generatePlan(for: request, model: session.selectedModel)
                guard !generated.operations.isEmpty else {
                    let response = "I couldn't map that request to a supported edit. Try asking for a specific color, audio, title, or fade adjustment on this clip."
                    session.messages.append(CreativeAssistantMessage(role: .assistant, text: response))
                    session.status = "No supported edit was proposed."
                    return
                }
                _ = try CreativeEditPlanCompiler.compile(
                    generated,
                    in: store.project,
                    permittedClipIDs: request.permittedClipIDs
                )
                session.plan = generated
                session.planRequest = request
                session.planMessageID = UUID()
                session.messages.append(CreativeAssistantMessage(
                    id: session.planMessageID!,
                    role: .assistant,
                    text: "I've prepared a bounded edit plan for the selected clip. Review each change below before applying it."
                ))
                session.status = "Validated against the current project. Review the actions before applying."
            } catch {
                session.messages.append(CreativeAssistantMessage(
                    role: .assistant,
                    text: "I couldn't prepare a usable plan: \(error.localizedDescription)"
                ))
                session.status = "Plan could not be used: \(error.localizedDescription)"
            }
        }
    }

    @MainActor
    private func applyPlan() {
        guard let plan = session.plan, let planRequest = session.planRequest else { return }
        do {
            try store.applyCreativePlan(plan, from: planRequest)
            self.session.plan = nil
            self.session.planRequest = nil
            self.session.planMessageID = nil
            session.messages.append(CreativeAssistantMessage(
                role: .assistant,
                text: "Applied as one undoable edit. You can review or undo it in the timeline."
            ))
            session.status = "Applied as one undoable edit."
        } catch {
            session.status = "Plan could not be applied: \(error.localizedDescription)"
        }
    }

    private func modelLabel(_ model: LocalAIModel) -> String {
        guard model.sizeBytes > 0 else { return model.name }
        return "\(model.name) · \(ByteCountFormatter.string(fromByteCount: model.sizeBytes, countStyle: .file))"
    }

    private func operationDescription(_ operation: CreativeEditOperation) -> String {
        switch operation.action {
        case "setColor":
            return "Color: \(String(format: "%+.1f", operation.exposureEV ?? 0)) EV, contrast \(String(format: "%.1f", operation.contrast ?? 1)), saturation \(String(format: "%.1f", operation.saturation ?? 1))"
        case "setAudioGain":
            return "Linked audio gain \(String(format: "%+.1f", operation.gainDB ?? 0)) dB"
        case "setVideoFade", "setAudioFade":
            return "\(operation.action == "setVideoFade" ? "Picture" : "Audio") fade \(operation.edge ?? "in") · \(formatTime(operation.durationSeconds ?? 0))"
        case "addTitle":
            return "Title at \(formatTime(operation.startSeconds ?? 0)): \(operation.text ?? "")"
        default:
            return "Unsupported action"
        }
    }

    private var statusTone: Color {
        session.status.lowercased().contains("could not")
            || session.status.lowercased().contains("not reachable")
            || session.status.lowercased().contains("failed")
            ? .orange
            : Color.secondary
    }
}

private struct ColorPaletteRow: View {
    let label: String
    let options: [StyleColorOption]
    let selection: RGBAColor
    let onSelect: (RGBAColor) -> Void

    var body: some View {
        HStack(spacing: 7) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Spacer(minLength: 2)
            ForEach(options) { option in
                let selected = option.color.red == selection.red
                    && option.color.green == selection.green
                    && option.color.blue == selection.blue
                Button { onSelect(option.color) } label: {
                    Circle()
                        .fill(previewColor(option.color))
                        .frame(width: 16, height: 16)
                        .overlay(Circle().stroke(selected ? .white : .white.opacity(0.3), lineWidth: selected ? 2 : 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(option.name) \(label.lowercased()) color")
                .help("\(option.name) \(label.lowercased()) color")
            }
        }
    }
}
