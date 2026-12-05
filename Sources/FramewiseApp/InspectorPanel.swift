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
    enum Mode: String, CaseIterable, Identifiable {
        case ask
        case edit
        var id: String { rawValue }
        var label: String { self == .ask ? "Ask" : "Edit" }
    }

    enum Scope: String, CaseIterable, Identifiable {
        case project
        case clip
        var id: String { rawValue }
        var label: String { self == .project ? "Project" : "Clip" }
    }

    var mode = Mode.ask
    var scope = Scope.project
    var draft = ""
    var mentorMessages: [CreativeAssistantMessage] = []
    var streamingAnswer = ""
    var streamingAnswerID = UUID()
    var messages: [CreativeAssistantMessage] = []
    var models: [LocalAIModel] = []
    var selectedModel = ""
    var selectedVisionModel = ""
    var hasRefreshedModels = false
    var isRefreshing = false
    var isGenerating = false
    var plan: CreativeEditPlan?
    var planRequest: CreativePlanRequest?
    var planMessageID: UUID?
    var projectPlan: ProjectEditorialPlan?
    var projectPlanRequest: ProjectEditorialRequest?
    var projectPlanMessageID: UUID?
    var projectPlanPreparedSource: ProjectDocument?
    var projectPlanOriginalSnapshotToken: String?
    var preparationProgress = 0.0
    @ObservationIgnored var projectGenerationTask: Task<Void, Never>?
    @ObservationIgnored var projectGenerationID: UUID?
    @ObservationIgnored var mentorTask: Task<Void, Never>?
    @ObservationIgnored var mentorGenerationID: UUID?
    var status = "Check this Mac for available local AI."
}

struct CreativeAssistantMessage: Identifiable, Equatable {
    enum Role: Equatable { case user, assistant }
    var id = UUID()
    var role: Role
    var text: String
}

struct InspectorPanel: View {
    @Bindable var store: EditorStore
    var initialSection: String? = nil
    @State private var titleDraft = ""
    @State private var markerDraft = ""
    @State private var normalizationTargetLUFS = -16.0
    @AppStorage("Framewise.Inspector.showQuietPauseReview") private var showsQuietPauseReview = false
    @AppStorage("Framewise.Workspace.inspectorSection") private var inspectorSectionRawValue = InspectorTab.clip.rawValue

    private var inspectorSection: InspectorTab {
        InspectorTab(rawValue: inspectorSectionRawValue) ?? .clip
    }

    private var inspectedItemName: String {
        if let clip = store.selectedClip {
            return store.project.mediaAssets.first(where: { $0.id == clip.assetID })?.name ?? "Timeline clip"
        }
        if let title = store.selectedTitle { return title.text.isEmpty ? "Title" : title.text }
        if let caption = store.selectedCaption { return caption.text }
        if let asset = store.selectedAsset { return asset.name }
        return "Project settings"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Inspector")
                        .font(.system(size: 13, weight: .semibold))
                    Text(inspectedItemName)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .padding(.top, 10)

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
        .background(FramewiseStudioPalette.panel)
        .onChange(of: store.selectedTitleID) { _, _ in
            titleDraft = store.selectedTitle?.text ?? ""
            if store.selectedTitleID != nil { inspectorSectionRawValue = InspectorTab.text.rawValue }
        }
        .onChange(of: store.selectedCaptionID) { _, selectedID in
            if selectedID != nil { inspectorSectionRawValue = InspectorTab.text.rawValue }
        }
        .onChange(of: store.selectedAssetID) { _, selectedID in
            if selectedID != nil, store.selectedClipID == nil {
                inspectorSectionRawValue = InspectorTab.clip.rawValue
            }
        }
        .onChange(of: store.selectedTimelineMarkerID) { _, _ in
            markerDraft = store.selectedTimelineMarker?.name ?? ""
        }
        .onAppear {
            titleDraft = store.selectedTitle?.text ?? ""
            markerDraft = store.selectedTimelineMarker?.name ?? ""
            if let initialSection, InspectorTab(rawValue: initialSection) != nil {
                inspectorSectionRawValue = initialSection
            } else if store.selectedTitleID != nil || store.selectedCaptionID != nil {
                inspectorSectionRawValue = InspectorTab.text.rawValue
            } else if store.selectedAssetID != nil, store.selectedClipID == nil {
                inspectorSectionRawValue = InspectorTab.clip.rawValue
            }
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
                section("Transform") {
                    InspectorSlider(
                        title: "Scale",
                        value: $store.selectedScaleSliderValue,
                        range: log2(0.1)...log2(10),
                        valueLabel: String(format: "%.0f%%", pow(2, store.selectedScaleSliderValue) * 100),
                        accessibilityHint: "Scales the selected video clip from 10% to 1,000%.",
                        onEditingChanged: { isEditing in
                            if isEditing { store.beginSelectedVideoAdjustmentEditing() }
                            else { store.endSelectedVideoAdjustmentEditing() }
                        }
                    )
                    InspectorSlider(
                        title: "Horizontal position",
                        value: $store.selectedPositionXPercent,
                        range: -200...200,
                        valueLabel: String(format: "%+.0f%%", store.selectedPositionXPercent),
                        accessibilityHint: "Moves the selected video clip left or right.",
                        onEditingChanged: { isEditing in
                            if isEditing { store.beginSelectedVideoAdjustmentEditing() }
                            else { store.endSelectedVideoAdjustmentEditing() }
                        }
                    )
                    InspectorSlider(
                        title: "Vertical position",
                        value: $store.selectedPositionYPercent,
                        range: -200...200,
                        valueLabel: String(format: "%+.0f%%", store.selectedPositionYPercent),
                        accessibilityHint: "Moves the selected video clip up or down.",
                        onEditingChanged: { isEditing in
                            if isEditing { store.beginSelectedVideoAdjustmentEditing() }
                            else { store.endSelectedVideoAdjustmentEditing() }
                        }
                    )
                    InspectorSlider(
                        title: "Opacity",
                        value: $store.selectedOpacityPercent,
                        range: 0...100,
                        valueLabel: String(format: "%.0f%%", store.selectedOpacityPercent),
                        accessibilityHint: "Sets the selected video clip's opacity.",
                        onEditingChanged: { isEditing in
                            if isEditing { store.beginSelectedVideoAdjustmentEditing() }
                            else { store.endSelectedVideoAdjustmentEditing() }
                        }
                    )
                    InspectorSlider(
                        title: "Crop evenly",
                        value: $store.selectedCropPercent,
                        range: 0...45,
                        valueLabel: String(format: "%.0f%%", store.selectedCropPercent),
                        accessibilityHint: "Crops the same amount from each edge of the selected video clip.",
                        onEditingChanged: { isEditing in
                            if isEditing { store.beginSelectedVideoAdjustmentEditing() }
                            else { store.endSelectedVideoAdjustmentEditing() }
                        }
                    )
                    HStack {
                        Button("Center Position") { store.centerSelectedVideo() }
                            .help("Return the selected clip to the center of the frame")
                        Spacer(minLength: 4)
                        Button("Reset Crop") { store.resetSelectedCrop() }
                            .disabled(store.selectedCropPercent == 0)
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
                .onDisappear { store.endSelectedVideoAdjustmentEditing() }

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
                Button("Reset Color") { store.resetSelectedColorAdjustment() }
                    .disabled(clip.colorAdjustment == nil)
            }
            .onDisappear { store.endSelectedColorAdjustmentEditing() }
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
                    InspectorSlider(
                        title: "Clip volume",
                        value: $store.selectedAudioGainDB,
                        range: -60...12,
                        valueLabel: gain <= 0 ? "−∞ dB" : String(format: "%+.1f dB", 20 * log10(gain)),
                        accessibilityHint: "Adjusts the selected audio clip and its linked audio.",
                        onEditingChanged: { isEditing in
                            if isEditing { store.beginSelectedAudioGainEditing() }
                            else { store.endSelectedAudioGainEditing() }
                        }
                    )
                    if let measured = audioClip?.integratedLoudnessLUFS {
                        Text(String(format: "Source loudness %.1f LUFS", measured))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                        if let normalizationGain = audioClip?.audioNormalizationGainDB {
                            Text(String(format: "Normalization gain %+.1f dB · target %.1f LUFS", normalizationGain, audioClip?.normalizationTargetLUFS ?? normalizationTargetLUFS))
                                .font(.system(size: 10, design: .monospaced))
                        }
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Loudness target")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                        Picker("Loudness target", selection: $normalizationTargetLUFS) {
                            Text("−23 LUFS").tag(-23.0)
                            Text("−16 LUFS").tag(-16.0)
                            Text("−14 LUFS").tag(-14.0)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .help("Select the integrated loudness target for this clip")
                    }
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
                .onDisappear { store.endSelectedAudioGainEditing() }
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
                InspectorSlider(
                    title: "Title size",
                    value: $store.selectedTitleFontScale,
                    range: 0.025...0.2,
                    valueLabel: String(format: "%.1f%% frame", title.fontScale * 100),
                    accessibilityHint: "Sets the title size relative to the frame.",
                    onEditingChanged: { isEditing in
                        if isEditing { store.beginSelectedTitleStyleEditing() }
                        else { store.endSelectedTitleStyleEditing() }
                    }
                )
                InspectorSlider(
                    title: "Vertical position",
                    value: $store.selectedTitleVerticalPositionPercent,
                    range: 10...90,
                    valueLabel: String(format: "%.0f%%", title.verticalPositionFraction * 100),
                    accessibilityHint: "Moves the title vertically within the frame.",
                    onEditingChanged: { isEditing in
                        if isEditing { store.beginSelectedTitleStyleEditing() }
                        else { store.endSelectedTitleStyleEditing() }
                    }
                )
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
            .onDisappear { store.endSelectedTitleStyleEditing() }
        } else if !store.project.captions.isEmpty {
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
                InspectorSlider(
                    title: "Caption size",
                    value: $store.selectedCaptionFontScale,
                    range: 0.02...0.12,
                    valueLabel: String(format: "%.1f%% frame", captionStyle.fontScale * 100),
                    accessibilityHint: "Sets caption text size relative to the frame.",
                    onEditingChanged: { isEditing in
                        if isEditing { store.beginCaptionStyleEditing() }
                        else { store.endCaptionStyleEditing() }
                    }
                )
                InspectorSlider(
                    title: "Bottom margin",
                    value: $store.selectedCaptionBottomMarginPercent,
                    range: 2...20,
                    valueLabel: String(format: "%.1f%%", captionStyle.bottomMarginFraction * 100),
                    accessibilityHint: "Sets the caption's distance from the bottom of the picture.",
                    onEditingChanged: { isEditing in
                        if isEditing { store.beginCaptionStyleEditing() }
                        else { store.endCaptionStyleEditing() }
                    }
                )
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
            .onDisappear { store.endCaptionStyleEditing() }
        } else {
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

        if store.selectedClip != nil {
            SpeechTranscriptionPanel(store: store)
        }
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
        panel.beginFramewiseSheet { response in
            if response == .OK, let url = panel.url {
                Task { await store.relinkMedia(asset, to: url) }
            }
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
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                    .frame(width: 56, alignment: .leading)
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
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.85)
                                        .frame(width: 116, alignment: .leading)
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
        panel.beginFramewiseSheet { response in
            if response == .OK, let url = panel.url {
                store.saveTranscriptDraft(to: url)
            }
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
    let workspacePage: EditorWorkspacePage
    let onClose: () -> Void

    private let provider = OllamaCreativePlanProvider()
    @AppStorage("Framewise.AI.qualityPreset") private var qualityPresetRawValue = EditorialQualityPreset.balanced.rawValue
    @AppStorage("Framewise.AI.contextWindow") private var contextWindowPreference = 0
    @AppStorage("Framewise.AI.inferenceTokenBudget") private var inferenceTokenBudgetPreference = 0
    @AppStorage("Framewise.AI.selectedModel") private var savedModel = ""
    @AppStorage("Framewise.AI.selectedVisionModel") private var savedVisionModel = ""
    @AppStorage("Framewise.AI.mentorResponseStyle") private var mentorResponseStyleRawValue = EditingMentorResponseStyle.guided.rawValue
    @AppStorage("Framewise.AI.deepEditorialReasoning") private var deepEditorialReasoningEnabled = false
    @AppStorage("Framewise.Workspace.assistantSettingsExpanded") private var showsAssistantSettings = false
    @State private var modelSupportsThinking = false
    @State private var pendingProjectPrompt: String?
    @State private var confirmsSpeechLanguageDownload = false
    @State private var isCheckingSpeechLanguage = false
    @State private var isPreparingSpeechLanguage = false
    @State private var speechLanguageProgress = 0.0
    @State private var speechLanguageCheckTask: Task<Void, Never>?
    @State private var speechLanguageSetupTask: Task<Void, Never>?
    @State private var showsLocalAISetup = false

    private var qualityPreset: EditorialQualityPreset {
        EditorialQualityPreset(rawValue: qualityPresetRawValue) ?? .balanced
    }

    private var displayedMessages: [CreativeAssistantMessage] {
        guard session.mode == .ask else { return session.messages }
        if session.isGenerating, !session.streamingAnswer.isEmpty {
            return session.mentorMessages + [CreativeAssistantMessage(
                id: session.streamingAnswerID,
                role: .assistant,
                text: session.streamingAnswer
            )]
        }
        return session.mentorMessages
    }

    private var canCancelCurrentRequest: Bool {
        session.isGenerating && (session.mode == .ask || session.scope == .project)
    }

    private var currentContextAvailable: Bool {
        if session.mode == .ask { return true }
        guard store.entitlement.allows(.naturalLanguageTimelineEdits) else { return false }
        if session.scope == .project {
            return store.entitlement.allows(.autonomousRoughCuts) && hasScopeContext
        }
        return hasScopeContext
    }

    private var assistantSendButton: some View {
        Button(action: sendOrCancel) {
            Group {
                if isCheckingSpeechLanguage || isPreparingSpeechLanguage {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.secondary)
                } else if canCancelCurrentRequest {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.secondary)
                } else if session.isGenerating {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 23))
                        .foregroundStyle(canGenerate ? Color.accentColor : Color.secondary.opacity(0.58))
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(isCheckingSpeechLanguage || isPreparingSpeechLanguage
            ? false
            : session.isGenerating ? !canCancelCurrentRequest : !canGenerate)
        .help(isCheckingSpeechLanguage || isPreparingSpeechLanguage
            ? "Cancel local speech setup"
            : canCancelCurrentRequest ? "Cancel this local request" : inputHint)
        .accessibilityLabel(isCheckingSpeechLanguage || isPreparingSpeechLanguage
            ? "Cancel speech setup"
            : canCancelCurrentRequest ? "Cancel local request" : "Send message")
        .padding(.trailing, 6)
        .padding(.bottom, 5)
    }

    private var assistantStatusLine: some View {
        HStack(alignment: .top, spacing: 5) {
            Image(systemName: "lock.shield")
            Text(session.status)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if session.selectedModel.isEmpty {
                Button(session.models.isEmpty ? "Set Up…" : "Choose Model") {
                    if session.models.isEmpty {
                        showsLocalAISetup = true
                    } else {
                        showsAssistantSettings = true
                    }
                }
                    .buttonStyle(.borderless)
                    .help(session.models.isEmpty
                        ? "Set up local AI, or keep editing manually"
                        : "Choose one of the local models already installed on this Mac")
            }
            if session.isGenerating && session.mode == .edit && session.scope == .project {
                ProgressView(value: session.preparationProgress)
                    .frame(width: 44)
                    .accessibilityLabel("Project preparation progress")
            }
        }
        .font(.system(size: 9))
        .foregroundStyle(statusTone)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Editing Mentor")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Local guidance · \(workspacePage.title) · you stay in control")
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
                .help("Close Editing Mentor · ⌘⌥3")
                .accessibilityLabel("Close Editing Mentor")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Divider()

            HStack(spacing: 7) {
                if store.entitlement.allows(.naturalLanguageTimelineEdits) {
                    Picker("Mentor mode", selection: $session.mode) {
                        ForEach(CreativeAssistantSession.Mode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 126)
                    .disabled(session.isGenerating)
                    .accessibilityLabel("Mentor mode")
                    .help("Ask for read-only guidance or switch to Edit to prepare a reviewable change")
                } else {
                    HStack(spacing: 0) {
                        Button("Ask") { session.mode = .ask }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(session.isGenerating)
                        Button {
                            session.status = "Natural-language edits are available with Framewise Pro. Your manual editing tools remain available."
                        } label: {
                            Label("Edit · Pro", systemImage: "lock.fill")
                                .font(.system(size: 10, weight: .medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(true)
                        .help("Natural-language timeline edits require Pro")
                        .accessibilityLabel("Edit, available with Framewise Pro")
                    }
                    .disabled(session.isGenerating)
                }

                if store.entitlement.allows(.projectAwareMentor) {
                    Menu {
                        ForEach(CreativeAssistantSession.Scope.allCases) { scope in
                            Button {
                                session.scope = scope
                            } label: {
                                if session.scope == scope {
                                    Label(scope.label, systemImage: "checkmark")
                                } else {
                                    Text(scope.label)
                                }
                            }
                        }
                    } label: {
                        Label(session.scope == .project ? "Project" : "Clip", systemImage: session.scope == .project ? "film.stack" : "film")
                            .lineLimit(1)
                            .font(.system(size: 10, weight: .medium))
                    }
                    .menuStyle(.borderlessButton)
                    .disabled(session.isGenerating)
                    .help("Choose whether the Mentor uses the whole project or the selected clip")
                    .accessibilityLabel("Context: \(session.scope.label)")
                } else {
                    Label("General", systemImage: "sparkles")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("General guidance without project context")
                }

                Spacer(minLength: 0)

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
                .help("Check for available local AI on this Mac")
                .accessibilityLabel("Refresh available local AI")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.025))

            contextEvidenceCard
                .padding(.horizontal, 10)
                .padding(.vertical, 7)

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if displayedMessages.isEmpty {
                            mentorWelcome
                                .id("assistant-welcome")
                            if session.mode == .ask {
                                mentorSuggestions
                            }
                        }

                        ForEach(displayedMessages) { message in
                            if message.role == .user {
                                userBubble(message.text)
                                    .id(message.id)
                            } else {
                                assistantBubble(message.text)
                                    .id(message.id)
                                if session.mode == .edit && session.planMessageID == message.id {
                                    planReview
                                        .padding(.leading, 26)
                                }
                                if session.mode == .edit && session.projectPlanMessageID == message.id {
                                    projectPlanReview
                                        .padding(.leading, 26)
                                }
                            }
                        }

                        if session.isGenerating {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "sparkles")
                                    .foregroundStyle(Color.accentColor)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(session.mode == .ask ? "Thinking through your edit" : "Preparing a reviewable edit")
                                        .font(.system(size: 11, weight: .medium))
                                    Text(session.mode == .ask
                                        ? "The timeline stays unchanged while I answer."
                                        : "The selected local model is working on this Mac.")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .id("assistant-working")
                        }
                    }
                    .padding(12)
                }
                .onChange(of: displayedMessages.count) { _, _ in
                    guard let lastMessage = displayedMessages.last else { return }
                    withAnimation(.easeOut(duration: 0.18)) {
                        proxy.scrollTo(lastMessage.id, anchor: .bottom)
                    }
                }
                .onChange(of: session.streamingAnswer) { _, answer in
                    guard !answer.isEmpty else { return }
                    proxy.scrollTo(session.streamingAnswerID, anchor: .bottom)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                DisclosureGroup(isExpanded: $showsAssistantSettings) {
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
                        .help("Choose an AI model already available on this Mac")
                        .onChange(of: session.selectedModel) { _, model in
                            Task { await refreshModelCapabilities(for: model) }
                        }

                        if session.selectedModel.isEmpty {
                            Label {
                                Text(session.models.isEmpty
                                    ? "Local AI is optional. You can keep editing manually."
                                    : "Choose an installed model to get local edit suggestions, or keep editing manually.")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            icon: { Image(systemName: "info.circle") }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("EXPLANATION STYLE")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(.tertiary)
                            Picker("Explanation style", selection: $mentorResponseStyleRawValue) {
                                ForEach(EditingMentorResponseStyle.allCases) { style in
                                    Text(style.title).tag(style.rawValue)
                                }
                            }
                            .pickerStyle(.segmented)
                            .disabled(session.isGenerating)
                            .help("Choose plain-language coaching or concise editor shorthand for Mentor answers")
                        }

                        if session.mode == .edit || (session.mode == .ask && store.entitlement.allows(.projectAwareMentor)) {
                            Picker(session.mode == .ask ? "Ask visual model" : "Visual review", selection: $session.selectedVisionModel) {
                                Text(session.mode == .ask ? "Use selected model if vision-capable" : "Apple Vision only").tag("")
                                ForEach(LocalAIModelMemoryPolicy.visionModelsAvailableOnThisMac(
                                    from: session.models,
                                    hardware: .current,
                                    contextTokens: 4_096
                                )) { model in
                                    Text(modelLabel(model)).tag(model.name)
                                }
                            }
                            .disabled(session.isGenerating)
                            .help(session.mode == .ask
                                ? "Inspect up to three frames from the selected clip. Choose an installed vision model for separate local analysis, or let a vision-capable chat model inspect the frames directly. No models are downloaded."
                                : "Optional three-frame analysis with an already installed local vision model. This never downloads a model.")

                            HStack(spacing: 8) {
                                Picker("Edit quality", selection: $qualityPresetRawValue) {
                                    ForEach(EditorialQualityPreset.allCases) { preset in
                                        Text(preset.title).tag(preset.rawValue)
                                    }
                                }
                                .disabled(session.isGenerating)
                                .help("Maximum Quality adds a read-only editorial review when this Mac and model can support it.")
                                Spacer(minLength: 0)
                                Text("\(LocalAIHardwareProfile.current.physicalMemoryLabel) memory")
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .help("Framewise adapts model recommendations and context size to this Mac.")
                            }

                            DisclosureGroup("Advanced performance settings") {
                                Picker("Context window", selection: $contextWindowPreference) {
                                    Text("Automatic").tag(0)
                                    Text("8K").tag(8_192)
                                    Text("16K").tag(16_384)
                                    Text("32K").tag(32_768)
                                    Text("64K").tag(65_536)
                                    Text("128K").tag(131_072)
                                }
                                .disabled(session.isGenerating)
                                Picker("Generation budget", selection: $inferenceTokenBudgetPreference) {
                                    Text("Preset default").tag(0)
                                    Text("1K tokens").tag(1_024)
                                    Text("2K tokens").tag(2_048)
                                    Text("4K tokens").tag(4_096)
                                    Text("8K tokens").tag(8_192)
                                    Text("16K tokens").tag(16_384)
                                }
                                .disabled(session.isGenerating)
                                Toggle("Deeper editorial reasoning", isOn: $deepEditorialReasoningEnabled)
                                    .disabled(session.isGenerating || !modelSupportsThinking)
                                    .help(modelSupportsThinking
                                        ? "Ask this local model to reason more deeply about the story; generation may take longer."
                                        : "Choose an installed reasoning-capable local model to enable this option.")
                                Text("Automatic settings respect detected memory and the selected model's context limit.")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .font(.system(size: 10, weight: .medium))
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(session.mode == .ask ? "AI model" : "Edit settings")
                            .fontWeight(.medium)
                        Spacer(minLength: 4)
                        Text(session.selectedModel.isEmpty
                            ? "Optional · on this Mac"
                            : session.mode == .ask ? session.selectedModel : "\(session.selectedModel) · \(qualityPreset.title)")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .contentShape(Rectangle())
                }
                .font(.system(size: 10))
                .help(session.mode == .ask
                    ? "Choose the local model used for private, read-only editing advice"
                    : "Choose the local model and review depth for editing suggestions")

                HStack(alignment: .bottom, spacing: 8) {
                    TextField(inputPlaceholder, text: $session.draft, axis: .vertical)
                        .lineLimit(2...5)
                        .textFieldStyle(.plain)
                        .disabled(!currentContextAvailable || session.isGenerating || isCheckingSpeechLanguage || isPreparingSpeechLanguage)
                        .onSubmit(sendCurrentMessage)
                        .accessibilityLabel(session.mode == .ask ? "Ask the editing mentor" : "Describe an edit")
                        .accessibilityHint(inputHint)
                        .padding(.vertical, 7)
                        .padding(.leading, 9)

                    assistantSendButton
                }
                .background {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(Color(nsColor: .controlBackgroundColor).opacity(0.68))
                }
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.quaternary, lineWidth: 1))

                assistantStatusLine
                if isPreparingSpeechLanguage {
                    ProgressView(value: speechLanguageProgress)
                        .accessibilityLabel("Preparing on-device speech support")
                }
            }
            .padding(10)
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.48))
        .task {
            if !session.hasRefreshedModels { await refreshModels() }
        }
        .sheet(isPresented: $showsLocalAISetup) {
            LocalAISetupSheet { model in
                guard let model else { return }
                session.selectedModel = model
                Task { await refreshModels() }
            }
        }
        .onChange(of: session.selectedModel) { _, value in savedModel = value }
        .onChange(of: session.selectedVisionModel) { _, value in savedVisionModel = value }
        .confirmationDialog(
            "Prepare On-device Speech Support?",
            isPresented: $confirmsSpeechLanguageDownload,
            titleVisibility: .visible
        ) {
            if let language = store.selectedSpeechLanguage {
                Button("Download \(language.name) and Continue") {
                    installSpeechLanguageAndContinue(language.identifier)
                }
            }
            Button("Cancel", role: .cancel) {
                pendingProjectPrompt = nil
                session.status = "Your brief is still here. Add captions or prepare a speech language, then send it again."
            }
        } message: {
            Text("Framewise needs macOS's on-device speech support to understand dialogue in these clips. It will use the selected language, keep the footage on this Mac, and continue your brief after the language is ready.")
        }
        .onChange(of: store.selectedClipID) { _, _ in
            session.plan = nil
            session.planRequest = nil
            session.planMessageID = nil
        }
        .onChange(of: store.project.id) { _, _ in
            speechLanguageCheckTask?.cancel()
            speechLanguageSetupTask?.cancel()
            speechLanguageCheckTask = nil
            speechLanguageSetupTask = nil
            isCheckingSpeechLanguage = false
            isPreparingSpeechLanguage = false
            pendingProjectPrompt = nil
            if session.projectGenerationTask != nil {
                session.projectGenerationTask?.cancel()
                session.projectGenerationTask = nil
                session.projectGenerationID = nil
                session.isGenerating = false
            }
            if session.mentorTask != nil {
                session.mentorTask?.cancel()
                session.mentorTask = nil
                session.mentorGenerationID = nil
                session.isGenerating = false
            }
            session.draft = ""
            session.mentorMessages.removeAll()
            session.messages.removeAll()
            session.plan = nil
            session.planRequest = nil
            session.planMessageID = nil
            session.projectPlan = nil
            session.projectPlanRequest = nil
            session.projectPlanMessageID = nil
            session.projectPlanPreparedSource = nil
            session.projectPlanOriginalSnapshotToken = nil
        }
    }

    @ViewBuilder
    private var contextEvidenceCard: some View {
        if session.mode == .ask && !store.entitlement.allows(.projectAwareMentor) {
            Label("General guidance · no project details sent", systemImage: "lock.shield")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 6))
        } else if session.scope == .clip, let clip = store.selectedClip,
           let asset = store.project.mediaAssets.first(where: { $0.id == clip.assetID }) {
            HStack(spacing: 8) {
                TimelineFilmstrip(
                    asset: asset,
                    sourceIn: clip.sourceIn.seconds,
                    duration: Double(clip.durationFrames) / store.project.frameRate.framesPerSecond,
                    width: 78
                )
                .frame(width: 78, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 4))

                VStack(alignment: .leading, spacing: 3) {
                    Text(asset.name)
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                    let track = store.project.tracks.first(where: { $0.id == clip.trackID })?.name ?? "Timeline"
                    let start = store.project.frameRate.time(forFrame: clip.timelineStartFrame).seconds
                    let end = store.project.frameRate.time(forFrame: clip.timelineEndFrame).seconds
                    Text("\(track) · range \(formatTime(start))–\(formatTime(end))")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text("Mentor focus · \(formatTime(store.project.frameRate.time(forFrame: store.playheadFrame).seconds))")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 2)
                Button("Go") { store.selectClip(clip) }
                    .controlSize(.small)
                    .help("Select this clip and move the playhead to its start")
                    .accessibilityLabel("Go to selected clip")
            }
            .padding(7)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 6))
            .accessibilityElement(children: .contain)
        } else if session.scope == .clip {
            Label("Select a timeline clip to show its footage and range here.", systemImage: "cursorarrow.click")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 6))
        } else {
            let project = store.project
            let videoCount = project.mediaAssets.filter { $0.width > 0 && $0.height > 0 }.count
            let duration = Double(project.durationFrames) / project.frameRate.framesPerSecond
            HStack(spacing: 8) {
                if let asset = projectContextVideoAsset {
                    ZStack {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(Color.black.opacity(0.36))
                        Image(systemName: "film")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white.opacity(0.62))
                        TimelineFilmstrip(
                            asset: asset,
                            sourceIn: 0,
                            duration: asset.duration.seconds,
                            width: 78
                        )
                    }
                    .frame(width: 78, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .help("Project footage preview: \(asset.name)")
                } else {
                    Image(systemName: "film.stack")
                        .font(.system(size: 15))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 34, height: 34)
                        .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 5))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(project.name)
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                    Text("\(project.mediaAssets.count) sources · \(videoCount) video")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Text("\(project.captions.count) transcript cues · \(formatTime(duration))")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 2)
            }
            .padding(7)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 6))
            .accessibilityElement(children: .combine)
        }
    }

    private var hasScopeContext: Bool {
        if session.scope == .project {
            return !store.project.mediaAssets.isEmpty
        }
        return store.selectedClip != nil
    }

    private var projectContextVideoAsset: MediaAsset? {
        if let selectedAsset = store.selectedAsset,
           selectedAsset.width > 0, selectedAsset.height > 0 {
            return selectedAsset
        }
        return store.project.mediaAssets.first { $0.width > 0 && $0.height > 0 }
    }

    private var emptyStateMessage: String {
        if session.mode == .ask {
            guard store.entitlement.allows(.projectAwareMentor) else {
                return "Ask about editing techniques, pacing or tools. I’ll answer generally without using this project’s footage, transcript or timeline."
            }
            return session.scope == .project
                ? "Ask about your edit, pacing, tools, or what to improve next. I’ll use the current project as context and won’t change the timeline."
                : "Ask about the selected clip or a practical editing technique. I’ll give you advice only; your timeline stays as it is."
        }
        return session.scope == .project
            ? "Describe a video you want to shape. Framewise will prepare an editable proposal for you to review before it reaches the timeline."
            : "Describe a change to the selected clip. Review the proposed settings before applying them."
    }

    private var mentorSuggestions: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("START WITH")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.tertiary)
            switch workspacePage {
            case .media:
                mentorSuggestion("What should I check before using this footage?", symbol: "film")
                mentorSuggestion("How should I organize clips before editing?", symbol: "square.grid.2x2")
                mentorSuggestion("What can you tell from these saved media notes?", symbol: "text.magnifyingglass")
            case .cut:
                mentorSuggestion("Does this first assembly flow?", symbol: "arrow.left.and.right")
                mentorSuggestion("What should I tighten next?", symbol: "scissors")
                mentorSuggestion("Where might the story need more context?", symbol: "text.bubble")
            case .edit:
                mentorSuggestion("Does this cut flow?", symbol: "arrow.left.and.right")
                mentorSuggestion("What should I improve next?", symbol: "sparkles")
                mentorSuggestion("How can I make this moment clearer?", symbol: "lightbulb")
            case .color:
                mentorSuggestion("What do this clip’s color settings do?", symbol: "slider.horizontal.3")
                mentorSuggestion("How do Lift, Gamma and Gain differ?", symbol: "circle.lefthalf.filled")
                mentorSuggestion("What should I check before changing exposure?", symbol: "waveform.path")
            case .audio:
                mentorSuggestion("What do these mixer settings mean?", symbol: "slider.vertical.3")
                mentorSuggestion("How can I make interview levels more consistent?", symbol: "waveform")
                mentorSuggestion("How should I interpret the playback meters?", symbol: "meter")
            case .deliver:
                mentorSuggestion("What should I check before exporting?", symbol: "checklist")
                mentorSuggestion("How can I avoid clipped audio in the final video?", symbol: "waveform")
                mentorSuggestion("What should I review in the finished cut?", symbol: "eye")
            }
        }
        .padding(.leading, 29)
    }

    private var mentorWelcome: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Image(systemName: session.mode == .ask ? "bubble.left.and.bubble.right.fill" : "wand.and.stars")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 26, height: 26)
                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.mode == .ask ? "Start a conversation" : "Shape an edit")
                        .font(.system(size: 12, weight: .semibold))
                    Text(session.mode == .ask ? "ADVICE ONLY" : "REVIEW BEFORE APPLYING")
                        .font(.system(size: 8, weight: .semibold))
                        .tracking(0.55)
                        .foregroundStyle(.secondary)
                }
            }

            Text(emptyStateMessage)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary.opacity(0.55), lineWidth: 1))
    }

    private func mentorSuggestion(_ text: String, symbol: String) -> some View {
        Button {
            session.draft = text
        } label: {
            Label(text, systemImage: symbol)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Add this question to the message field")
    }

    private var inputPlaceholder: String {
        if session.mode == .ask {
            guard store.entitlement.allows(.projectAwareMentor) else { return "Ask a general editing question…" }
            return session.scope == .project ? "Ask about this edit…" : "Ask about this clip…"
        }
        return session.scope == .project ? "What should we make from these clips?" : "Ask for a change to this clip…"
    }

    private var canGenerate: Bool {
        let modeAllowed = session.mode == .ask
            ? store.entitlement.allows(.generalMentor)
            : store.entitlement.allows(.naturalLanguageTimelineEdits)
        return currentContextAvailable
            && modeAllowed
            && !session.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !session.selectedModel.isEmpty
            && !session.isGenerating
            && !isCheckingSpeechLanguage
            && !isPreparingSpeechLanguage
    }

    private var inputHint: String {
        if session.isGenerating { return "Wait for the current local plan to finish." }
        if session.mode == .edit && !store.entitlement.allows(.naturalLanguageTimelineEdits) {
            return "Natural-language edits are available with Pro. Manual editing remains available."
        }
        if session.mode == .ask && !store.entitlement.allows(.projectAwareMentor) {
            return "Ask general editing questions. Project details are not included in Free guidance."
        }
        if session.mode == .edit && session.scope == .project && store.project.mediaAssets.isEmpty { return "Import the project's source footage first." }
        if session.scope == .project && store.project.captions.isEmpty {
            return session.mode == .ask
                ? "Ask a general editing question, or add media for advice grounded in this project."
                : "Write naturally. If speech support is needed, Framewise will ask before preparing it on this Mac."
        }
        if session.mode == .edit && session.scope == .clip && store.selectedClip == nil { return "Select a timeline clip before asking for an edit." }
        if session.selectedModel.isEmpty { return "Choose an installed local AI model in AI model settings." }
        if session.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if session.mode == .ask { return "Ask a question about the edit or a technique you want to learn." }
            return session.scope == .project ? "Write the creative brief for the complete project." : "Enter a request for the selected clip."
        }
        if session.mode == .ask { return "Get a private, read-only answer based on the current project context." }
        return session.scope == .project ? "Analyse local footage and transcript, then plan a reviewable project cut." : "Create a local edit plan for the selected clip."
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
                .font(.system(size: 12))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(Color.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func assistantBubble(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "sparkles")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 20, height: 20)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
            Text(.init(linkifyTimelineTimecodes(in: text)))
                .font(.system(size: 12))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary.opacity(0.45), lineWidth: 1))
                .help("Click a timecode to move the timeline playhead")
                .environment(\.openURL, OpenURLAction { url in
                    handleMentorLink(url)
                })
        }
    }

    private func linkifyTimelineTimecodes(in text: String) -> String {
        guard let expression = try? NSRegularExpression(
            pattern: #"(?<![0-9])(?:[0-9]{1,2}:)?[0-5]?[0-9]:[0-5][0-9](?:\.[0-9]{1,3})?(?![0-9])"#
        ) else { return text }
        let source = text as NSString
        let matches = expression.matches(in: text, range: NSRange(location: 0, length: source.length))
        guard !matches.isEmpty else { return text }
        var result = text
        for match in matches.reversed() {
            let label = source.substring(with: match.range)
            let prefix = source.substring(to: match.range.location)
            let suffix = source.substring(from: NSMaxRange(match.range))
            if prefix.hasSuffix("[") && suffix.hasPrefix("](") { continue }
            guard let seconds = seconds(forTimelineTimecode: label) else { continue }
            let replacement = "[\(label)](framewise://seek?seconds=\(String(format: "%.3f", seconds)))"
            result = (result as NSString).replacingCharacters(in: match.range, with: replacement)
        }
        return result
    }

    private func seconds(forTimelineTimecode label: String) -> Double? {
        let components = label.split(separator: ":")
        guard components.count == 2 || components.count == 3,
              let last = Double(String(components.last ?? "")) else { return nil }
        if components.count == 3 {
            guard let hours = Double(String(components[0])),
                  let minutes = Double(String(components[1])) else { return nil }
            return hours * 3_600 + minutes * 60 + last
        }
        guard let minutes = Double(String(components[0])) else { return nil }
        return minutes * 60 + last
    }

    private func handleMentorLink(_ url: URL) -> OpenURLAction.Result {
        guard url.scheme == "framewise" else { return .systemAction }
        guard url.host == "seek",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let value = components.queryItems?.first(where: { $0.name == "seconds" })?.value,
              let requestedSeconds = Double(value), requestedSeconds.isFinite else { return .discarded }
        let duration = Double(store.project.durationFrames) / store.project.frameRate.framesPerSecond
        store.setPlayhead(seconds: min(max(0, requestedSeconds), max(0, duration)))
        return .handled
    }

    @ViewBuilder
    private var planReview: some View {
        if let reviewedPlan = session.plan {
            reviewCard(for: reviewedPlan)
        }
    }

    @ViewBuilder
    private var projectPlanReview: some View {
        if let plan = session.projectPlan {
            VStack(alignment: .leading, spacing: 6) {
                Label("Review project edit", systemImage: "checklist")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(plan.summary)
                    .font(.system(size: 10, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
                if let planningWarnings = plan.planningWarnings {
                    ForEach(Array(planningWarnings.enumerated()), id: \.offset) { _, warning in
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(7)
                            .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 5))
                    }
                }
                Text("Narrative: \(plan.orderedBeatIDs.count) transcript beats")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                if let title = plan.openingTitleText {
                    Text("Opening title: \(title)")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
                ForEach(plan.brollPlacements) { placement in
                    Text("• \(projectBrollDescription(placement))")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let gain = plan.dialogueGainDB {
                    Text("Dialogue gain \(String(format: "%+.1f", gain)) dB; interview sound stays linked under B-roll.")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
                if let editorialReview = plan.editorialReview {
                    DisclosureGroup("Editorial review") {
                        ForEach(Array(editorialReview.strengths.enumerated()), id: \.offset) { _, note in
                            Text("• Strength: \(note)")
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)
                        }
                        ForEach(Array(editorialReview.risks.enumerated()), id: \.offset) { _, note in
                            Text("• Check: \(note)")
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.system(size: 9, weight: .medium))
                }
                HStack {
                    Button("Apply Project Edit") { applyProjectPlan() }
                        .buttonStyle(.borderedProminent)
                        .disabled(session.projectPlanRequest == nil)
                        .help("Build the transcript-led multitrack edit as one undoable change; Save opens a new project location")
                    Button("Discard") {
                        session.projectPlan = nil
                        session.projectPlanRequest = nil
                        session.projectPlanMessageID = nil
                        session.projectPlanPreparedSource = nil
                        session.projectPlanOriginalSnapshotToken = nil
                        session.status = "Project edit discarded."
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(7)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 7))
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
            session.hasRefreshedModels = true
            session.models = found
            if !found.contains(where: { $0.name == session.selectedModel }) {
                session.selectedModel = found.first(where: { $0.name == savedModel })?.name
                    ?? LocalAIModelMemoryPolicy.recommendedModel(from: found, hardware: .current)?.name
                    ?? ""
            }
            let safeVisionModels = LocalAIModelMemoryPolicy.visionModelsAvailableOnThisMac(
                from: found,
                hardware: .current,
                contextTokens: 4_096
            )
            if !safeVisionModels.contains(where: { $0.name == session.selectedVisionModel }) {
                session.selectedVisionModel = safeVisionModels.first(where: { $0.name == savedVisionModel })?.name ?? ""
            }
            await refreshModelCapabilities(for: session.selectedModel)
            session.status = found.isEmpty
                ? "Local AI is running, but no model is ready yet. Set it up to choose a suitable one."
                : session.selectedModel.isEmpty
                    ? "\(found.count) local model\(found.count == 1 ? "" : "s") available. Choose one in AI model settings; manual editing is always available."
                    : "\(found.count) local model\(found.count == 1 ? "" : "s") found. Framewise recommends a size that leaves room for macOS and the edit."
        } catch {
            session.hasRefreshedModels = true
            session.models = []
            session.selectedModel = ""
            modelSupportsThinking = false
            session.status = "Local AI is not available yet. Set it up here, or continue with manual editing."
        }
    }

    @MainActor
    private func refreshModelCapabilities(for model: String) async {
        guard !model.isEmpty else {
            modelSupportsThinking = false
            return
        }
        do {
            let capabilities = try await provider.modelCapabilities(for: model)
            modelSupportsThinking = capabilities.supportsThinking == true
        } catch {
            modelSupportsThinking = false
        }
    }

    @MainActor
    private func sendCurrentMessage() {
        guard canGenerate else {
            session.status = inputHint
            return
        }
        if session.mode == .ask {
            sendMentorQuestion()
        } else {
            generatePlan()
        }
    }

    @MainActor
    private func sendMentorQuestion() {
        let question = session.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard store.entitlement.allows(.generalMentor),
              !question.isEmpty, !session.selectedModel.isEmpty, !session.isGenerating else { return }

        let includesProjectContext = store.entitlement.allows(.projectAwareMentor)
        let projectSnapshot = includesProjectContext ? store.project : nil
        let selectedClipID = includesProjectContext ? store.selectedClip?.id : nil
        let selectedClipIsVideo = selectedClipID.flatMap { clipID in
            guard let clip = projectSnapshot?.clips.first(where: { $0.id == clipID }) else { return nil }
            return projectSnapshot?.tracks.first(where: { $0.id == clip.trackID })?.kind == .video
        } ?? false
        if includesProjectContext,
           let notice = EditingMentorVisualRequest.frameInspectionPreflightNotice(
            for: question,
            hasSelectedVideoClip: selectedClipIsVideo
           ) {
            session.status = notice
            return
        }
        // Keep the selected clip as context, but ground advice in the actual
        // playhead position rather than silently snapping focus to clip start.
        let focusFrame = includesProjectContext ? store.playheadFrame : 0
        let requestsCutInspection = includesProjectContext
            && EditingMentorVisualRequest.needsCutBoundaryInspection(for: question)
        let cutBoundary: MentorCutBoundary?
        if requestsCutInspection, let projectSnapshot, let selectedClipID {
            cutBoundary = MentorCutBoundaryAnalyzer.nearest(
                in: projectSnapshot,
                selectedClipID: selectedClipID,
                focusFrame: focusFrame
            )
        } else {
            cutBoundary = nil
        }
        if requestsCutInspection, cutBoundary == nil {
            session.status = "Move the playhead within about half a second of a cut, dissolve or video fade to inspect that edit."
            return
        }
        let contextMode = includesProjectContext ? session.scope.label : "General"
        let selectedAssetID = includesProjectContext ? store.selectedAsset?.id : nil
        let selectedTitleID = includesProjectContext ? store.selectedTitle?.id : nil
        let selectedCaptionID = includesProjectContext ? store.selectedCaption?.id : nil
        let requestsFrameInspection = includesProjectContext
            && EditingMentorVisualRequest.needsFrameGroundedContext(for: question)
        let requestsAudioInspection = includesProjectContext
            && EditingMentorAudioRequest.needsGroundedAudioContext(for: question)
        let requestsGroundedEvidence = requestsFrameInspection || requestsCutInspection || requestsAudioInspection
        let audioMetersCapturedDuringPlayback = includesProjectContext
            && store.programPlayer.timeControlStatus == .playing
        let audioTrackMeterReadings = audioMetersCapturedDuringPlayback ? store.audioTrackMeterReadings : [:]
        let history = session.mentorMessages.suffix(8).map { message in
            LocalAIConversationMessage(
                role: message.role == .user ? .user : .assistant,
                text: message.text
            )
        }
        let model = session.selectedModel
        let responseStyle = EditingMentorResponseStyle(rawValue: mentorResponseStyleRawValue) ?? .guided
        let options = LocalAIPlanningOptions(
            qualityPreset: qualityPreset,
            contextWindowOverride: contextWindowPreference > 0 ? contextWindowPreference : nil,
            inferenceTokenBudgetOverride: inferenceTokenBudgetPreference > 0 ? inferenceTokenBudgetPreference : nil,
            deepEditorialReasoningEnabled: deepEditorialReasoningEnabled
        )
        let requestID = UUID()
        session.mentorGenerationID = requestID
        session.streamingAnswerID = UUID()
        session.streamingAnswer = ""
        session.mentorMessages.append(CreativeAssistantMessage(role: .user, text: question))
        session.draft = ""
        session.isGenerating = true
        session.status = includesProjectContext
            ? (requestsAudioInspection ? "Checking saved audio measurements and mixer settings…" : "Checking saved footage notes, then thinking locally…")
            : "Preparing a general editing answer locally…"
        session.mentorTask = Task { @MainActor in
            defer {
                if session.mentorGenerationID == requestID {
                    session.mentorTask = nil
                    session.mentorGenerationID = nil
                    session.isGenerating = false
                }
            }
            do {
                let capabilities = (try? await provider.modelCapabilities(for: model)) ?? LocalAIModelCapabilities()
                let contextTokens = options.budget(hardware: .current, modelCapabilities: capabilities).contextTokens
                var visualFrames: [ProjectVisualFrameSample] = []
                var visualNote: String?
                if requestsFrameInspection, let projectSnapshot {
                    session.status = "Preparing relevant local evidence…"
                    let visualEvidence = try await prepareMentorVisualEvidence(
                        project: projectSnapshot,
                        selectedClipID: selectedClipID,
                        focusFrame: focusFrame,
                        question: question,
                        textModel: model,
                        textModelSupportsVision: capabilities.supportsVision == true,
                        textModelContextTokens: contextTokens,
                        cutBoundary: cutBoundary
                    )
                    visualFrames = visualEvidence.frames
                    visualNote = visualEvidence.note
                }

                // Reserve context for attached image patches, the system prompt,
                // and the question before allocating tokens to project evidence.
                let imageTokenReserve = visualFrames.count * 768
                let availableEvidenceCharacters = max(2_048, (contextTokens - 2_048 - imageTokenReserve) * 2)
                let contextCharacterBudget = min(18_000, max(2_048, availableEvidenceCharacters - (visualNote?.count ?? 0)))
                let combinedAudioContextBudget = min(1_800, max(900, contextCharacterBudget / 3))
                let combinedPrimaryContextBudget = max(1_024, contextCharacterBudget - combinedAudioContextBudget)
                var context: String
                if let projectSnapshot {
                    if requestsCutInspection, let selectedClipID, let cutBoundary {
                        context = EditingMentorContextBuilder.cutBoundaryInspectionSummary(
                            project: projectSnapshot,
                            focusFrame: focusFrame,
                            selectedClipID: selectedClipID,
                            boundary: cutBoundary,
                            visualFrameSamples: visualFrames,
                            audioTrackMeterReadings: audioTrackMeterReadings,
                            audioMetersCapturedDuringPlayback: audioMetersCapturedDuringPlayback,
                            maximumCharacters: requestsAudioInspection
                                ? min(4_000, combinedPrimaryContextBudget)
                                : min(4_000, contextCharacterBudget),
                            workspace: workspacePage.title
                        )
                        if requestsAudioInspection {
                            context += "\n\n" + EditingMentorContextBuilder.audioInspectionSummary(
                                project: projectSnapshot,
                                focusFrame: focusFrame,
                                selectedClipID: selectedClipID,
                                audioTrackMeterReadings: audioTrackMeterReadings,
                                audioMetersCapturedDuringPlayback: audioMetersCapturedDuringPlayback,
                                maximumCharacters: combinedAudioContextBudget,
                                workspace: workspacePage.title
                            )
                        }
                    } else if requestsFrameInspection {
                        context = EditingMentorContextBuilder.visualInspectionSummary(
                            project: projectSnapshot,
                            focusFrame: focusFrame,
                            selectedClipID: selectedClipID,
                            visualFrameSamples: visualFrames,
                            includeOverlayMetadata: EditingMentorVisualRequest.asksAboutTextOverlays(for: question),
                            maximumCharacters: requestsAudioInspection
                                ? min(4_000, combinedPrimaryContextBudget)
                                : min(4_000, contextCharacterBudget),
                            workspace: workspacePage.title
                        )
                        if requestsAudioInspection {
                            context += "\n\n" + EditingMentorContextBuilder.audioInspectionSummary(
                                project: projectSnapshot,
                                focusFrame: focusFrame,
                                selectedClipID: selectedClipID,
                                audioTrackMeterReadings: audioTrackMeterReadings,
                                audioMetersCapturedDuringPlayback: audioMetersCapturedDuringPlayback,
                                maximumCharacters: combinedAudioContextBudget,
                                workspace: workspacePage.title
                            )
                        }
                    } else if requestsAudioInspection {
                        context = EditingMentorContextBuilder.audioInspectionSummary(
                            project: projectSnapshot,
                            focusFrame: focusFrame,
                            selectedClipID: selectedClipID,
                            audioTrackMeterReadings: audioTrackMeterReadings,
                            audioMetersCapturedDuringPlayback: audioMetersCapturedDuringPlayback,
                            maximumCharacters: min(3_500, contextCharacterBudget),
                            workspace: workspacePage.title
                        )
                    } else {
                        let relevantAssets: [MediaAsset]
                        if contextMode.caseInsensitiveCompare("clip") == .orderedSame,
                           let selectedClipID,
                           let selectedClip = projectSnapshot.clips.first(where: { $0.id == selectedClipID }) {
                            let linkedIDs = selectedClip.linkedGroupID.map { groupID in
                                projectSnapshot.clips.filter { $0.linkedGroupID == groupID }.map(\.assetID)
                            } ?? []
                            let assetIDs = Set([selectedClip.assetID] + linkedIDs)
                            relevantAssets = projectSnapshot.mediaAssets.filter { assetIDs.contains($0.id) }
                        } else {
                            relevantAssets = projectSnapshot.mediaAssets
                        }
                        let visualProfiles = await ProjectMediaVisionAnalyzer.cachedVisualProfiles(for: relevantAssets)
                        context = EditingMentorContextBuilder.summary(
                            project: projectSnapshot,
                            focusFrame: focusFrame,
                            contextMode: contextMode,
                            selectedClipID: selectedClipID,
                            selectedAssetID: selectedAssetID,
                            selectedTitleID: selectedTitleID,
                            selectedCaptionID: selectedCaptionID,
                            visualProfiles: visualProfiles,
                            visualFrameSamples: visualFrames,
                            maximumCharacters: contextCharacterBudget,
                            workspace: workspacePage.title,
                            audioTrackMeterReadings: audioTrackMeterReadings,
                            audioMetersCapturedDuringPlayback: audioMetersCapturedDuringPlayback
                        )
                    }
                } else {
                    context = "General editing guidance only. Current workspace: \(workspacePage.title). No project, clip, media, transcript, timeline, playhead, or saved visual analysis is available in this edition."
                }
                if let visualNote {
                    context += "\n\n\(visualNote)"
                }
                try Task.checkCancellation()
                session.status = visualFrames.isEmpty
                    ? "Thinking with \(model)…"
                    : "Reviewing \(visualFrames.count) representative frames with \(model)…"
                let answer = try await provider.answerEditingMentorQuestion(
                    question,
                    projectContext: context,
                    conversation: requestsGroundedEvidence ? [] : history,
                    model: model,
                    contextTokens: contextTokens,
                    responseStyle: responseStyle,
                    visualFrames: visualFrames,
                    onPartialResponse: { chunk in
                        await MainActor.run {
                            guard session.mentorGenerationID == requestID else { return }
                            session.streamingAnswer.append(chunk)
                        }
                    }
                )
                try Task.checkCancellation()
                guard session.mentorGenerationID == requestID else { return }
                session.mentorMessages.append(CreativeAssistantMessage(
                    id: session.streamingAnswerID,
                    role: .assistant,
                    text: answer
                ))
                session.streamingAnswer = ""
                session.status = includesProjectContext
                    ? "Advice only. Your timeline was not changed."
                    : "General advice only. No project details were sent."
            } catch is CancellationError {
                guard session.mentorGenerationID == requestID else { return }
                let partial = session.streamingAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
                session.mentorMessages.append(CreativeAssistantMessage(
                    id: session.streamingAnswerID,
                    role: .assistant,
                    text: partial.isEmpty
                        ? "I stopped before an answer was ready. No changes were made to your project."
                        : "\(partial)\n\n*Stopped early.* No changes were made to your project."
                ))
                session.streamingAnswer = ""
                session.status = "Stopped. Your timeline is unchanged."
            } catch {
                guard session.mentorGenerationID == requestID else { return }
                let partial = session.streamingAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
                session.mentorMessages.append(CreativeAssistantMessage(
                    id: session.streamingAnswerID,
                    role: .assistant,
                    text: partial.isEmpty
                        ? "I couldn't answer that from this Mac: \(error.localizedDescription)"
                        : "\(partial)\n\nI couldn't finish the answer: \(error.localizedDescription)"
                ))
                session.streamingAnswer = ""
                session.status = "The local answer could not be completed. Your timeline is unchanged."
            }
        }
    }

    @MainActor
    private func prepareMentorVisualEvidence(
        project: ProjectDocument,
        selectedClipID: UUID?,
        focusFrame: Int64,
        question: String,
        textModel: String,
        textModelSupportsVision: Bool,
        textModelContextTokens: Int,
        cutBoundary: MentorCutBoundary?
    ) async throws -> (frames: [ProjectVisualFrameSample], note: String?) {
        guard let selectedClipID,
              let clip = project.clips.first(where: { $0.id == selectedClipID }),
              let asset = project.mediaAssets.first(where: { $0.id == clip.assetID }) else {
            return ([], nil)
        }

        let requestsComparison = cutBoundary == nil
            && EditingMentorVisualRequest.needsSourceProgramComparison(for: question)
        let usesPairedComparison = cutBoundary == nil && requestsComparison && textModelSupportsVision
        let sampledFrames: [ProjectVisualFrameSample]
        do {
            if let cutBoundary {
                sampledFrames = try await ProjectMediaVisionAnalyzer.mentorProgramFrames(
                    atTimelineFrames: cutBoundary.sampleFrames(projectDurationFrames: project.durationFrames),
                    in: project
                )
            } else if usesPairedComparison {
                sampledFrames = try await ProjectMediaVisionAnalyzer.mentorSourceAndProgramFrames(
                    in: project,
                    selectedClipID: clip.id,
                    focusFrame: focusFrame
                )
            } else {
                sampledFrames = try await ProjectMediaVisionAnalyzer.mentorProgramFrames(
                    in: project,
                    selectedClipID: clip.id,
                    focusFrame: focusFrame
                )
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return ([], "Framewise could not render the selected timeline moment for visual inspection. This answer will use only text and saved project details.")
        }
        guard !sampledFrames.isEmpty else {
            if cutBoundary != nil {
                return ([], "The edit was found in the timeline, but Framewise could not render its Program stills. This answer cannot visually verify the transition.")
            }
            let limitation = usesPairedComparison
                ? "Framewise could not obtain both the source and rendered Program still at the selected point. This answer will use only text and saved project details."
                : "Rendered Program frames were unavailable for the selected clip. This answer will use only text and saved project details."
            return ([], limitation)
        }

        if textModelSupportsVision {
            guard textModelContextTokens >= 4_096 else {
                return ([], "The selected model's context window is too small to safely include both images and project notes. This answer will use text and saved project details only.")
            }
            session.status = usesPairedComparison
                ? "Comparing source and rendered Program frames locally…"
                : cutBoundary != nil
                    ? "Inspecting \(sampledFrames.count) rendered Program frames around the edit locally…"
                    : "Inspecting \(sampledFrames.count) rendered Program frames locally…"
            let comparisonNote = usesPairedComparison
                ? await mentorComparisonMeasurementNote(for: sampledFrames)
                : nil
            return (sampledFrames, comparisonNote)
        }

        let comparisonLimit = requestsComparison
            ? "The selected chat model cannot compare image pixels directly. The visual helper can describe the rendered Program, but this request does not include a source/Program image pair."
            : nil

        let visionModelName = session.selectedVisionModel
        guard !visionModelName.isEmpty,
              visionModelName != textModel,
              let visionModel = session.models.first(where: { $0.name == visionModelName && $0.supportsVision }) else {
            let visualLimit = "No selected vision-capable model is available, so this answer cannot inspect the clip's pictures. It will use transcript and project details only."
            return ([], [comparisonLimit, visualLimit].compactMap { $0 }.joined(separator: " "))
        }

        let projectToken = (try? ProjectEditorialContextBuilder.snapshotToken(for: project)) ?? UUID().uuidString
        let segmentID: String
        if let cutBoundary {
            segmentID = "MENTOR-CUT-\(clip.id.uuidString)-\(cutBoundary.kind.rawValue)-\(cutBoundary.startFrame)-\(cutBoundary.endFrame)-P\(projectToken.prefix(24))"
        } else {
            segmentID = "MENTOR-PROGRAM-\(clip.id.uuidString)-F\(max(0, focusFrame))-P\(projectToken.prefix(24))"
        }
        let cacheKey = try? ProjectVisualSuggestionCacheKey(
            mediaURL: asset.url,
            segmentID: segmentID,
            sourceStartFrame: clip.timelineStartFrame,
            durationFrames: clip.durationFrames,
            modelName: visionModel.name,
            analysisRevision: cutBoundary == nil ? "mentor-selected-program-three-frame-v1" : "mentor-program-cut-boundary-v1"
        )
        let cache = ProjectVisualSuggestionCache()
        if let cacheKey, let cached = cache.load(for: cacheKey) {
            return ([], [comparisonLimit, mentorVisionNote(cached, frames: sampledFrames, assetName: asset.name, cutBoundary: cutBoundary, frameRate: project.frameRate)].compactMap { $0 }.joined(separator: " "))
        }

        try Task.checkCancellation()
        session.status = "Freeing model memory, then inspecting the selected clip locally…"
        try? await provider.unloadModel(named: textModel)
        guard LocalAIModelMemoryPolicy.canLoadModel(visionModel, on: .current, contextTokens: 2_048) else {
            return ([], "The selected vision model does not fit the current free-memory budget. No footage was sent; the answer will use text and saved project details only.")
        }

        do {
            session.status = "Inspecting \(sampledFrames.count) rendered Program frames with \(visionModel.name)…"
            var suggestion = try await provider.describeVisualSegment(
                segmentID: segmentID,
                chronologicalFrames: sampledFrames.map(\.jpegData),
                model: visionModel.name,
                unloadAfterRequest: true
            )
            let sourceTimes = sampledFrames.filter { $0.origin == .source }.map(\.timestamp)
            suggestion.sampledSourceTimes = sourceTimes.isEmpty ? nil : sourceTimes
            if let cacheKey { try? cache.store(suggestion, for: cacheKey) }
            return ([], [comparisonLimit, mentorVisionNote(suggestion, frames: sampledFrames, assetName: asset.name, cutBoundary: cutBoundary, frameRate: project.frameRate)].compactMap { $0 }.joined(separator: " "))
        } catch is CancellationError {
            try? await provider.unloadModel(named: visionModel.name)
            throw CancellationError()
        } catch {
            try? await provider.unloadModel(named: visionModel.name)
            return ([], "The local vision check did not finish (\(error.localizedDescription)). The answer will use text and saved project details only.")
        }
    }

    private func mentorVisionNote(
        _ suggestion: ProjectVisualSuggestion,
        frames: [ProjectVisualFrameSample],
        assetName: String,
        cutBoundary: MentorCutBoundary?,
        frameRate: FrameRate
    ) -> String {
        let times = frames.map { formatTime($0.timestamp.seconds) }.joined(separator: ", ")
        let frameScope = frames.first?.origin == .programOutput
            ? "rendered Program output at timeline times"
            : "original source at source times"
        let observations = [
            suggestion.summary,
            suggestion.subjects.isEmpty ? nil : "Visible subjects: \(suggestion.subjects.joined(separator: ", "))",
            suggestion.actions.isEmpty ? nil : "Possible visible actions: \(suggestion.actions.joined(separator: ", "))",
            suggestion.shotComposition.isEmpty ? nil : "Composition: \(suggestion.shotComposition)",
            suggestion.cameraMovement.isEmpty ? nil : "Camera movement: \(suggestion.cameraMovement)",
            suggestion.lighting.isEmpty ? nil : "Apparent lighting: \(suggestion.lighting)",
            suggestion.technicalQuality.isEmpty ? nil : "Visual quality: \(suggestion.technicalQuality)",
            suggestion.backgroundActivity.isEmpty ? nil : "Background: \(suggestion.backgroundActivity.joined(separator: ", "))"
        ].compactMap { $0 }.filter { !$0.isEmpty }
        let boundaryNote = cutBoundary.map {
            " The stills were sampled around a \($0.kind.title.lowercased()) at \(formatTime(Double($0.startFrame) / max(1, frameRate.framesPerSecond)))."
        } ?? ""
        let observationSubject = cutBoundary == nil
            ? URL(fileURLWithPath: assetName).lastPathComponent
            : "the rendered Program around the edit"
        return "Unverified local vision-model observations for \(observationSubject), from \(frameScope) \(times). Program images are composed by Framewise and include the visible timeline layers and supported picture effects.\(boundaryNote) These are model suggestions, not ground truth, and they do not establish continuous motion or any sound: \(observations.joined(separator: "; "))"
    }

    private func mentorComparisonMeasurementNote(for frames: [ProjectVisualFrameSample]) async -> String? {
        guard let source = frames.first(where: { $0.origin == .source }),
              let program = frames.first(where: { $0.origin == .programOutput }),
              source.timestamp.seconds.isFinite,
              program.timestamp.seconds.isFinite else { return nil }

        let sourceTime = formatTime(source.timestamp.seconds)
        let programTime = formatTime(program.timestamp.seconds)
        let statistics = await Task.detached(priority: .utility) { () -> (ProjectVisualLuminanceStatistics, ProjectVisualLuminanceStatistics)? in
            guard let source = ProjectVisualFrameStatisticsAnalyzer.luminance(for: source),
                  let program = ProjectVisualFrameStatisticsAnalyzer.luminance(for: program) else { return nil }
            return (source, program)
        }.value
        let measuredComparison: String
        if let (sourceStats, programStats) = statistics {
            measuredComparison = "Framewise 64-bin luma-scope snapshot, measured after reducing each still to a maximum dimension of 256 px. Original source at \(sourceTime): \(sourceStats.mentorDescription). Rendered Program at \(programTime): \(programStats.mentorDescription). \(ProjectVisualLuminanceStatistics.pairedComparisonDescription(source: sourceStats, program: programStats))"
        } else {
            measuredComparison = "The paired source and Program stills are attached, but Framewise could not calculate their luma-scope summary."
        }
        return "\(measuredComparison) These global luma values are influenced by scene content, crop, overlays and captions. They do not measure white balance or prove that the grade is better; compare the attached images and treat warmth or naturalness as visual judgement."
    }

    @MainActor
    private func generatePlan() {
        let prompt = session.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard store.entitlement.allows(.naturalLanguageTimelineEdits) else {
            session.status = "Natural-language edits are available with Framewise Pro. Manual editing remains available."
            return
        }
        guard !prompt.isEmpty, !session.selectedModel.isEmpty else { return }
        if session.scope == .project {
            guard store.entitlement.allows(.autonomousRoughCuts) else {
                session.status = "Project-wide rough cuts are available with Framewise Pro."
                return
            }
            if store.project.captions.isEmpty {
                checkSpeechLanguageBeforeProjectEdit(prompt)
                return
            }
            generateProjectPlan(prompt)
            return
        }
        guard let request = store.creativePlanRequest(for: prompt) else { return }

        session.messages.append(CreativeAssistantMessage(role: .user, text: prompt))
        session.draft = ""
        session.isGenerating = true
        session.plan = nil
        session.planRequest = nil
        session.planMessageID = nil
        session.projectPlan = nil
        session.projectPlanRequest = nil
        session.projectPlanMessageID = nil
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
                    text: "I couldn't prepare a safe, reviewable edit from that model response. No changes were made. You can adjust the selected clip in the Inspector or try a more specific request."
                ))
                session.status = "No changes made; the edit could not be safely prepared."
            }
        }
    }

    @MainActor
    private func checkSpeechLanguageBeforeProjectEdit(_ prompt: String) {
        guard !isCheckingSpeechLanguage, !isPreparingSpeechLanguage else { return }
        pendingProjectPrompt = prompt
        isCheckingSpeechLanguage = true
        session.status = "Checking speech support for this Mac…"
        speechLanguageCheckTask = Task {
            defer {
                isCheckingSpeechLanguage = false
                speechLanguageCheckTask = nil
            }
            await store.refreshSpeechLanguages()
            guard !Task.isCancelled else { return }
            guard let language = store.selectedSpeechLanguage else {
                pendingProjectPrompt = nil
                session.status = "No on-device speech language is available. Add captions or import a transcript, then try your brief again."
                return
            }
            if language.isInstalled {
                pendingProjectPrompt = nil
                generateProjectPlan(prompt)
            } else {
                confirmsSpeechLanguageDownload = true
                session.status = "A one-time on-device speech download is needed before Framewise can understand dialogue."
            }
        }
    }

    @MainActor
    private func installSpeechLanguageAndContinue(_ identifier: String) {
        guard !isPreparingSpeechLanguage else { return }
        isPreparingSpeechLanguage = true
        speechLanguageProgress = 0
        session.status = "Preparing on-device speech support…"
        speechLanguageSetupTask = Task {
            defer {
                isPreparingSpeechLanguage = false
                speechLanguageSetupTask = nil
            }
            do {
                try await store.speechTranscriptionService.prepareLanguage(identifier: identifier) { fraction in
                    Task { @MainActor in
                        speechLanguageProgress = fraction
                        session.status = fraction >= 1
                            ? "Speech support is ready. Continuing your brief…"
                            : "Preparing speech support on this Mac…"
                    }
                }
                await store.refreshSpeechLanguages(force: true)
                try Task.checkCancellation()
                guard store.selectedSpeechLanguage?.isInstalled == true else {
                    throw SpeechTranscriptionError.languageModelNotInstalled(identifier)
                }
                let prompt = pendingProjectPrompt
                pendingProjectPrompt = nil
                if let prompt { generateProjectPlan(prompt) }
            } catch is CancellationError {
                pendingProjectPrompt = nil
                session.status = "Speech setup cancelled. No edits were made. You can add captions or try again later."
            } catch {
                pendingProjectPrompt = nil
                session.status = "Speech support could not be prepared: \(error.localizedDescription)"
                session.messages.append(CreativeAssistantMessage(
                    role: .assistant,
                    text: "I couldn't prepare on-device speech support. Your footage is unchanged. Add captions or import a transcript to keep going without it."
                ))
            }
        }
    }

    @MainActor
    private func generateProjectPlan(_ prompt: String) {
        guard store.entitlement.allows(.projectAwareMentor),
              store.entitlement.allows(.autonomousRoughCuts) else {
            session.status = "Project-wide editing is available with Framewise Pro. Your project remains available for manual editing."
            return
        }
        let sourceSnapshot = store.project
        guard !sourceSnapshot.mediaAssets.isEmpty else { return }
        session.messages.append(CreativeAssistantMessage(role: .user, text: prompt))
        session.draft = ""
        session.isGenerating = true
        session.plan = nil
        session.planRequest = nil
        session.planMessageID = nil
        session.projectPlan = nil
        session.projectPlanRequest = nil
        session.projectPlanMessageID = nil
        session.projectPlanPreparedSource = nil
        session.projectPlanOriginalSnapshotToken = nil
        session.preparationProgress = 0
        session.status = "Preparing the project-wide footage catalogue…"
        let generationID = UUID()
        session.projectGenerationID = generationID
        session.projectGenerationTask = Task {
            defer {
                if session.projectGenerationID == generationID {
                    session.isGenerating = false
                    session.projectGenerationTask = nil
                    session.projectGenerationID = nil
                }
            }
            do {
                let originalSnapshotToken = try ProjectEditorialContextBuilder.snapshotToken(for: sourceSnapshot)
                var planningSource = sourceSnapshot
                var preparationSummary = ""
                var excludedEditorialAssetIDs = Set<UUID>()
                if sourceSnapshot.captions.isEmpty {
                    session.status = "Checking for an installed on-device speech language…"
                    await store.refreshSpeechLanguages()
                    guard let language = store.selectedSpeechLanguage else { throw ProjectEditorialPreparationError.noAvailableSpeechLanguage }
                    guard language.isInstalled else { throw ProjectEditorialPreparationError.languageNotInstalled(language.identifier) }
                    let preparation = try await ProjectEditorialMediaPreparer(speech: store.speechTranscriptionService).prepare(
                        sourceSnapshot,
                        localeIdentifier: language.identifier
                    ) { update in
                        Task { @MainActor in
                            guard session.projectGenerationID == generationID else { return }
                            session.preparationProgress = update.fractionCompleted
                            session.status = update.message
                        }
                    }
                    planningSource = preparation.project
                    excludedEditorialAssetIDs = preparation.redundantAssetIDs
                    var preparationNotes = ["Prepared \(preparation.transcriptCueCount) timed dialogue cues from \(preparation.transcribedSources + preparation.cacheHits) source\(preparation.transcribedSources + preparation.cacheHits == 1 ? "" : "s")"]
                    if preparation.cacheHits > 0 {
                        preparationNotes.append("reused \(preparation.cacheHits) saved transcript\(preparation.cacheHits == 1 ? "" : "s")")
                    }
                    if preparation.skippedSources > 0 {
                        preparationNotes.append("\(preparation.skippedSources) source\(preparation.skippedSources == 1 ? "" : "s") had no readable audio or could not be transcribed")
                    }
                    if preparation.redundantSources > 0 {
                        preparationNotes.append("excluded \(preparation.redundantSources) near-duplicate transcript source\(preparation.redundantSources == 1 ? "" : "s")")
                    }
                    preparationSummary = " \(preparationNotes.joined(separator: "; "))."
                    session.projectPlanPreparedSource = planningSource
                    session.projectPlanOriginalSnapshotToken = originalSnapshotToken
                } else {
                    session.projectPlanPreparedSource = sourceSnapshot
                    session.projectPlanOriginalSnapshotToken = originalSnapshotToken
                }
                try Task.checkCancellation()
                let capabilities = (try? await provider.modelCapabilities(for: session.selectedModel)) ?? LocalAIModelCapabilities()
                let options = LocalAIPlanningOptions(
                    qualityPreset: qualityPreset,
                    contextWindowOverride: contextWindowPreference > 0 ? contextWindowPreference : nil,
                    inferenceTokenBudgetOverride: inferenceTokenBudgetPreference > 0 ? inferenceTokenBudgetPreference : nil,
                    deepEditorialReasoningEnabled: deepEditorialReasoningEnabled
                )
                let budget = options.budget(hardware: .current, modelCapabilities: capabilities)
                let primaryTrackID = planningSource.tracks.first(where: { $0.kind == .video })?.id
                let primaryAssetIDs = Set(planningSource.clips.compactMap { clip -> UUID? in
                    clip.trackID == primaryTrackID ? clip.assetID : nil
                })
                let primaryAssets = planningSource.mediaAssets.filter { primaryAssetIDs.contains($0.id) }
                session.status = "Sampling the interview and \(budget.maximumFootageSegments) bounded footage windows on this Mac…"
                var footageSegments = try await ProjectMediaVisionAnalyzer.analyzeEditorialSegments(
                    planningSource.mediaAssets,
                    projectFrameRate: planningSource.frameRate,
                    excludingAssetIDs: primaryAssetIDs.union(excludedEditorialAssetIDs),
                    maximumSegmentsPerAsset: 4,
                    maximumTotalSegments: budget.maximumFootageSegments
                )
                var visualAnalysisSummary = ""
                if !session.selectedVisionModel.isEmpty {
                    let visionModel = session.selectedVisionModel
                    let installedVisionModel = session.models.first {
                        $0.name == visionModel && $0.supportsVision
                    }
                    if let installedVisionModel {
                        let maximumReviews: Int
                        switch qualityPreset {
                        case .fast: maximumReviews = 2
                        case .balanced: maximumReviews = 4
                        case .maximumQuality: maximumReviews = 8
                        }
                        let candidates = ProjectMediaVisionAnalyzer.visualModelCandidates(
                            from: footageSegments,
                            maximumSegments: maximumReviews
                        )
                        let cache = ProjectVisualSuggestionCache()
                        let assetsByID = Dictionary(uniqueKeysWithValues: planningSource.mediaAssets.map { ($0.id, $0) })
                        var suggestions: [String: ProjectVisualSuggestion] = [:]
                        var keysBySegmentID: [String: ProjectVisualSuggestionCacheKey] = [:]
                        var cacheMisses: [ProjectEditorialFootageSegment] = []
                        var unavailableCount = 0
                        for segment in candidates {
                            guard let asset = assetsByID[segment.context.assetID],
                                  let key = try? ProjectVisualSuggestionCacheKey(
                                    mediaURL: asset.url,
                                    segmentID: segment.id,
                                    sourceStartFrame: segment.sourceStartFrame,
                                    durationFrames: segment.durationFrames,
                                    modelName: visionModel
                                  ) else {
                                unavailableCount += 1
                                continue
                            }
                            keysBySegmentID[segment.id] = key
                            if let cached = cache.load(for: key) {
                                suggestions[segment.id] = cached
                            } else {
                                cacheMisses.append(segment)
                            }
                        }
                        if !cacheMisses.isEmpty {
                            session.status = "Preparing short frame sequences for \(visionModel)…"
                            do {
                                let sequences = try await ProjectMediaVisionAnalyzer.keyframeSequencesJPEGs(
                                    for: cacheMisses,
                                    assets: assetsByID,
                                    projectFrameRate: planningSource.frameRate,
                                    maximumSegments: maximumReviews
                                )
                                let work = cacheMisses.compactMap { segment -> (ProjectEditorialFootageSegment, [ProjectVisualFrameSample])? in
                                    guard let frames = sequences[segment.id], !frames.isEmpty else { return nil }
                                    return (segment, frames)
                                }
                                unavailableCount += cacheMisses.count - work.count
                                if !work.isEmpty, visionModel != session.selectedModel {
                                    try? await provider.unloadModel(named: session.selectedModel)
                                }
                                let memoryAllowsVision = visionModel == session.selectedModel
                                    || LocalAIModelMemoryPolicy.canLoadModel(
                                        installedVisionModel,
                                        on: .current,
                                        contextTokens: 4_096
                                    )
                                if memoryAllowsVision {
                                    for (index, item) in work.enumerated() {
                                        try Task.checkCancellation()
                                        session.status = "Reviewing local frames with \(visionModel) · \(index + 1) of \(work.count)…"
                                        do {
                                            let suggestion = try await provider.describeVisualSegment(
                                                segmentID: item.0.id,
                                                chronologicalFrames: item.1.map(\.jpegData),
                                                model: visionModel,
                                                unloadAfterRequest: index == work.count - 1
                                            )
                                            guard let key = keysBySegmentID[item.0.id] else { continue }
                                            var timestampedSuggestion = suggestion
                                            timestampedSuggestion.sampledSourceTimes = item.1.map(\.timestamp)
                                            try cache.store(timestampedSuggestion, for: key)
                                            suggestions[item.0.id] = timestampedSuggestion
                                        } catch is CancellationError {
                                            throw CancellationError()
                                        } catch {
                                            unavailableCount += 1
                                        }
                                    }
                                } else {
                                    unavailableCount += work.count
                                }
                                try? await provider.unloadModel(named: visionModel)
                            } catch is CancellationError {
                                throw CancellationError()
                            } catch {
                                unavailableCount += cacheMisses.count
                                try? await provider.unloadModel(named: visionModel)
                            }
                        }
                        footageSegments = footageSegments.map { segment in
                            guard let suggestion = suggestions[segment.id] else { return segment }
                            var updated = segment
                            updated.context.visualSuggestion = suggestion
                            return updated
                        }
                        visualAnalysisSummary = " Optional local visual review: \(suggestions.count) of \(candidates.count) bounded shots have cached or new, unverified descriptions from \(visionModel)."
                        if unavailableCount > 0 {
                            let unavailableLabel = unavailableCount == 1 ? "shot was" : "shots were"
                            visualAnalysisSummary += " \(unavailableCount) \(unavailableLabel) unavailable; Apple Vision labels remain the only automatic relevance evidence."
                        }
                    } else {
                        visualAnalysisSummary = " The selected visual model is no longer installed with vision support; Apple Vision labels were retained."
                    }
                }
                let interviewProfiles = try await ProjectMediaVisionAnalyzer.analyze(primaryAssets)
                let visualProfiles = interviewProfiles + ProjectMediaVisionAnalyzer.visualProfiles(from: footageSegments)
                let request = try ProjectEditorialContextBuilder.request(
                    for: prompt,
                    in: planningSource,
                    visualProfiles: visualProfiles,
                    footageSegments: footageSegments,
                    maximumFootageSegments: budget.maximumFootageSegments
                )
                guard !request.beats.isEmpty else { throw ProjectEditorialPlanError.missingTranscript }
                var segmentImages: [String: Data] = [:]
                if capabilities.supportsVision == true {
                    let candidates = ProjectMediaVisionAnalyzer.visualReviewCandidates(
                        from: footageSegments,
                        beats: request.beats,
                        creativeBrief: prompt,
                        maximumImages: budget.maximumVisionImages
                    )
                    session.status = "Preparing \(candidates.count) local visual checks for \(session.selectedModel)…"
                    segmentImages = try await ProjectMediaVisionAnalyzer.keyframeJPEGs(
                        for: candidates,
                        assets: Dictionary(uniqueKeysWithValues: planningSource.mediaAssets.map { ($0.id, $0) }),
                        projectFrameRate: planningSource.frameRate,
                        maximumImages: budget.maximumVisionImages
                    )
                }
                session.status = "Building narrative and finishing plans with \(session.selectedModel)…"
                let generation = try await provider.generateProjectPlanForEditing(
                    for: request,
                    in: planningSource,
                    model: session.selectedModel,
                    options: options,
                    modelCapabilities: capabilities,
                    segmentImages: segmentImages,
                    agentLimits: ProjectEditorialAgentLimits(
                        maximumRequests: 14,
                        maximumToolCalls: 20,
                        contextTokens: budget.contextTokens,
                        outputTokens: min(1_024, budget.outlineOutputTokens),
                        unloadModelWhenFinished: false
                    ),
                    progress: { update in
                        Task { @MainActor in
                            guard session.projectGenerationID == generationID else { return }
                            session.status = "\(update.message) · request \(update.requestNumber) of 14"
                        }
                    }
                )
                let generated = generation.plan
                let orchestrationSummary = generation.route == .toolAgent
                    ? " The local editor reviewed the project in \(generation.agentMetrics?.modelRequests ?? 0) model requests and considered supporting-footage candidates automatically."
                    : " This model does not report local tool support, so Framewise used its structured planner."
                guard try ProjectEditorialContextBuilder.snapshotToken(for: store.project) == originalSnapshotToken else {
                    throw ProjectEditorialPlanError.staleProject
                }
                _ = try ProjectEditorialPlanCompiler.compileForReview(generated, for: request, in: planningSource)
                try Task.checkCancellation()
                session.projectPlan = generated
                session.projectPlanRequest = request
                session.projectPlanMessageID = UUID()
                let sampled = visualProfiles.reduce(0) { $0 + $1.sampledFrameCount }
                session.messages.append(CreativeAssistantMessage(
                    id: session.projectPlanMessageID!,
                    role: .assistant,
                    text: "I reviewed \(request.assets.count) source items, sampled \(sampled) local frames and prepared a catalog of \(request.segments.count) bounded footage windows. The edit plan selects story beats and segment IDs; Framewise handles exact trimming, tracks and timing. Review the choices before applying.\(orchestrationSummary)\(preparationSummary)\(visualAnalysisSummary)"
                ))
                session.status = "Validated against the current project. Apply creates one undoable edit and leaves the source file untouched."
            } catch is CancellationError {
                guard session.projectGenerationID == generationID else { return }
                session.projectPlan = nil
                session.projectPlanRequest = nil
                session.projectPlanPreparedSource = nil
                session.projectPlanOriginalSnapshotToken = nil
                session.messages.append(CreativeAssistantMessage(role: .assistant, text: "I stopped local project preparation. No edit was applied."))
                session.status = "Project preparation cancelled."
            } catch {
                guard session.projectGenerationID == generationID else { return }
                if Task.isCancelled {
                    session.projectPlan = nil
                    session.projectPlanRequest = nil
                    session.projectPlanPreparedSource = nil
                    session.projectPlanOriginalSnapshotToken = nil
                    session.messages.append(CreativeAssistantMessage(role: .assistant, text: "I stopped local project preparation. No edit was applied."))
                    session.status = "Project preparation cancelled."
                    return
                }
                session.messages.append(CreativeAssistantMessage(
                    role: .assistant,
                    text: "I couldn't prepare a project edit: \(error.localizedDescription)"
                ))
                session.status = "Project plan could not be used: \(error.localizedDescription)"
            }
        }
    }

    @MainActor
    private func cancelProjectGeneration() {
        guard session.scope == .project, session.isGenerating else { return }
        session.status = "Stopping local project preparation…"
        session.projectGenerationTask?.cancel()
    }

    @MainActor
    private func cancelMentorQuestion() {
        guard session.mode == .ask, session.isGenerating else { return }
        session.mentorTask?.cancel()
        session.mentorTask = nil
        session.mentorGenerationID = nil
        session.isGenerating = false
        let partial = session.streamingAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        session.mentorMessages.append(CreativeAssistantMessage(
            id: session.streamingAnswerID,
            role: .assistant,
            text: partial.isEmpty
                ? "I stopped before an answer was ready. No changes were made to your project."
                : "\(partial)\n\n*Stopped early.* No changes were made to your project."
        ))
        session.streamingAnswer = ""
        session.status = "Stopped. Your timeline is unchanged."
    }

    @MainActor
    private func sendOrCancel() {
        if isCheckingSpeechLanguage {
            speechLanguageCheckTask?.cancel()
            speechLanguageCheckTask = nil
            isCheckingSpeechLanguage = false
            pendingProjectPrompt = nil
            session.status = "Speech check cancelled. No edits were made."
        } else if isPreparingSpeechLanguage {
            speechLanguageSetupTask?.cancel()
        } else if session.isGenerating {
            if session.mode == .ask {
                cancelMentorQuestion()
            } else {
                cancelProjectGeneration()
            }
        } else {
            sendCurrentMessage()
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

    @MainActor
    private func applyProjectPlan() {
        guard let plan = session.projectPlan, let request = session.projectPlanRequest,
              let preparedSource = session.projectPlanPreparedSource,
              let originalToken = session.projectPlanOriginalSnapshotToken else { return }
        do {
            try store.applyProjectEditorialPlan(
                plan, from: request, preparedSourceProject: preparedSource,
                expectedCurrentProjectToken: originalToken
            )
            session.projectPlan = nil
            session.projectPlanRequest = nil
            session.projectPlanMessageID = nil
            session.projectPlanPreparedSource = nil
            session.projectPlanOriginalSnapshotToken = nil
            session.messages.append(CreativeAssistantMessage(
                role: .assistant,
                text: "Built the project timeline as one undoable edit. Save writes this AI cut to a new project file, leaving your source project intact."
            ))
            session.status = "Project edit applied. Save As to keep the source project unchanged."
        } catch {
            session.status = "Project plan could not be applied: \(error.localizedDescription)"
        }
    }

    private func modelLabel(_ model: LocalAIModel) -> String {
        guard model.sizeBytes > 0 else { return model.name }
        return "\(model.name) · \(ByteCountFormatter.string(fromByteCount: model.sizeBytes, countStyle: .file))"
    }

    private func projectBrollDescription(_ placement: ProjectBrollPlacement) -> String {
        guard let segment = session.projectPlanRequest?.segments.first(where: { $0.id == placement.segmentID }) else {
            return "Unknown footage segment · \(placement.rationale)"
        }
        let suggestion = segment.visualSuggestion.map {
            " · Unverified local visual suggestion from \($0.modelName): \($0.summary)"
        } ?? ""
        return "\(segment.sourceName) · \(segment.semanticDescription)\(suggestion) · \(placement.rationale)"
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
