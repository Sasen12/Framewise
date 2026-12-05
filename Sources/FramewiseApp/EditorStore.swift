import AVFoundation
import AppKit
import FramewiseCore
import Observation

struct SilenceCutSuggestion: Identifiable, Hashable {
    var id: UUID { region.id }
    var region: SilenceRegion
    var timelineStartFrame: Int64
    var timelineEndFrame: Int64
    var target: SilenceDetectionTarget
    var canRippleCut: Bool
}

struct SilenceDetectionTarget: Equatable, Hashable {
    var clipID: UUID
    var assetID: UUID
    var trackID: UUID
    var sourceIn: RationalTime
    var timelineStartFrame: Int64
    var durationFrames: Int64
}

struct SpeechTranscriptionTarget: Equatable, Hashable {
    var clipID: UUID
    var assetID: UUID
    var trackID: UUID
    var sourceIn: RationalTime
    var timelineStartFrame: Int64
    var durationFrames: Int64
}

struct FillerWordCutSuggestion: Identifiable, Hashable {
    var id: UUID { match.id }
    var match: FillerWordMatch
    var timelineStartFrame: Int64
    var timelineEndFrame: Int64
    var target: SpeechTranscriptionTarget
    var canRippleCut: Bool
}

@MainActor
@Observable
final class EditorStore {
    private enum PendingProjectAction {
        case newProject
        case openProject(URL, MediaFileAccessBookmark?)
        case closeProject
    }

    private(set) var project = ProjectDocument() {
        didSet { timelineRenderRevision &+= 1 }
    }
    /// Changes only when timeline presentation data changes. Playback time is
    /// intentionally excluded so the native timeline host is not rebuilt at
    /// the playhead observer cadence.
    private(set) var timelineRenderRevision: UInt64 = 0
    private(set) var entitlement: FramewiseEntitlement
    private(set) var isInWorkspace = false
    private(set) var projectURL: URL?
    private(set) var mediaAccessMissingAssetIDs: Set<UUID> = []
    private(set) var pendingFrameRateMismatch: FrameRateMismatchSuggestion?
    private(set) var hasUnsavedChanges = false
    private(set) var selectedAssetID: UUID?
    private(set) var selectedClipID: UUID? { didSet { timelineRenderRevision &+= 1 } }
    private(set) var selectedTitleID: UUID? { didSet { timelineRenderRevision &+= 1 } }
    private(set) var selectedCaptionID: UUID? { didSet { timelineRenderRevision &+= 1 } }
    private(set) var selectedTimelineMarkerID: UUID? { didSet { timelineRenderRevision &+= 1 } }
    private(set) var transcriptAssemblySelection: Set<UUID> = []
    private(set) var transcriptAssemblyOrder: [UUID] = []
    private(set) var waveformPeaks: [UUID: [Float]] = [:] {
        didSet { timelineRenderRevision &+= 1 }
    }
    private(set) var normalizingClipID: UUID?
    private(set) var audioMeterReading = AudioMeterReading.silence
    private(set) var audioTrackMeterReadings: [UUID: AudioMeterReading] = [:]
    private(set) var colorPreviewBypassed = false
    private(set) var recoveryCandidate: ProjectDocument?
    private(set) var hasPendingProjectAction = false
    private(set) var fcpxmlExportReport: FCPXMLExportReport?
    private(set) var speechLanguages: [SpeechTranscriptionLanguage] = []
    private(set) var transcriptDraft: [TranscriptCueDraft] = []
    private(set) var transcriptTimedSpans: [TranscriptionTimedSpan] = []
    private(set) var transcriptWordsMatchDraft = false
    private(set) var fillerWordCutSuggestions: [FillerWordCutSuggestion] = []
    private(set) var isRefreshingSpeechLanguages = false
    private(set) var isInstallingSpeechLanguage = false
    private(set) var isTranscribing = false
    private(set) var speechProgress = 0.0
    private(set) var speechStatus = "Check this Mac for on-device transcription languages."
    private(set) var fillerWordStatus = "Filler suggestions use only individually timed recognition words."
    var fillerWordTerms = "um, uh, erm" {
        didSet {
            guard oldValue != fillerWordTerms else { return }
            fillerWordCutSuggestions = []
            fillerWordStatus = "Word list changed. Find specified words again to refresh suggestions."
        }
    }
    private(set) var silenceCutSuggestions: [SilenceCutSuggestion] = []
    private(set) var isDetectingSilence = false
    private(set) var silenceDetectionStatus = "Find quiet pauses in the selected clip's audio."
    var silenceThresholdDBFS = -42.0 {
        didSet {
            guard oldValue != silenceThresholdDBFS else { return }
            cancelSilenceDetection(clearSuggestions: true)
            silenceDetectionStatus = "Settings changed. Find pauses again to refresh candidates."
        }
    }
    var minimumSilenceDurationSeconds = 0.6 {
        didSet {
            guard oldValue != minimumSilenceDurationSeconds else { return }
            cancelSilenceDetection(clearSuggestions: true)
            silenceDetectionStatus = "Settings changed. Find pauses again to refresh candidates."
        }
    }
    var selectedSpeechLanguageIdentifier = "en-au"
    var playheadFrame: Int64 = 0
    var isProgramPlayheadScrubbing = false
    private(set) var sourcePlayheadSeconds = 0.0
    var status = "Ready"
    private(set) var exportProgress: Double?
    private(set) var sourcePreviewStatus = "No media selected"
    private(set) var programPreviewStatus = "No timeline clip"
    private(set) var programPreviewWarnings: [String] = []
    var errorMessage: String?
    var isBusy = false

    @ObservationIgnored let sourcePlayer = AVPlayer()
    @ObservationIgnored let programPlayer = AVPlayer()
    @ObservationIgnored private var undoHistory: [ProjectDocument] = []
    @ObservationIgnored private var redoHistory: [ProjectDocument] = []
    @ObservationIgnored private var previewTask: Task<Void, Never>?
    @ObservationIgnored private var programLoadingTask: Task<Void, Never>?
    @ObservationIgnored private var programPreviewRequestToken: UUID?
    @ObservationIgnored private var programPreviewSeekAnchorFrame: Int64?
    @ObservationIgnored private var programPreviewSeekAnchorToken: UUID?
    @ObservationIgnored private var programPreviewSeekAnchorRevision: UInt64 = 0
    @ObservationIgnored private var videoAdjustmentPreviewTask: Task<Void, Never>?
    @ObservationIgnored private var videoAdjustmentUndoSnapshot: ProjectDocument?
    @ObservationIgnored private var videoAdjustmentClipID: UUID?
    @ObservationIgnored private var videoAdjustmentWasDirty = false
    @ObservationIgnored private var colorAdjustmentPreviewTask: Task<Void, Never>?
    @ObservationIgnored private var colorAdjustmentUndoSnapshot: ProjectDocument?
    @ObservationIgnored private var colorAdjustmentClipID: UUID?
    private var copiedColorAdjustment: ColorAdjustment?
    @ObservationIgnored private var audioGainPreviewTask: Task<Void, Never>?
    @ObservationIgnored private var audioGainUndoSnapshot: ProjectDocument?
    @ObservationIgnored private var audioGainClipIDs: [UUID] = []
    @ObservationIgnored private var audioGainWasDirty = false
    @ObservationIgnored private var audioFadePreviewTask: Task<Void, Never>?
    @ObservationIgnored private var audioFadeUndoSnapshot: ProjectDocument?
    @ObservationIgnored private var audioFadeClipIDs: [UUID] = []
    @ObservationIgnored private var audioFadeWasDirty = false
    @ObservationIgnored private var audioTrackGainPreviewTask: Task<Void, Never>?
    @ObservationIgnored private var audioTrackGainUndoSnapshot: ProjectDocument?
    @ObservationIgnored private var audioTrackGainTrackID: UUID?
    @ObservationIgnored private var audioTrackGainWasDirty = false
    @ObservationIgnored private var titleStylePreviewTask: Task<Void, Never>?
    @ObservationIgnored private var titleStyleUndoSnapshot: ProjectDocument?
    @ObservationIgnored private var titleStyleID: UUID?
    @ObservationIgnored private var titleStyleWasDirty = false
    @ObservationIgnored private var captionStylePreviewTask: Task<Void, Never>?
    @ObservationIgnored private var captionStyleUndoSnapshot: ProjectDocument?
    @ObservationIgnored private var captionStyleWasDirty = false
    @ObservationIgnored private var sourceLoadingTask: Task<Void, Never>?
    @ObservationIgnored private var sourceItemStatusObservation: NSKeyValueObservation?
    @ObservationIgnored private var programItemStatusObservation: NSKeyValueObservation?
    @ObservationIgnored private var sourceItemToken: UUID?
    @ObservationIgnored private var programItemToken: UUID?
    @ObservationIgnored private var recoveryTask: Task<Void, Never>?
    @ObservationIgnored private var waveformTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var loudnessTask: Task<Void, Never>?
    @ObservationIgnored private var previewAudioMeter: AudioMeterState?
    @ObservationIgnored private var previewAudioTrackMeters: [UUID: AudioMeterState] = [:]
    @ObservationIgnored private var masterAudioGainUndoSnapshot: ProjectDocument?
    @ObservationIgnored private var masterAudioGainWasDirty = false
    @ObservationIgnored private var masterAudioGainPreviewTask: Task<Void, Never>?
    @ObservationIgnored private var timeObserverToken: Any?
    @ObservationIgnored private var sourceTimeObserverToken: Any?
    @ObservationIgnored private var pendingProjectAction: PendingProjectAction?
    @ObservationIgnored let speechTranscriptionService: any SpeechTranscriptionEngine
    @ObservationIgnored private var speechInstallTask: Task<Void, Never>?
    @ObservationIgnored private var speechTranscriptionTask: Task<Void, Never>?
    @ObservationIgnored private var speechTranscriptionTaskID: UUID?
    @ObservationIgnored private var transcriptTarget: SpeechTranscriptionTarget?
    @ObservationIgnored private var silenceDetectionTask: Task<Void, Never>?
    @ObservationIgnored private var silenceDetectionTarget: SilenceDetectionTarget?
    @ObservationIgnored private var speechLanguagesLoaded = false
    @ObservationIgnored private let mediaAccessCoordinator = ProjectMediaAccessCoordinator.shared

    var needsMediaFolderAuthorization: Bool { !mediaAccessMissingAssetIDs.isEmpty }

    func isMediaAuthorized(assetID: UUID) -> Bool {
        mediaAccessCoordinator.isAuthorized(assetID: assetID)
    }

    func mediaIsAvailable(_ asset: MediaAsset) -> Bool {
        isMediaAuthorized(assetID: asset.id) && FileManager.default.fileExists(atPath: asset.path)
    }

    var selectedAsset: MediaAsset? { project.mediaAssets.first(where: { $0.id == selectedAssetID }) }
    var selectedClip: TimelineClip? { project.clips.first(where: { $0.id == selectedClipID }) }
    var selectedTitle: TitleOverlay? { project.titles?.first(where: { $0.id == selectedTitleID }) }
    var selectedCaption: Caption? { project.captions.first(where: { $0.id == selectedCaptionID }) }
    var selectedExposure: Double {
        get { selectedClip?.colorAdjustment?.exposureEV ?? 0 }
        set { setSelectedExposure(newValue) }
    }
    var selectedContrast: Double {
        get { selectedClip?.colorAdjustment?.contrast ?? 1 }
        set { setSelectedContrast(newValue) }
    }
    var selectedSaturation: Double {
        get { selectedClip?.colorAdjustment?.saturation ?? 1 }
        set { setSelectedSaturation(newValue) }
    }
    var selectedTemperature: Double {
        get { selectedClip?.colorAdjustment?.temperature ?? 0 }
        set { setSelectedTemperature(newValue) }
    }
    var selectedTint: Double {
        get { selectedClip?.colorAdjustment?.tint ?? 0 }
        set { setSelectedTint(newValue) }
    }
    var selectedHighlightRecovery: Double {
        get { selectedClip?.colorAdjustment?.highlightRecovery ?? 0 }
        set { setSelectedHighlightRecovery(newValue) }
    }
    var selectedShadowLift: Double {
        get { selectedClip?.colorAdjustment?.shadowLift ?? 0 }
        set { setSelectedShadowLift(newValue) }
    }
    func selectedColorWheel(_ kind: ColorWheelKind) -> ColorWheelAdjustment {
        let adjustment = selectedClip?.colorAdjustment ?? ColorAdjustment()
        return switch kind {
        case .lift: adjustment.liftWheel
        case .gamma: adjustment.gammaWheel
        case .gain: adjustment.gainWheel
        case .offset: adjustment.offsetWheel
        }
    }
    func selectedColorCurve(_ channel: ColorCurveChannel) -> [ColorCurvePoint] {
        selectedClip?.colorAdjustment?.curves.points(for: channel) ?? []
    }

    func setColorPreviewBypassed(_ bypassed: Bool) {
        guard colorPreviewBypassed != bypassed else { return }
        colorPreviewBypassed = bypassed
        rebuildProgramPreview()
    }
    var canPasteColorAdjustment: Bool { copiedColorAdjustment != nil }
    var selectedScaleSliderValue: Double {
        get { log2(max(0.1, selectedClip?.videoAdjustment?.scale ?? 1)) }
        set { setSelectedScaleSliderValue(newValue) }
    }
    var selectedPositionXPercent: Double {
        get { (selectedClip?.videoAdjustment?.offsetX ?? 0) * 100 }
        set { setSelectedPositionPercent(horizontal: newValue) }
    }
    var selectedPositionYPercent: Double {
        get { (selectedClip?.videoAdjustment?.offsetY ?? 0) * 100 }
        set { setSelectedPositionPercent(vertical: newValue) }
    }
    var selectedOpacityPercent: Double {
        get { (selectedClip?.videoAdjustment?.opacity ?? 1) * 100 }
        set { setSelectedOpacityPercent(newValue) }
    }
    var selectedCropPercent: Double {
        get { (selectedClip?.videoAdjustment?.cropLeft ?? 0) * 100 }
        set { setSelectedCropPercent(newValue) }
    }
    var selectedTitleFontScale: Double {
        get { selectedTitle?.fontScale ?? 0.045 }
        set { setSelectedTitleFontScale(newValue) }
    }
    var selectedTitleVerticalPositionPercent: Double {
        get { (selectedTitle?.verticalPositionFraction ?? 0.26) * 100 }
        set { setSelectedTitleVerticalPositionPercent(newValue) }
    }
    var selectedCaptionFontScale: Double {
        get { (project.captionStyle ?? CaptionStyle()).fontScale }
        set { setCaptionFontScale(newValue) }
    }
    var selectedCaptionBottomMarginPercent: Double {
        get { (project.captionStyle ?? CaptionStyle()).bottomMarginFraction * 100 }
        set { setCaptionBottomMarginPercent(newValue) }
    }
    var selectedAudioGainDB: Double {
        get {
            guard let clip = selectedClip,
                  let audioID = audioLinkedClipIDs(for: clip).first,
                  let audioClip = project.clips.first(where: { $0.id == audioID }) else { return 0 }
            let gain = audioClip.audioGain ?? 1
            return gain <= 0 ? -60 : min(12, max(-60, 20 * log10(gain)))
        }
        set { setSelectedAudioGainDB(newValue) }
    }
    var selectedTimelineMarker: TimelineMarker? { project.markers?.first(where: { $0.id == selectedTimelineMarkerID }) }
    var canRippleCutSelectedCaption: Bool {
        guard let caption = selectedCaption else { return false }
        return EditEngine.canRippleDelete(project, from: caption.startFrame, to: caption.endFrame)
    }
    var selectedSpeechLanguage: SpeechTranscriptionLanguage? {
        speechLanguages.first(where: { $0.identifier == selectedSpeechLanguageIdentifier })
    }
    var canApplyTranscriptDraft: Bool {
        guard !transcriptDraft.isEmpty, let target = transcriptTarget,
              isCurrentTranscriptionTarget(target) else { return false }
        return project.captionTrack != nil
    }
    var selectedMediaAspectRatio: Double {
        guard let asset = selectedAsset, asset.height > 0 else { return 16.0 / 9.0 }
        return Double(asset.width) / Double(asset.height)
    }
    var programAspectRatio: Double {
        let visibleVideoTrackIDs = Set(project.tracks.filter { $0.kind == .video && !$0.isHidden }.map(\.id))
        var firstVisibleClip: TimelineClip?
        for clip in project.clips where clip.enabled && visibleVideoTrackIDs.contains(clip.trackID) {
            if firstVisibleClip == nil || clip.timelineStartFrame < firstVisibleClip!.timelineStartFrame {
                firstVisibleClip = clip
            }
        }
        guard let clip = firstVisibleClip,
              let asset = project.mediaAssets.first(where: { $0.id == clip.assetID }),
              asset.height > 0 else { return 16.0 / 9.0 }
        return Double(asset.width) / Double(asset.height)
    }
    var visibleCaption: Caption? {
        guard project.captionTrack?.isHidden != true else { return nil }
        return project.captions.first(where: { $0.startFrame <= playheadFrame && playheadFrame < $0.endFrame })
    }
    var visibleTitle: TitleOverlay? {
        let hiddenTracks = Set(project.tracks.filter { $0.kind == .titles && $0.isHidden }.map(\.id))
        return (project.titles ?? []).first(where: {
            !hiddenTracks.contains($0.trackID) && $0.startFrame <= playheadFrame && playheadFrame < $0.endFrame
        })
    }
    var canUndo: Bool { !undoHistory.isEmpty }
    var canRedo: Bool { !redoHistory.isEmpty }
    var canSplitSelectedClipAtPlayhead: Bool {
        guard let selectedClip else { return false }
        return selectedClip.timelineStartFrame < playheadFrame && playheadFrame < selectedClip.timelineEndFrame
    }
    var canJumpToPreviousMarker: Bool { (project.markers ?? []).contains { $0.frame < playheadFrame } }
    var canJumpToNextMarker: Bool { (project.markers ?? []).contains { $0.frame > playheadFrame } }

    init(
        speechTranscriptionService: any SpeechTranscriptionEngine = OnDeviceSpeechTranscriptionService(),
        entitlement: FramewiseEntitlement = .publicBeta
    ) {
        self.speechTranscriptionService = speechTranscriptionService
        self.entitlement = entitlement
        do {
            recoveryCandidate = try ProjectRecoveryRepository.load()
            isInWorkspace = recoveryCandidate != nil
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            errorMessage = "A previous recovery checkpoint could not be opened: \(message)"
        }
        timeObserverToken = programPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: TimelinePlaybackFollowPolicy.playheadUpdateInterval, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            guard time.isValid else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let programPreviewSeekAnchorFrame {
                    playheadFrame = programPreviewSeekAnchorFrame
                } else if let currentTime = try? RationalTime(programPlayer.currentTime()) {
                    playheadFrame = project.frameRate.frame(for: currentTime)
                }
                audioMeterReading = programPlayer.timeControlStatus == .playing
                    ? (previewAudioMeter?.snapshot() ?? .silence)
                    : .silence
                audioTrackMeterReadings = programPlayer.timeControlStatus == .playing
                    ? previewAudioTrackMeters.mapValues { $0.snapshot() }
                    : previewAudioTrackMeters.mapValues { _ in .silence }
            }
        }
        sourceTimeObserverToken = sourcePlayer.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: 25),
            queue: .main
        ) { [weak self] time in
            let seconds = time.seconds
            guard seconds.isFinite else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                sourcePlayheadSeconds = max(0, seconds)
            }
        }
        rebuildProgramPreview()
    }

    func newProject() {
        guard !hasUnsavedChanges else {
            pendingProjectAction = .newProject
            hasPendingProjectAction = true
            return
        }
        beginNewProject()
    }

    func closeProjectToLibrary() {
        guard !hasUnsavedChanges else {
            pendingProjectAction = .closeProject
            hasPendingProjectAction = true
            return
        }
        showProjectLibrary()
    }

    private func beginNewProject() {
        mediaAccessCoordinator.endProject(project.id)
        cancelSilenceDetection(clearSuggestions: true)
        resetTranscriptionState(clearDraft: true)
        sourcePlayer.pause()
        programPlayer.pause()
        sourcePlayer.replaceCurrentItem(with: nil)
        sourceItemStatusObservation = nil
        sourceItemToken = nil
        sourcePreviewStatus = "No media selected"
        project = ProjectDocument()
        mediaAccessMissingAssetIDs = []
        _ = mediaAccessCoordinator.beginProject(project)
        isInWorkspace = true
        previewAudioMeter = nil
        previewAudioTrackMeters = [:]
        audioTrackMeterReadings = [:]
        audioMeterReading = .silence
        loudnessTask?.cancel()
        loudnessTask = nil
        normalizingClipID = nil
        waveformTasks.values.forEach { $0.cancel() }
        waveformTasks.removeAll()
        waveformPeaks.removeAll()
        projectURL = nil
        hasUnsavedChanges = false
        selectedAssetID = nil
        sourcePlayheadSeconds = 0
        selectedClipID = nil
        selectedTitleID = nil
        selectedCaptionID = nil
        selectedTimelineMarkerID = nil
        transcriptAssemblySelection = []
        transcriptAssemblyOrder = []
        playheadFrame = 0
        undoHistory = []
        redoHistory = []
        status = "New project"
        scheduleRecoveryCheckpoint()
        rebuildProgramPreview()
    }

    func openProject(at url: URL, bookmark: MediaFileAccessBookmark? = nil) {
        endAudioTrackGainEditing()
        guard !hasUnsavedChanges else {
            pendingProjectAction = .openProject(url, bookmark)
            hasPendingProjectAction = true
            return
        }
        loadProject(at: url, bookmark: bookmark)
    }

    private func loadProject(at url: URL, bookmark: MediaFileAccessBookmark? = nil) {
        do {
            cancelSilenceDetection(clearSuggestions: true)
            resetTranscriptionState(clearDraft: true)
            let preparedProjectFile = try mediaAccessCoordinator.prepareProjectFile(url, bookmark: bookmark)
            let decodedProject = try ProjectRepository.load(from: preparedProjectFile.url)
            let access = mediaAccessCoordinator.beginProject(
                decodedProject,
                projectFileBookmark: preparedProjectFile.bookmark
            )
            var restoredProject = decodedProject
            var remappedMedia = false
            for index in restoredProject.mediaAssets.indices {
                let assetID = restoredProject.mediaAssets[index].id
                guard let authorizedURL = access.resolvedURLs[assetID] else { continue }
                if restoredProject.mediaAssets[index].path != authorizedURL.path {
                    restoredProject.mediaAssets[index].path = authorizedURL.path
                    remappedMedia = true
                }
            }
            project = restoredProject
            mediaAccessMissingAssetIDs = access.missingAssetIDs
            isInWorkspace = true
            previewAudioMeter = nil
            previewAudioTrackMeters = [:]
            audioTrackMeterReadings = [:]
            audioMeterReading = .silence
            sourcePlayer.pause()
            sourcePlayer.replaceCurrentItem(with: nil)
            sourceItemStatusObservation = nil
            sourceItemToken = nil
            sourcePreviewStatus = "No media selected"
            loudnessTask?.cancel()
            loudnessTask = nil
            normalizingClipID = nil
            waveformTasks.values.forEach { $0.cancel() }
            waveformTasks.removeAll()
            waveformPeaks.removeAll()
            projectURL = preparedProjectFile.url
            hasUnsavedChanges = remappedMedia
            selectedAssetID = project.mediaAssets.first?.id
            sourcePlayheadSeconds = 0
            if let firstAsset = project.mediaAssets.first, isMediaAuthorized(assetID: firstAsset.id) {
                loadSource(firstAsset)
            } else if !mediaAccessMissingAssetIDs.isEmpty {
                sourcePreviewStatus = "Choose the media folder to restore access"
                programPreviewStatus = "Media access required"
            }
            selectedClipID = nil
            selectedTitleID = nil
            selectedCaptionID = nil
            selectedTimelineMarkerID = nil
            transcriptAssemblySelection = []
            transcriptAssemblyOrder = []
            undoHistory = []
            redoHistory = []
            status = mediaAccessMissingAssetIDs.isEmpty
                ? "Opened \(preparedProjectFile.url.lastPathComponent)"
                : "Project opened. Select its media folder once to reconnect \(mediaAccessMissingAssetIDs.count) source item\(mediaAccessMissingAssetIDs.count == 1 ? "" : "s")."
            scheduleRecoveryCheckpoint()
            if mediaAccessMissingAssetIDs.isEmpty { rebuildProgramPreview() }
        } catch {
            present(error)
        }
    }

    @discardableResult
    func saveProject(to url: URL? = nil) -> Bool {
        endAudioTrackGainEditing()
        let destination = url ?? projectURL
        guard let destination else {
            status = "Choose a project location to save"
            return false
        }
        do {
            try ProjectRepository.save(project, to: destination)
            if let preparedProjectFile = try? mediaAccessCoordinator.prepareSelectedFile(destination) {
                mediaAccessCoordinator.persistProjectFile(preparedProjectFile, projectID: project.id)
                projectURL = preparedProjectFile.url
            } else {
                projectURL = destination
            }
            hasUnsavedChanges = false
            recoveryTask?.cancel()
            try? ProjectRecoveryRepository.discard()
            recoveryCandidate = nil
            status = "Saved \(destination.lastPathComponent)"
            continuePendingProjectAction()
            return true
        } catch {
            present(error)
            return false
        }
    }

    func discardPendingProjectChanges() {
        guard let action = pendingProjectAction else { return }
        do {
            recoveryTask?.cancel()
            try ProjectRecoveryRepository.discard()
            recoveryCandidate = nil
            hasUnsavedChanges = false
            pendingProjectAction = nil
            hasPendingProjectAction = false
            perform(action)
        } catch {
            present(error)
        }
    }

    func cancelPendingProjectAction() {
        pendingProjectAction = nil
        hasPendingProjectAction = false
    }

    func importMedia(_ urls: [URL]) async {
        isBusy = true
        defer { isBusy = false }
        for url in urls {
            guard !project.mediaAssets.contains(where: { URL(fileURLWithPath: $0.path).standardizedFileURL == url.standardizedFileURL }) else {
                continue
            }
            do {
                let prepared = try mediaAccessCoordinator.prepareSelectedFile(url)
                let media = try await MediaImporter.inspect(prepared.url)
                let shouldCheckFirstVideoRate = FrameRateImportPolicy.shouldEvaluateFirstVideo(media, in: project)
                let rateSuggestion = shouldCheckFirstVideoRate ? FrameRateImportPolicy.suggestion(for: media, in: project) : nil
                if shouldCheckFirstVideoRate {
                    // Persist this in the undo snapshot so undoing an import cannot
                    // cause the same first-video prompt to appear again.
                    project.firstVideoFrameRateCheckCompleted = true
                }
                commit { $0.mediaAssets.append(media) }
                mediaAccessCoordinator.persistSelectedFile(prepared, assetID: media.id, projectID: project.id)
                mediaAccessMissingAssetIDs.remove(media.id)
                if let rateSuggestion { pendingFrameRateMismatch = rateSuggestion }
                selectedAssetID = media.id
                selectedClipID = nil
                selectedTitleID = nil
                selectedCaptionID = nil
                selectedTimelineMarkerID = nil
                loadSource(media)
                status = "Imported \(media.name)"
            } catch {
                present(error)
            }
        }
    }

    func resolveFrameRateMismatch(matchSource: Bool) {
        guard let prompt = pendingFrameRateMismatch else { return }
        pendingFrameRateMismatch = nil
        guard matchSource else {
            status = "Kept project at \(prompt.projectRate.displayName)"
            return
        }
        guard prompt.canMatch,
              project.id == prompt.projectID,
              FrameRateImportPolicy.isUnedited(project) else {
            status = "Project frame rate was not changed because the sequence is no longer empty"
            return
        }
        commit { $0.frameRate = prompt.sourceRate }
        rebuildProgramPreview()
        status = "Project matched to \(prompt.sourceRate.displayName)"
    }

    func dismissFrameRateMismatch() {
        pendingFrameRateMismatch = nil
    }

    func relinkMedia(_ media: MediaAsset, to url: URL) async {
        isBusy = true
        defer { isBusy = false }
        do {
            let prepared = try mediaAccessCoordinator.prepareSelectedFile(url)
            var replacement = try await MediaImporter.inspect(prepared.url)
            replacement.id = media.id
            var updated = project
            guard let index = updated.mediaAssets.firstIndex(where: { $0.id == media.id }) else {
                status = "This media item is no longer in the project"
                return
            }
            updated.mediaAssets[index] = replacement
            for clip in updated.clips where clip.assetID == media.id {
                let sourceEnd = clip.sourceIn.adding(updated.frameRate.time(forFrame: clip.durationFrames))
                guard CMTimeCompare(sourceEnd.cmTime, replacement.duration.cmTime) <= 0 else {
                    present(MediaServiceError.rangeExceedsMedia(replacement.name))
                    return
                }
            }
                let hasVideoClips = updated.clips.contains { clip in
                    clip.assetID == media.id && updated.tracks.first(where: { $0.id == clip.trackID })?.kind == .video
                }
                if hasVideoClips, replacement.width == 0 || replacement.height == 0 {
                    present(MediaServiceError.noVideoTrack(replacement.name))
                    return
                }
            try EditEngine.validate(updated)
            commit { $0 = updated }
            mediaAccessCoordinator.persistSelectedFile(prepared, assetID: media.id, projectID: project.id)
            mediaAccessMissingAssetIDs.remove(media.id)
            TimelineThumbnailRepository.shared.invalidate(path: media.path)
            if replacement.path != media.path {
                TimelineThumbnailRepository.shared.invalidate(path: replacement.path)
            }
            waveformPeaks.removeValue(forKey: media.id)
            requestWaveform(for: replacement)
            if selectedAssetID == media.id { loadSource(replacement) }
            rebuildProgramPreview()
            status = "Relinked to \(replacement.name)"
        } catch {
            present(error)
        }
    }

    func authorizeMediaFolder(at folderURL: URL) async {
        guard !project.mediaAssets.isEmpty else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            let access = try await mediaAccessCoordinator.authorizeFolder(folderURL, for: project)
            var updated = project
            var changedPaths = false
            for index in updated.mediaAssets.indices {
                let id = updated.mediaAssets[index].id
                guard let url = access.resolvedURLs[id] else { continue }
                if updated.mediaAssets[index].path != url.path {
                    updated.mediaAssets[index].path = url.path
                    changedPaths = true
                }
            }
            if changedPaths {
                commit { $0.mediaAssets = updated.mediaAssets }
                for asset in updated.mediaAssets {
                    TimelineThumbnailRepository.shared.invalidate(path: asset.path)
                    if isMediaAuthorized(assetID: asset.id) { requestWaveform(for: asset) }
                }
            }
            mediaAccessMissingAssetIDs = access.missingAssetIDs
            if let selectedAsset, isMediaAuthorized(assetID: selectedAsset.id) {
                loadSource(selectedAsset)
            }
            if mediaAccessMissingAssetIDs.isEmpty {
                status = "Media folder access restored for all project sources."
                rebuildProgramPreview()
            } else {
                status = "Connected \(project.mediaAssets.count - mediaAccessMissingAssetIDs.count) of \(project.mediaAssets.count) sources. Choose a folder containing the remaining media or relink them individually."
                programPreviewStatus = "Some source media needs relinking"
            }
        } catch {
            status = "Framewise couldn't access that folder. Choose the folder again or relink the affected files."
            errorMessage = status
        }
    }

    func selectAsset(_ asset: MediaAsset) {
        endSelectedTitleStyleEditing()
        endCaptionStyleEditing()
        if isTranscribing { cancelTranscription() }
        cancelSilenceDetection(clearSuggestions: true)
        invalidateFillerWordSuggestions()
        selectedAssetID = asset.id
        selectedClipID = nil
        selectedTitleID = nil
        selectedCaptionID = nil
        selectedTimelineMarkerID = nil
        loadSource(asset)
    }

    func retrySourcePreview() {
        guard let selectedAsset else { return }
        let time = RationalTime(value: Int64((sourcePlayheadSeconds * 600).rounded()), timescale: 600)
        loadSource(selectedAsset, at: time)
    }

    func retryProgramPreview() {
        guard !project.clips.isEmpty else { return }
        rebuildProgramPreview()
    }

    func selectClip(_ clip: TimelineClip, seekingTimelineToStart: Bool = true) {
        endSelectedTitleStyleEditing()
        endCaptionStyleEditing()
        if isTranscribing && selectedClipID != clip.id { cancelTranscription() }
        cancelSilenceDetection(clearSuggestions: true)
        if selectedClipID != clip.id { invalidateFillerWordSuggestions() }
        selectedClipID = clip.id
        selectedTitleID = nil
        selectedCaptionID = nil
        selectedTimelineMarkerID = nil
        if let asset = project.mediaAssets.first(where: { $0.id == clip.assetID }) {
            selectedAssetID = asset.id
            loadSource(asset, at: clip.sourceIn)
        }
        if seekingTimelineToStart {
            playheadFrame = clip.timelineStartFrame
            seekProgram(to: playheadFrame)
        }
    }

    func addSelectedMediaToTimeline() {
        guard let asset = selectedAsset else { return }
        let track = asset.width > 0 && asset.height > 0 ? project.videoTrack : project.audioTrack
        guard let track else { return }
        addMediaToTimeline(assetID: asset.id, trackID: track.id, at: project.durationFrames)
    }

    func addMediaToTimeline(assetID: UUID, trackID: UUID, at proposedFrame: Int64) {
        guard let asset = project.mediaAssets.first(where: { $0.id == assetID }),
              let track = project.tracks.first(where: { $0.id == trackID }),
              track.kind == .video || track.kind == .audio else { return }
        let start = max(0, proposedFrame)
        let duration = max(1, project.frameRate.frame(for: asset.duration))
        var linkedAudioTrack: TimelineTrack?
        if track.kind == .video {
            let videoNumber = Int(track.name.dropFirst()) ?? 1
            linkedAudioTrack = project.tracks.first(where: { $0.name == "A\(videoNumber)" })
                ?? TimelineTrack(name: "A\(videoNumber)", kind: .audio)
        }
        let groupID = linkedAudioTrack == nil ? nil : UUID()
        let clip = TimelineClip(
            assetID: asset.id,
            trackID: track.id,
            timelineStartFrame: start,
            durationFrames: duration,
            linkedGroupID: groupID
        )
        var linkedAudio: TimelineClip?
        if let audioTrack = linkedAudioTrack {
            linkedAudio = TimelineClip(
                assetID: asset.id,
                trackID: audioTrack.id,
                timelineStartFrame: start,
                durationFrames: duration,
                linkedGroupID: groupID
            )
        }
        commit {
            if let linkedAudioTrack, !$0.tracks.contains(where: { $0.id == linkedAudioTrack.id }) {
                if let captionsIndex = $0.tracks.firstIndex(where: { $0.kind == .captions }) {
                    $0.tracks.insert(linkedAudioTrack, at: captionsIndex)
                } else {
                    $0.tracks.append(linkedAudioTrack)
                }
            }
            $0.clips.append(clip)
            if let linkedAudio { $0.clips.append(linkedAudio) }
        }
        selectedAssetID = asset.id
        selectedClipID = clip.id
        selectedTitleID = nil
        selectedCaptionID = nil
        selectedTimelineMarkerID = nil
        requestWaveform(for: asset)
        playheadFrame = start
        rebuildProgramPreview()
        status = "Added \(asset.name) to \(track.name)"
    }

    func addTrack(kind: TimelineTrack.Kind) {
        guard kind != .captions, !(kind == .titles && project.titleTrack != nil) else { return }
        let prefix: String
        switch kind {
        case .video: prefix = "V"
        case .audio: prefix = "A"
        case .titles: prefix = "T"
        case .captions: return
        }
        let number = project.tracks.filter { $0.kind == kind }.count + 1
        let track = TimelineTrack(name: "\(prefix)\(number)", kind: kind)
        commit { document in
            if kind == .video || kind == .titles,
               let firstAudioIndex = document.tracks.firstIndex(where: { $0.kind == .audio }) {
                document.tracks.insert(track, at: firstAudioIndex)
            } else {
                document.tracks.append(track)
            }
        }
        status = "Added \(track.name)"
    }

    func addTitle() {
        guard project.clips.contains(where: { clip in
            project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video
        }) else {
            status = "Add a video clip before creating a title"
            return
        }
        guard let videoEnd = project.clips
            .filter({ clip in project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video })
            .map(\.timelineEndFrame).max(), videoEnd > 0 else { return }
        let duration = max(1, Int64((project.frameRate.framesPerSecond * 4).rounded()))
        let start = min(max(0, playheadFrame), max(0, videoEnd - 1))
        var insertedTitle: TitleOverlay?
        commit { document in
            insertedTitle = document.insertTitle(startFrame: start, endFrame: min(videoEnd, start + duration))
        }
        guard let title = insertedTitle else { return }
        selectedAssetID = nil
        selectedClipID = nil
        selectedCaptionID = nil
        selectedTimelineMarkerID = nil
        selectedTitleID = title.id
        playheadFrame = start
        rebuildProgramPreview()
        status = "Added title"
    }

    func selectTitle(_ title: TitleOverlay) {
        endSelectedTitleStyleEditing()
        endCaptionStyleEditing()
        selectedTitleID = title.id
        selectedClipID = nil
        selectedAssetID = nil
        selectedCaptionID = nil
        selectedTimelineMarkerID = nil
        playheadFrame = title.startFrame
        seekProgram(to: playheadFrame)
    }

    func moveTitle(_ titleID: UUID, to proposedStartFrame: Int64, on trackID: UUID? = nil) {
        guard var titles = project.titles,
              let index = titles.firstIndex(where: { $0.id == titleID }) else { return }
        let title = titles[index]
        let duration = title.endFrame - title.startFrame
        let destinationTrackID = trackID ?? title.trackID
        guard project.tracks.first(where: { $0.id == destinationTrackID })?.kind == .titles else { return }
        let videoEnd = project.clips
            .filter { clip in project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video }
            .map(\.timelineEndFrame).max() ?? 0
        guard videoEnd >= duration else { return }
        titles[index].trackID = destinationTrackID
        titles[index].startFrame = min(max(0, proposedStartFrame), videoEnd - duration)
        titles[index].endFrame = titles[index].startFrame + duration
        commit { $0.titles = titles }
        selectedTitleID = titleID
        rebuildProgramPreview()
    }

    func resizeTitle(_ titleID: UUID, edge: ClipTrimEdge, by frameDelta: Int64) {
        guard var titles = project.titles,
              let index = titles.firstIndex(where: { $0.id == titleID }) else { return }
        let videoEnd = project.clips
            .filter { clip in project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video }
            .map(\.timelineEndFrame).max() ?? 0
        guard videoEnd > 0 else { return }
        switch edge {
        case .start:
            titles[index].startFrame = min(titles[index].endFrame - 1, max(0, titles[index].startFrame + frameDelta))
        case .end:
            titles[index].endFrame = min(videoEnd, max(titles[index].startFrame + 1, titles[index].endFrame + frameDelta))
        }
        commit { $0.titles = titles }
        rebuildProgramPreview()
    }

    func updateSelectedTitleText(_ text: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let selectedTitleID,
              var titles = project.titles,
              let index = titles.firstIndex(where: { $0.id == selectedTitleID }) else { return }
        titles[index].text = text
        commit { $0.titles = titles }
        rebuildProgramPreview()
    }

    func beginSelectedTitleStyleEditing() {
        guard let title = selectedTitle else { return }
        if titleStyleID == title.id, titleStyleUndoSnapshot != nil { return }
        endSelectedTitleStyleEditing()
        titleStyleUndoSnapshot = project
        titleStyleID = title.id
        titleStyleWasDirty = hasUnsavedChanges
    }

    func setSelectedTitleFontScale(_ value: Double) {
        guard value.isFinite else { return }
        editSelectedTitleStyle { $0.fontScale = min(0.2, max(0.025, value)) }
    }

    func setSelectedTitleVerticalPositionPercent(_ value: Double) {
        guard value.isFinite else { return }
        editSelectedTitleStyle { $0.verticalPositionFraction = min(0.9, max(0.1, value / 100)) }
    }

    func endSelectedTitleStyleEditing() {
        guard let snapshot = titleStyleUndoSnapshot,
              let titleID = titleStyleID else { return }
        titleStyleUndoSnapshot = nil
        titleStyleID = nil
        titleStylePreviewTask?.cancel()
        titleStylePreviewTask = nil

        let previous = snapshot.titles?.first(where: { $0.id == titleID })
        let current = project.titles?.first(where: { $0.id == titleID })
        guard previous?.fontScale != current?.fontScale
                || previous?.verticalPositionFraction != current?.verticalPositionFraction else {
            project = snapshot
            hasUnsavedChanges = titleStyleWasDirty
            titleStyleWasDirty = false
            rebuildProgramPreview()
            return
        }

        titleStyleWasDirty = false
        undoHistory.append(snapshot)
        if undoHistory.count > 100 { undoHistory.removeFirst() }
        redoHistory.removeAll()
        project.modifiedAt = Date()
        hasUnsavedChanges = true
        scheduleRecoveryCheckpoint()
        rebuildProgramPreview()
        status = "Adjusted title style"
    }

    private func editSelectedTitleStyle(_ edit: (inout TitleOverlay) -> Void) {
        guard let title = selectedTitle else { return }
        if titleStyleUndoSnapshot == nil || titleStyleID != title.id {
            beginSelectedTitleStyleEditing()
        }
        guard titleStyleID == title.id,
              var titles = project.titles,
              let index = titles.firstIndex(where: { $0.id == title.id }) else { return }
        edit(&titles[index])
        project.titles = titles
        hasUnsavedChanges = true
        titleStylePreviewTask?.cancel()
        titleStylePreviewTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled, let self else { return }
            self.rebuildProgramPreview()
        }
    }

    func setSelectedTitleFontName(_ fontName: String) {
        guard let selectedTitleID, var titles = project.titles,
              let index = titles.firstIndex(where: { $0.id == selectedTitleID }) else { return }
        titles[index].fontName = fontName
        commit { $0.titles = titles }
        rebuildProgramPreview()
    }

    func setSelectedTitleForeground(_ color: RGBAColor) {
        guard let selectedTitleID, var titles = project.titles,
              let index = titles.firstIndex(where: { $0.id == selectedTitleID }) else { return }
        titles[index].foreground = color
        commit { $0.titles = titles }
        rebuildProgramPreview()
    }

    func setSelectedTitleBackground(_ color: RGBAColor) {
        guard let selectedTitleID, var titles = project.titles,
              let index = titles.firstIndex(where: { $0.id == selectedTitleID }) else { return }
        titles[index].background = RGBAColor(red: color.red, green: color.green, blue: color.blue, alpha: 0.72)
        commit { $0.titles = titles }
        rebuildProgramPreview()
    }

    func toggleSelectedTitleBackplate() {
        guard let selectedTitleID, var titles = project.titles,
              let index = titles.firstIndex(where: { $0.id == selectedTitleID }) else { return }
        titles[index].background.alpha = titles[index].background.alpha > 0 ? 0 : 0.72
        commit { $0.titles = titles }
        rebuildProgramPreview()
    }

    func deleteSelectedTitle() {
        guard let selectedTitleID, var titles = project.titles else { return }
        titles.removeAll(where: { $0.id == selectedTitleID })
        commit { $0.titles = titles }
        self.selectedTitleID = nil
        rebuildProgramPreview()
    }

    func toggleTrackMuted(_ trackID: UUID) {
        commit { document in
            guard let index = document.tracks.firstIndex(where: { $0.id == trackID }) else { return }
            document.tracks[index].isMuted.toggle()
        }
        rebuildProgramPreview()
    }

    func toggleTrackSolo(_ trackID: UUID) {
        guard project.tracks.first(where: { $0.id == trackID })?.kind == .audio else { return }
        commit { document in
            guard let index = document.tracks.firstIndex(where: { $0.id == trackID }) else { return }
            document.tracks[index].isSoloed.toggle()
        }
        rebuildProgramPreview()
        status = project.tracks.first(where: { $0.id == trackID })?.isSoloed == true
            ? "Soloed audio track"
            : "Track solo off"
    }

    func beginAudioTrackGainEditing(_ trackID: UUID) {
        guard project.tracks.first(where: { $0.id == trackID })?.kind == .audio,
              audioTrackGainUndoSnapshot == nil else { return }
        audioTrackGainUndoSnapshot = project
        audioTrackGainTrackID = trackID
        audioTrackGainWasDirty = hasUnsavedChanges
    }

    func setAudioTrackGainDB(_ decibels: Double, for trackID: UUID) {
        guard decibels.isFinite,
              project.tracks.first(where: { $0.id == trackID })?.kind == .audio else { return }
        if audioTrackGainUndoSnapshot == nil || audioTrackGainTrackID != trackID {
            endAudioTrackGainEditing()
            beginAudioTrackGainEditing(trackID)
        }
        guard audioTrackGainUndoSnapshot != nil,
              let index = project.tracks.firstIndex(where: { $0.id == trackID }) else { return }
        let boundedDB = min(12, max(-60, decibels))
        guard abs(project.tracks[index].audioGainDB - boundedDB) > 0.000_1 else { return }
        var updated = project
        updated.tracks[index].audioGainDB = boundedDB
        project = updated
        hasUnsavedChanges = true
        audioTrackGainPreviewTask?.cancel()
        audioTrackGainPreviewTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled, let self else { return }
            self.rebuildProgramPreview()
        }
    }

    func setAudioTrackPan(_ value: Double, for trackID: UUID) {
        guard value.isFinite else { return }
        editAudioTrackMix(trackID) { $0.audioPan = min(1, max(-1, value)) }
    }

    func setAudioTrackEQ(_ value: Double, band: AudioEQBand, for trackID: UUID) {
        guard value.isFinite else { return }
        editAudioTrackMix(trackID) { track in
            let bounded = min(12, max(-12, value))
            switch band {
            case .low: track.audioLowEQDB = bounded
            case .mid: track.audioMidEQDB = bounded
            case .high: track.audioHighEQDB = bounded
            }
        }
    }

    func setAudioTrackCompressorThreshold(_ value: Double, for trackID: UUID) {
        guard value.isFinite else { return }
        editAudioTrackMix(trackID) { $0.audioCompressorThresholdDB = min(0, max(-60, value)) }
    }

    func setAudioTrackCompressorRatio(_ value: Double, for trackID: UUID) {
        guard value.isFinite else { return }
        editAudioTrackMix(trackID) { $0.audioCompressorRatio = min(12, max(1, value)) }
    }

    var masterAudioGainDB: Double { project.masterAudioGainDB ?? 0 }

    func beginMasterAudioGainEditing() {
        guard masterAudioGainUndoSnapshot == nil else { return }
        masterAudioGainUndoSnapshot = project
        masterAudioGainWasDirty = hasUnsavedChanges
    }

    func setMasterAudioGainDB(_ value: Double) {
        guard value.isFinite else { return }
        if masterAudioGainUndoSnapshot == nil { beginMasterAudioGainEditing() }
        let bounded = min(12, max(-60, value))
        guard abs((project.masterAudioGainDB ?? 0) - bounded) > 0.0001 else { return }
        var updated = project
        updated.masterAudioGainDB = bounded
        project = updated
        hasUnsavedChanges = true
        masterAudioGainPreviewTask?.cancel()
        masterAudioGainPreviewTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled, let self else { return }
            self.rebuildProgramPreview()
        }
    }

    func endMasterAudioGainEditing() {
        guard let snapshot = masterAudioGainUndoSnapshot else { return }
        let wasDirty = masterAudioGainWasDirty
        masterAudioGainUndoSnapshot = nil
        masterAudioGainWasDirty = false
        masterAudioGainPreviewTask?.cancel()
        masterAudioGainPreviewTask = nil
        guard abs((snapshot.masterAudioGainDB ?? 0) - (project.masterAudioGainDB ?? 0)) > 0.0001 else {
            project = snapshot
            hasUnsavedChanges = wasDirty
            rebuildProgramPreview()
            return
        }
        undoHistory.append(snapshot)
        if undoHistory.count > 100 { undoHistory.removeFirst() }
        redoHistory.removeAll()
        project.modifiedAt = Date()
        hasUnsavedChanges = true
        scheduleRecoveryCheckpoint()
        rebuildProgramPreview()
        status = "Adjusted master output"
    }

    private func editAudioTrackMix(_ trackID: UUID, _ edit: (inout TimelineTrack) -> Void) {
        guard project.tracks.first(where: { $0.id == trackID })?.kind == .audio else { return }
        if audioTrackGainUndoSnapshot == nil || audioTrackGainTrackID != trackID {
            endAudioTrackGainEditing()
            beginAudioTrackGainEditing(trackID)
        }
        guard audioTrackGainUndoSnapshot != nil,
              let index = project.tracks.firstIndex(where: { $0.id == trackID }) else { return }
        var updated = project
        edit(&updated.tracks[index])
        project = updated
        hasUnsavedChanges = true
        audioTrackGainPreviewTask?.cancel()
        audioTrackGainPreviewTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled, let self else { return }
            self.rebuildProgramPreview()
        }
    }

    func endAudioTrackGainEditing() {
        guard let snapshot = audioTrackGainUndoSnapshot,
              let trackID = audioTrackGainTrackID else { return }
        let wasDirty = audioTrackGainWasDirty
        audioTrackGainUndoSnapshot = nil
        audioTrackGainTrackID = nil
        audioTrackGainWasDirty = false
        audioTrackGainPreviewTask?.cancel()
        audioTrackGainPreviewTask = nil
        let previous = snapshot.tracks.first(where: { $0.id == trackID })
        let current = project.tracks.first(where: { $0.id == trackID })
        guard previous != current else {
            project = snapshot
            hasUnsavedChanges = wasDirty
            rebuildProgramPreview()
            return
        }
        undoHistory.append(snapshot)
        if undoHistory.count > 100 { undoHistory.removeFirst() }
        redoHistory.removeAll()
        project.modifiedAt = Date()
        hasUnsavedChanges = true
        scheduleRecoveryCheckpoint()
        rebuildProgramPreview()
        status = "Adjusted track mix"
    }

    func toggleTrackHidden(_ trackID: UUID) {
        commit { document in
            guard let index = document.tracks.firstIndex(where: { $0.id == trackID }) else { return }
            document.tracks[index].isHidden.toggle()
        }
        rebuildProgramPreview()
    }

    func moveClip(_ clipID: UUID, by frameDelta: Int64, toTrackID: UUID? = nil, snapping: Bool = true, toleranceFrames: Int64 = 0) {
        guard let clip = project.clips.first(where: { $0.id == clipID }) else { return }
        let targetTrackID = toTrackID ?? clip.trackID
        do {
            var updated = project
            let moved = try EditEngine.move(
                clip,
                to: max(0, clip.timelineStartFrame + frameDelta),
                on: targetTrackID,
                in: project,
                snapToleranceFrames: toleranceFrames,
                snapping: snapping,
                playheadFrame: playheadFrame
            )
            let linkedIDs = linkedClipIDs(for: clip)
            for id in linkedIDs {
                guard let index = updated.clips.firstIndex(where: { $0.id == id }) else { continue }
                if id == clip.id {
                    updated.clips[index] = moved
                } else {
                    updated.clips[index].timelineStartFrame = moved.timelineStartFrame
                }
            }
            try EditEngine.validate(updated)
            commit { $0 = updated }
            selectedClipID = clipID
            rebuildProgramPreview()
            status = "Moved clip to frame \(moved.timelineStartFrame)"
        } catch {
            present(error)
        }
    }

    func trimClip(_ clipID: UUID, edge: ClipTrimEdge, by frameDelta: Int64) {
        guard let clip = project.clips.first(where: { $0.id == clipID }) else { return }
        let ids = linkedClipIDs(for: clip)
        var updated = project
        do {
            for id in ids {
                guard let index = updated.clips.firstIndex(where: { $0.id == id }) else { continue }
                switch edge {
                case .start:
                    updated.clips[index] = try EditEngine.trimStart(
                        updated.clips[index],
                        to: updated.clips[index].timelineStartFrame + frameDelta,
                        frameRate: project.frameRate
                    )
                case .end:
                    updated.clips[index] = try EditEngine.trimEnd(
                        updated.clips[index],
                        to: updated.clips[index].timelineEndFrame + frameDelta
                    )
                }
            }
            try EditEngine.validate(updated)
            commit { $0 = updated }
            selectedClipID = clipID
            rebuildProgramPreview()
            status = edge == .start ? "Trimmed clip start" : "Trimmed clip end"
        } catch {
            present(error)
        }
    }

    enum ClipTrimEdge { case start, end }
    enum ClipFadeTarget: Equatable { case video, audio }

    func adjustSelectedScale(by factor: Double) {
        guard let clip = selectedClip, project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video else { return }
        commit { document in
            guard let index = document.clips.firstIndex(where: { $0.id == clip.id }) else { return }
            var adjustment = document.clips[index].videoAdjustment ?? VideoAdjustment()
            adjustment.scale = min(10, max(0.1, adjustment.scale * factor))
            document.clips[index].videoAdjustment = adjustment
        }
        rebuildProgramPreview()
    }

    func adjustSelectedOpacity(by delta: Double) {
        guard let clip = selectedClip, project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video else { return }
        commit { document in
            guard let index = document.clips.firstIndex(where: { $0.id == clip.id }) else { return }
            var adjustment = document.clips[index].videoAdjustment ?? VideoAdjustment()
            adjustment.opacity = min(1, max(0, adjustment.opacity + delta))
            document.clips[index].videoAdjustment = adjustment
        }
        rebuildProgramPreview()
    }

    func centerSelectedVideo() {
        guard let clip = selectedClip, project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video else { return }
        commit { document in
            guard let index = document.clips.firstIndex(where: { $0.id == clip.id }) else { return }
            var adjustment = document.clips[index].videoAdjustment ?? VideoAdjustment()
            adjustment.offsetX = 0
            adjustment.offsetY = 0
            document.clips[index].videoAdjustment = adjustment
        }
        rebuildProgramPreview()
    }

    func adjustSelectedPosition(horizontal: Double = 0, vertical: Double = 0) {
        guard let clip = selectedClip, project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video else { return }
        commit { document in
            guard let index = document.clips.firstIndex(where: { $0.id == clip.id }) else { return }
            var adjustment = document.clips[index].videoAdjustment ?? VideoAdjustment()
            adjustment.offsetX = min(2, max(-2, adjustment.offsetX + horizontal))
            adjustment.offsetY = min(2, max(-2, adjustment.offsetY + vertical))
            document.clips[index].videoAdjustment = adjustment
        }
        rebuildProgramPreview()
    }

    func beginSelectedVideoAdjustmentEditing() {
        guard let clip = selectedClip,
              project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video else { return }
        if videoAdjustmentClipID == clip.id, videoAdjustmentUndoSnapshot != nil { return }
        endSelectedVideoAdjustmentEditing()
        cancelSilenceDetection(clearSuggestions: true)
        invalidateFillerWordSuggestions()
        videoAdjustmentUndoSnapshot = project
        videoAdjustmentClipID = clip.id
        videoAdjustmentWasDirty = hasUnsavedChanges
    }

    func setSelectedScaleSliderValue(_ value: Double) {
        guard value.isFinite else { return }
        editSelectedVideoAdjustment { $0.scale = min(10, max(0.1, pow(2, value))) }
    }

    func setSelectedPositionPercent(horizontal: Double? = nil, vertical: Double? = nil) {
        guard horizontal?.isFinite != false, vertical?.isFinite != false else { return }
        editSelectedVideoAdjustment { adjustment in
            if let horizontal { adjustment.offsetX = min(2, max(-2, horizontal / 100)) }
            if let vertical { adjustment.offsetY = min(2, max(-2, vertical / 100)) }
        }
    }

    func setSelectedOpacityPercent(_ value: Double) {
        guard value.isFinite else { return }
        editSelectedVideoAdjustment { $0.opacity = min(1, max(0, value / 100)) }
    }

    func setSelectedCropPercent(_ value: Double) {
        guard value.isFinite else { return }
        let crop = min(0.45, max(0, value / 100))
        editSelectedVideoAdjustment {
            $0.cropLeft = crop
            $0.cropRight = crop
            $0.cropTop = crop
            $0.cropBottom = crop
        }
    }

    func endSelectedVideoAdjustmentEditing() {
        guard let snapshot = videoAdjustmentUndoSnapshot,
              let clipID = videoAdjustmentClipID else { return }
        videoAdjustmentUndoSnapshot = nil
        videoAdjustmentClipID = nil
        videoAdjustmentPreviewTask?.cancel()
        videoAdjustmentPreviewTask = nil

        let previous = snapshot.clips.first(where: { $0.id == clipID })?.videoAdjustment
        let current = project.clips.first(where: { $0.id == clipID })?.videoAdjustment
        guard previous != current else {
            project = snapshot
            hasUnsavedChanges = videoAdjustmentWasDirty
            videoAdjustmentWasDirty = false
            rebuildProgramPreview()
            return
        }

        videoAdjustmentWasDirty = false
        undoHistory.append(snapshot)
        if undoHistory.count > 100 { undoHistory.removeFirst() }
        redoHistory.removeAll()
        project.modifiedAt = Date()
        hasUnsavedChanges = true
        scheduleRecoveryCheckpoint()
        rebuildProgramPreview()
        status = "Adjusted clip transform"
    }

    private func editSelectedVideoAdjustment(_ edit: (inout VideoAdjustment) -> Void) {
        guard let clip = selectedClip,
              project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video else { return }
        if videoAdjustmentUndoSnapshot == nil || videoAdjustmentClipID != clip.id {
            beginSelectedVideoAdjustmentEditing()
        }
        guard videoAdjustmentClipID == clip.id else { return }
        var updated = project
        guard let index = updated.clips.firstIndex(where: { $0.id == clip.id }) else { return }
        var adjustment = updated.clips[index].videoAdjustment ?? VideoAdjustment()
        edit(&adjustment)
        updated.clips[index].videoAdjustment = adjustment
        project = updated
        hasUnsavedChanges = true
        videoAdjustmentPreviewTask?.cancel()
        videoAdjustmentPreviewTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled, let self else { return }
            self.rebuildProgramPreview()
        }
    }

    func beginSelectedColorAdjustmentEditing() {
        guard let clip = selectedClip,
              project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video,
              colorAdjustmentUndoSnapshot == nil else { return }
        cancelSilenceDetection(clearSuggestions: true)
        invalidateFillerWordSuggestions()
        colorAdjustmentUndoSnapshot = project
        colorAdjustmentClipID = clip.id
    }

    func setSelectedExposure(_ value: Double) {
        editSelectedColorAdjustment { $0.exposureEV = min(2, max(-2, value)) }
    }

    func setSelectedContrast(_ value: Double) {
        editSelectedColorAdjustment { $0.contrast = min(1.5, max(0.5, value)) }
    }

    func setSelectedSaturation(_ value: Double) {
        editSelectedColorAdjustment { $0.saturation = min(2, max(0, value)) }
    }

    func setSelectedTemperature(_ value: Double) {
        editSelectedColorAdjustment { $0.temperature = min(2_500, max(-2_500, value)) }
    }

    func setSelectedTint(_ value: Double) {
        editSelectedColorAdjustment { $0.tint = min(100, max(-100, value)) }
    }

    func setSelectedHighlightRecovery(_ value: Double) {
        editSelectedColorAdjustment { $0.highlightRecovery = min(1, max(0, value)) }
    }

    func setSelectedShadowLift(_ value: Double) {
        editSelectedColorAdjustment { $0.shadowLift = min(1, max(0, value)) }
    }

    func setSelectedColorWheel(_ kind: ColorWheelKind, value: ColorWheelAdjustment) {
        let bounded = ColorWheelAdjustment(
            x: min(1, max(-1, value.x)),
            y: min(1, max(-1, value.y)),
            luminance: min(1, max(-1, value.luminance))
        )
        editSelectedColorAdjustment { adjustment in
            switch kind {
            case .lift: adjustment.liftWheel = bounded
            case .gamma: adjustment.gammaWheel = bounded
            case .gain: adjustment.gainWheel = bounded
            case .offset: adjustment.offsetWheel = bounded
            }
        }
    }

    func setSelectedColorCurve(_ channel: ColorCurveChannel, points: [ColorCurvePoint]) {
        guard points.isEmpty || ((2...12).contains(points.count)
            && points.allSatisfy({ $0.x.isFinite && $0.y.isFinite && (0...1).contains($0.x) && (0...1).contains($0.y) })
            && zip(points, points.dropFirst()).allSatisfy({ pair in pair.0.x < pair.1.x })) else { return }
        editSelectedColorAdjustment { $0.curves.set(points, for: channel) }
    }

    func endSelectedColorAdjustmentEditing() {
        guard let snapshot = colorAdjustmentUndoSnapshot,
              let clipID = colorAdjustmentClipID else { return }
        colorAdjustmentUndoSnapshot = nil
        colorAdjustmentClipID = nil
        colorAdjustmentPreviewTask?.cancel()
        colorAdjustmentPreviewTask = nil

        let previous = snapshot.clips.first(where: { $0.id == clipID })?.colorAdjustment
        let current = project.clips.first(where: { $0.id == clipID })?.colorAdjustment
        guard previous != current else { return }
        undoHistory.append(snapshot)
        if undoHistory.count > 100 { undoHistory.removeFirst() }
        redoHistory.removeAll()
        project.modifiedAt = Date()
        hasUnsavedChanges = true
        scheduleRecoveryCheckpoint()
        rebuildProgramPreview()
        status = "Adjusted clip color"
    }

    func resetSelectedColorAdjustment() {
        guard let clip = selectedClip, project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video else { return }
        endSelectedColorAdjustmentEditing()
        guard clip.colorAdjustment != nil else { return }
        commit { document in
            guard let index = document.clips.firstIndex(where: { $0.id == clip.id }) else { return }
            document.clips[index].colorAdjustment = nil
        }
        rebuildProgramPreview()
    }

    func copySelectedColorAdjustment() {
        guard let clip = selectedClip,
              project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video else { return }
        copiedColorAdjustment = clip.colorAdjustment ?? ColorAdjustment()
        status = "Copied clip grade"
    }

    func pasteColorAdjustmentToSelectedClip() {
        guard let adjustment = copiedColorAdjustment,
              let clip = selectedClip,
              project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video,
              clip.colorAdjustment != adjustment else { return }
        endSelectedColorAdjustmentEditing()
        commit { document in
            guard let index = document.clips.firstIndex(where: { $0.id == clip.id }) else { return }
            document.clips[index].colorAdjustment = adjustment
        }
        rebuildProgramPreview()
        status = "Pasted clip grade"
    }

    func applyColorAdjustmentToSelectedClip(_ adjustment: ColorAdjustment, status message: String = "Applied color look") {
        guard let clip = selectedClip,
              project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video,
              clip.colorAdjustment != adjustment else { return }
        endSelectedColorAdjustmentEditing()
        commit { document in
            guard let index = document.clips.firstIndex(where: { $0.id == clip.id }) else { return }
            document.clips[index].colorAdjustment = adjustment
        }
        rebuildProgramPreview()
        status = message
    }

    func beginSelectedAudioGainEditing() {
        guard let clip = selectedClip else { return }
        let clipIDs = audioLinkedClipIDs(for: clip)
        guard !clipIDs.isEmpty, audioGainUndoSnapshot == nil else { return }
        audioGainUndoSnapshot = project
        audioGainClipIDs = clipIDs
        audioGainWasDirty = hasUnsavedChanges
    }

    func setSelectedAudioGainDB(_ decibels: Double) {
        guard decibels.isFinite, let clip = selectedClip else { return }
        let clipIDs = audioLinkedClipIDs(for: clip)
        guard !clipIDs.isEmpty else { return }
        if audioGainUndoSnapshot == nil || audioGainClipIDs != clipIDs {
            endSelectedAudioGainEditing()
            beginSelectedAudioGainEditing()
        }
        guard audioGainUndoSnapshot != nil else { return }

        let boundedDB = min(12, max(-60, decibels))
        let gain = boundedDB <= -60 ? 0 : min(4, pow(10, boundedDB / 20))
        var updated = project
        for clipID in clipIDs {
            guard let index = updated.clips.firstIndex(where: { $0.id == clipID }) else { continue }
            updated.clips[index].audioGain = gain
        }
        project = updated
        hasUnsavedChanges = true
        audioGainPreviewTask?.cancel()
        audioGainPreviewTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled, let self else { return }
            self.rebuildProgramPreview()
        }
    }

    func endSelectedAudioGainEditing() {
        guard let snapshot = audioGainUndoSnapshot else { return }
        let clipIDs = audioGainClipIDs
        let wasDirty = audioGainWasDirty
        audioGainUndoSnapshot = nil
        audioGainClipIDs = []
        audioGainWasDirty = false
        audioGainPreviewTask?.cancel()
        audioGainPreviewTask = nil

        let changed = clipIDs.contains { clipID in
            let previous = snapshot.clips.first(where: { $0.id == clipID })?.audioGain ?? 1
            let current = project.clips.first(where: { $0.id == clipID })?.audioGain ?? 1
            return abs(previous - current) > 0.000_001
        }
        guard changed else {
            project = snapshot
            hasUnsavedChanges = wasDirty
            rebuildProgramPreview()
            return
        }

        undoHistory.append(snapshot)
        if undoHistory.count > 100 { undoHistory.removeFirst() }
        redoHistory.removeAll()
        project.modifiedAt = Date()
        hasUnsavedChanges = true
        scheduleRecoveryCheckpoint()
        rebuildProgramPreview()
        status = "Adjusted clip volume"
    }

    private func editSelectedColorAdjustment(_ edit: (inout ColorAdjustment) -> Void) {
        guard let clip = selectedClip, project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video else { return }
        if colorAdjustmentClipID != clip.id {
            endSelectedColorAdjustmentEditing()
            beginSelectedColorAdjustmentEditing()
        }
        guard colorAdjustmentClipID == clip.id else { return }
        var updated = project
        guard let index = updated.clips.firstIndex(where: { $0.id == clip.id }) else { return }
        var adjustment = updated.clips[index].colorAdjustment ?? ColorAdjustment()
        edit(&adjustment)
        updated.clips[index].colorAdjustment = adjustment
        project = updated
        hasUnsavedChanges = true
        colorAdjustmentPreviewTask?.cancel()
        colorAdjustmentPreviewTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled, let self else { return }
            self.rebuildProgramPreview()
        }
    }

    func adjustSelectedCrop(by amount: Double) {
        guard let clip = selectedClip, project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video else { return }
        commit { document in
            guard let index = document.clips.firstIndex(where: { $0.id == clip.id }) else { return }
            var adjustment = document.clips[index].videoAdjustment ?? VideoAdjustment()
            let crop = min(0.45, max(0, adjustment.cropLeft + amount))
            adjustment.cropLeft = crop
            adjustment.cropRight = crop
            adjustment.cropTop = crop
            adjustment.cropBottom = crop
            document.clips[index].videoAdjustment = adjustment
        }
        rebuildProgramPreview()
    }

    func resetSelectedCrop() {
        guard let clip = selectedClip, project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video else { return }
        commit { document in
            guard let index = document.clips.firstIndex(where: { $0.id == clip.id }) else { return }
            var adjustment = document.clips[index].videoAdjustment ?? VideoAdjustment()
            adjustment.cropLeft = 0
            adjustment.cropRight = 0
            adjustment.cropTop = 0
            adjustment.cropBottom = 0
            document.clips[index].videoAdjustment = adjustment
        }
        rebuildProgramPreview()
    }

    func adjustCaptionSize(by factor: Double) {
        editCaptionStyle { $0.fontScale = min(0.12, max(0.02, $0.fontScale * factor)) }
    }

    func beginCaptionStyleEditing() {
        guard !project.captions.isEmpty else { return }
        if captionStyleUndoSnapshot != nil { return }
        endSelectedTitleStyleEditing()
        captionStyleUndoSnapshot = project
        captionStyleWasDirty = hasUnsavedChanges
    }

    func setCaptionFontScale(_ value: Double) {
        guard value.isFinite else { return }
        editCaptionStyleDuringGesture { $0.fontScale = min(0.12, max(0.02, value)) }
    }

    func setCaptionBottomMarginPercent(_ value: Double) {
        guard value.isFinite else { return }
        editCaptionStyleDuringGesture { $0.bottomMarginFraction = min(0.20, max(0.02, value / 100)) }
    }

    func endCaptionStyleEditing() {
        guard let snapshot = captionStyleUndoSnapshot else { return }
        captionStyleUndoSnapshot = nil
        captionStylePreviewTask?.cancel()
        captionStylePreviewTask = nil

        let previousStyle = snapshot.captionStyle ?? CaptionStyle()
        let currentStyle = project.captionStyle ?? CaptionStyle()
        guard previousStyle != currentStyle else {
            project = snapshot
            hasUnsavedChanges = captionStyleWasDirty
            captionStyleWasDirty = false
            rebuildProgramPreview()
            return
        }

        captionStyleWasDirty = false
        undoHistory.append(snapshot)
        if undoHistory.count > 100 { undoHistory.removeFirst() }
        redoHistory.removeAll()
        project.modifiedAt = Date()
        hasUnsavedChanges = true
        scheduleRecoveryCheckpoint()
        rebuildProgramPreview()
        status = "Adjusted caption style"
    }

    func toggleCaptionBackplate() {
        editCaptionStyle { $0.background.alpha = $0.background.alpha > 0 ? 0 : 0.72 }
    }

    func setCaptionFontName(_ fontName: String) {
        editCaptionStyle { $0.fontName = fontName }
    }

    func setCaptionForeground(_ color: RGBAColor) {
        editCaptionStyle { $0.foreground = color }
    }

    func setCaptionBackground(_ color: RGBAColor) {
        editCaptionStyle {
            $0.background = RGBAColor(red: color.red, green: color.green, blue: color.blue, alpha: 0.72)
        }
    }

    private func editCaptionStyle(_ edit: (inout CaptionStyle) -> Void) {
        commit { document in
            var style = document.captionStyle ?? CaptionStyle()
            edit(&style)
            document.captionStyle = style
        }
        rebuildProgramPreview()
    }

    private func editCaptionStyleDuringGesture(_ edit: (inout CaptionStyle) -> Void) {
        guard !project.captions.isEmpty else { return }
        if captionStyleUndoSnapshot == nil { beginCaptionStyleEditing() }
        var style = project.captionStyle ?? CaptionStyle()
        edit(&style)
        project.captionStyle = style
        hasUnsavedChanges = true
        captionStylePreviewTask?.cancel()
        captionStylePreviewTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled, let self else { return }
            self.rebuildProgramPreview()
        }
    }

    func adjustSelectedAudioGain(by decibels: Double) {
        guard let clip = selectedClip else { return }
        let audioClipIDs = audioLinkedClipIDs(for: clip)
        guard !audioClipIDs.isEmpty else { return }
        let multiplier = pow(10, decibels / 20)
        commit { document in
            for id in audioClipIDs {
                guard let index = document.clips.firstIndex(where: { $0.id == id }) else { continue }
                let current = document.clips[index].audioGain ?? 1
                document.clips[index].audioGain = min(4, max(0, current * multiplier))
            }
        }
        rebuildProgramPreview()
    }

    func normalizeSelectedAudio(targetLUFS: Double) {
        guard (-36 ... -5).contains(targetLUFS), let selectedClip else { return }
        guard let audioClipID = audioLinkedClipIDs(for: selectedClip).first,
              let audioClip = project.clips.first(where: { $0.id == audioClipID }),
              let asset = project.mediaAssets.first(where: { $0.id == audioClip.assetID }) else {
            status = "Select an audio clip or linked video clip with source audio"
            return
        }
        guard isMediaAuthorized(assetID: asset.id), FileManager.default.fileExists(atPath: asset.path) else {
            status = "Relink the missing source media before measuring loudness"
            return
        }
        loudnessTask?.cancel()
        let capturedSourceIn = audioClip.sourceIn
        let capturedDuration = audioClip.durationFrames
        let sourceRange = CMTimeRange(
            start: capturedSourceIn.cmTime,
            duration: project.frameRate.time(forFrame: capturedDuration).cmTime
        )
        normalizingClipID = audioClipID
        status = "Measuring integrated loudness…"
        loudnessTask = Task { [weak self] in
            defer {
                if self?.normalizingClipID == audioClipID { self?.normalizingClipID = nil }
            }
            do {
                let measurement = try await LoudnessAnalyzer.measure(url: asset.url, sourceRange: sourceRange)
                guard let self, !Task.isCancelled else { return }
                guard let current = self.project.clips.first(where: { $0.id == audioClipID }),
                      current.assetID == audioClip.assetID,
                      current.sourceIn == capturedSourceIn,
                      current.durationFrames == capturedDuration else {
                    self.status = "Clip changed while loudness was being measured. Run it again."
                    return
                }
                let gainDB = measurement.gainToTargetLUFS(targetLUFS)
                self.commit { document in
                    guard let index = document.clips.firstIndex(where: { $0.id == audioClipID }) else { return }
                    document.clips[index].audioNormalizationGainDB = gainDB
                    document.clips[index].integratedLoudnessLUFS = measurement.integratedLUFS
                    document.clips[index].normalizationTargetLUFS = targetLUFS
                }
                self.rebuildProgramPreview()
                let requestedGainDB = targetLUFS - measurement.integratedLUFS
                if gainDB + 0.05 < requestedGainDB {
                    self.status = String(format: "Measured %.1f LUFS; gain limited by the −1 dBFS sample peak ceiling", measurement.integratedLUFS)
                } else {
                    self.status = String(format: "Normalized from %.1f to %.1f LUFS", measurement.integratedLUFS, targetLUFS)
                }
            } catch is CancellationError {
                return
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.present(error)
            }
        }
    }

    func resetSelectedAudioNormalization() {
        guard let clip = selectedClip,
              let audioClipID = audioLinkedClipIDs(for: clip).first else { return }
        commit { document in
            guard let index = document.clips.firstIndex(where: { $0.id == audioClipID }) else { return }
            document.clips[index].audioNormalizationGainDB = nil
            document.clips[index].integratedLoudnessLUFS = nil
            document.clips[index].normalizationTargetLUFS = nil
        }
        rebuildProgramPreview()
        status = "Removed loudness normalization"
    }

    func beginSelectedAudioFadeEditing() {
        guard let clip = selectedClip else { return }
        let clipIDs = audioLinkedClipIDs(for: clip)
        guard !clipIDs.isEmpty, audioFadeUndoSnapshot == nil else { return }
        audioFadeUndoSnapshot = project
        audioFadeClipIDs = clipIDs
        audioFadeWasDirty = hasUnsavedChanges
    }

    func setSelectedAudioFadeFrames(_ requestedFrames: Int64, edge: ClipTrimEdge) {
        guard let clip = selectedClip, requestedFrames >= 0 else { return }
        let clipIDs = audioLinkedClipIDs(for: clip)
        guard !clipIDs.isEmpty else { return }
        if audioFadeUndoSnapshot == nil || audioFadeClipIDs != clipIDs {
            endSelectedAudioFadeEditing()
            beginSelectedAudioFadeEditing()
        }
        guard audioFadeUndoSnapshot != nil else { return }

        var updated = project
        var changed = false
        for clipID in clipIDs {
            guard let index = updated.clips.firstIndex(where: { $0.id == clipID }) else { continue }
            let bounded = min(requestedFrames, updated.clips[index].durationFrames)
            switch edge {
            case .start:
                guard updated.clips[index].audioFadeInFrames != bounded else { continue }
                updated.clips[index].audioFadeInFrames = bounded
            case .end:
                guard updated.clips[index].audioFadeOutFrames != bounded else { continue }
                updated.clips[index].audioFadeOutFrames = bounded
            }
            changed = true
        }
        guard changed else { return }
        project = updated
        hasUnsavedChanges = true
        audioFadePreviewTask?.cancel()
        audioFadePreviewTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled, let self else { return }
            self.rebuildProgramPreview()
        }
    }

    func endSelectedAudioFadeEditing() {
        guard let snapshot = audioFadeUndoSnapshot else { return }
        let clipIDs = audioFadeClipIDs
        let wasDirty = audioFadeWasDirty
        audioFadeUndoSnapshot = nil
        audioFadeClipIDs = []
        audioFadeWasDirty = false
        audioFadePreviewTask?.cancel()
        audioFadePreviewTask = nil

        let changed = clipIDs.contains { clipID in
            guard let previous = snapshot.clips.first(where: { $0.id == clipID }),
                  let current = project.clips.first(where: { $0.id == clipID }) else { return false }
            return previous.audioFadeInFrames != current.audioFadeInFrames
                || previous.audioFadeOutFrames != current.audioFadeOutFrames
        }
        guard changed else {
            project = snapshot
            hasUnsavedChanges = wasDirty
            rebuildProgramPreview()
            return
        }

        undoHistory.append(snapshot)
        if undoHistory.count > 100 { undoHistory.removeFirst() }
        redoHistory.removeAll()
        project.modifiedAt = Date()
        hasUnsavedChanges = true
        scheduleRecoveryCheckpoint()
        rebuildProgramPreview()
        status = "Adjusted audio fade"
    }

    func setSelectedFade(_ target: ClipFadeTarget, edge: ClipTrimEdge, durationFrames: Int64) {
        guard let clip = selectedClip else { return }
        let ids: [UUID]
        if target == .audio {
            ids = audioLinkedClipIDs(for: clip)
            guard !ids.isEmpty else { return }
        } else {
            guard project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video else { return }
            ids = [clip.id]
        }
        commit { document in
            for id in ids {
                guard let index = document.clips.firstIndex(where: { $0.id == id }) else { continue }
                let duration = min(max(0, durationFrames), document.clips[index].durationFrames)
                switch (target, edge) {
                case (.video, .start): document.clips[index].videoFadeInFrames = duration
                case (.video, .end): document.clips[index].videoFadeOutFrames = duration
                case (.audio, .start): document.clips[index].audioFadeInFrames = duration
                case (.audio, .end): document.clips[index].audioFadeOutFrames = duration
                }
            }
        }
        rebuildProgramPreview()
    }

    func addCrossDissolveBeforeSelected(durationFrames: Int64) {
        guard let incoming = selectedClip else {
            status = "Select a video clip after a cut first"
            return
        }
        guard project.tracks.first(where: { $0.id == incoming.trackID })?.kind == .video else {
            status = "Select a video clip after a cut first"
            return
        }
        do {
            let updated = try EditEngine.crossDissolveBefore(clipID: incoming.id, durationFrames: durationFrames, in: project)
            commit { $0 = updated }
            rebuildProgramPreview()
            status = "Added a cross dissolve"
        } catch {
            present(error)
        }
    }

    private func audioLinkedClipIDs(for clip: TimelineClip) -> [UUID] {
        if let groupID = clip.linkedGroupID {
            return project.clips.filter { candidate in
                candidate.linkedGroupID == groupID && project.tracks.first(where: { $0.id == candidate.trackID })?.kind == .audio
            }.map(\.id)
        }
        guard project.tracks.first(where: { $0.id == clip.trackID })?.kind == .audio else { return [] }
        return [clip.id]
    }

    func detectSilenceInSelectedAudio() {
        guard let selectedClip,
              let audioClipID = audioLinkedClipIDs(for: selectedClip).first,
              let audioClip = project.clips.first(where: { $0.id == audioClipID }),
              let asset = project.mediaAssets.first(where: { $0.id == audioClip.assetID }) else {
            silenceDetectionStatus = "Select an audio clip or linked video clip with source audio."
            return
        }
        guard isMediaAuthorized(assetID: asset.id), FileManager.default.fileExists(atPath: asset.path) else {
            silenceDetectionStatus = "Relink the missing source media before finding quiet pauses."
            return
        }
        let settings = SilenceDetectionSettings(
            thresholdDBFS: silenceThresholdDBFS,
            minimumDurationSeconds: minimumSilenceDurationSeconds
        )
        guard settings.isValid else {
            silenceDetectionStatus = "Choose a quiet level from −60 to −24 dBFS and a pause length from 0.2 to 3 seconds."
            return
        }

        silenceDetectionTask?.cancel()
        silenceCutSuggestions = []
        let target = SilenceDetectionTarget(
            clipID: audioClip.id,
            assetID: audioClip.assetID,
            trackID: audioClip.trackID,
            sourceIn: audioClip.sourceIn,
            timelineStartFrame: audioClip.timelineStartFrame,
            durationFrames: audioClip.durationFrames
        )
        silenceDetectionTarget = target
        let frameRate = project.frameRate
        let sourceRange = CMTimeRange(
            start: audioClip.sourceIn.cmTime,
            duration: frameRate.time(forFrame: audioClip.durationFrames).cmTime
        )
        isDetectingSilence = true
        silenceDetectionStatus = "Scanning selected audio…"
        silenceDetectionTask = Task { [weak self] in
            defer {
                if self?.silenceDetectionTarget == target {
                    self?.isDetectingSilence = false
                    self?.silenceDetectionTask = nil
                }
            }
            do {
                let regions = try await SilenceDetector.detect(url: asset.url, sourceRange: sourceRange, settings: settings)
                guard let self, !Task.isCancelled else { return }
                guard self.selectedClipID == selectedClip.id,
                      self.currentSilenceTarget(for: target.clipID) == target,
                      self.project.mediaAssets.contains(where: { $0.id == target.assetID }) else {
                    self.silenceDetectionStatus = "The selected clip changed while audio was being scanned. Run it again."
                    return
                }
                self.silenceCutSuggestions = regions.compactMap { region in
                    guard let range = region.timelineFrameRange(
                        startingAt: target.timelineStartFrame,
                        frameRate: frameRate
                    ) else { return nil }
                    return SilenceCutSuggestion(
                        region: region,
                        timelineStartFrame: range.lowerBound,
                        timelineEndFrame: range.upperBound,
                        target: target,
                        canRippleCut: EditEngine.canRippleDelete(
                            self.project,
                            from: range.lowerBound,
                            to: range.upperBound
                        )
                    )
                }
                self.silenceDetectionStatus = self.silenceCutSuggestions.isEmpty
                    ? "No pauses meet these settings."
                    : "Found \(self.silenceCutSuggestions.count) quiet pause\(self.silenceCutSuggestions.count == 1 ? "" : "s"). Review each before cutting."
            } catch is CancellationError {
                return
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.silenceCutSuggestions = []
                self.silenceDetectionStatus = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    func canApplySilenceCut(_ suggestion: SilenceCutSuggestion) -> Bool {
        canReviewQuietPause(suggestion)
            && !isBusy
            && suggestion.timelineEndFrame <= project.durationFrames
            && suggestion.timelineEndFrame > suggestion.timelineStartFrame
            && suggestion.canRippleCut
    }

    func canReviewQuietPause(_ suggestion: SilenceCutSuggestion) -> Bool {
        currentSilenceTarget(for: suggestion.target.clipID) == suggestion.target
            && suggestion.timelineStartFrame >= 0
            && suggestion.timelineStartFrame < project.durationFrames
    }

    func reviewQuietPause(_ suggestion: SilenceCutSuggestion) {
        guard canReviewQuietPause(suggestion) else {
            silenceDetectionStatus = "This pause no longer matches the timeline. Scan the selected audio again."
            return
        }
        playheadFrame = suggestion.timelineStartFrame
        seekProgram(to: playheadFrame)
        status = "Reviewing quiet pause at frame \(playheadFrame)"
    }

    func rippleCutQuietPause(_ suggestion: SilenceCutSuggestion) {
        guard canApplySilenceCut(suggestion) else {
            silenceDetectionStatus = "This pause no longer matches the timeline. Scan the selected audio again."
            return
        }
        do {
            let updated = try EditEngine.rippleDelete(
                project,
                from: suggestion.timelineStartFrame,
                to: suggestion.timelineEndFrame
            )
            let insertionFrame = suggestion.timelineStartFrame
            commit { $0 = updated }
            selectedClipID = project.clips
                .filter { $0.trackID == suggestion.target.trackID }
                .first(where: { $0.timelineStartFrame <= insertionFrame && insertionFrame < $0.timelineEndFrame })?.id
            playheadFrame = min(insertionFrame, project.durationFrames)
            cancelSilenceDetection(clearSuggestions: true)
            rebuildProgramPreview()
            status = "Ripple-cut quiet pause across all tracks"
        } catch {
            present(error)
        }
    }

    private func currentSilenceTarget(for audioClipID: UUID) -> SilenceDetectionTarget? {
        guard let clip = project.clips.first(where: { $0.id == audioClipID }) else { return nil }
        return SilenceDetectionTarget(
            clipID: clip.id,
            assetID: clip.assetID,
            trackID: clip.trackID,
            sourceIn: clip.sourceIn,
            timelineStartFrame: clip.timelineStartFrame,
            durationFrames: clip.durationFrames
        )
    }

    private func cancelSilenceDetection(clearSuggestions: Bool) {
        silenceDetectionTask?.cancel()
        silenceDetectionTask = nil
        silenceDetectionTarget = nil
        isDetectingSilence = false
        if clearSuggestions { silenceCutSuggestions = [] }
        silenceDetectionStatus = "Find quiet pauses in the selected clip's audio."
    }

    private func linkedClipIDs(for clip: TimelineClip) -> [UUID] {
        guard let groupID = clip.linkedGroupID else { return [clip.id] }
        return project.clips.filter { $0.linkedGroupID == groupID }.map(\.id)
    }

    func splitSelectedClip() {
        guard let clip = selectedClip else {
            status = "Select a timeline clip to split"
            return
        }
        let splitFrame = playheadFrame
        do {
            let groupID = clip.linkedGroupID
            let linked = project.clips.filter { groupID != nil && $0.linkedGroupID == groupID }
            let toSplit = linked.isEmpty ? [clip] : linked
            var leftClips: [TimelineClip] = []
            var rightClips: [TimelineClip] = []
            let newGroupID = groupID.map { _ in UUID() }
            for linkedClip in toSplit {
                var halves = try EditEngine.split(linkedClip, at: splitFrame, frameRate: project.frameRate)
                if groupID != nil {
                    halves.0.linkedGroupID = groupID
                    halves.1.linkedGroupID = newGroupID
                }
                leftClips.append(halves.0)
                rightClips.append(halves.1)
            }
            let splitIDs = Set(toSplit.map(\.id))
            commit { document in
                document.clips.removeAll(where: { splitIDs.contains($0.id) })
                document.clips.append(contentsOf: leftClips + rightClips)
            }
            selectedClipID = rightClips.first(where: { $0.trackID == clip.trackID })?.id
            playheadFrame = splitFrame
            rebuildProgramPreview()
            status = "Split at frame \(splitFrame)"
        } catch {
            present(error)
        }
    }

    func trimSelectedClipEndToPlayhead() {
        guard let clip = selectedClip, playheadFrame > clip.timelineStartFrame else {
            status = "Move the playhead inside the selected clip first"
            return
        }
        guard playheadFrame < clip.timelineEndFrame else { return }
        trimClip(clip.id, edge: .end, by: playheadFrame - clip.timelineEndFrame)
    }

    func deleteSelectedClip() {
        guard let selectedClipID else { return }
        let selected = project.clips.first(where: { $0.id == selectedClipID })
        let ids = selected.map(linkedClipIDs(for:)) ?? [selectedClipID]
        commit { $0.clips.removeAll(where: { ids.contains($0.id) }) }
        self.selectedClipID = nil
        self.selectedTitleID = nil
        self.selectedTimelineMarkerID = nil
        rebuildProgramPreview()
        status = "Removed timeline clip"
    }

    func importCaptions(from url: URL) {
        do {
            guard let track = project.captionTrack else { return }
            let contents = try String(contentsOf: url, encoding: .utf8)
            let parsed = try SRTParser.parse(contents, frameRate: project.frameRate, trackID: track.id)
            commit { $0.captions = parsed }
            transcriptAssemblySelection = []
            transcriptAssemblyOrder = []
            status = "Imported \(parsed.count) captions"
        } catch {
            present(error)
        }
    }

    func toggleTranscriptAssemblyCue(_ captionID: UUID) {
        guard project.captions.contains(where: { $0.id == captionID }) else { return }
        if transcriptAssemblySelection.contains(captionID) {
            transcriptAssemblySelection.remove(captionID)
        } else {
            transcriptAssemblySelection.insert(captionID)
        }
        resetTranscriptAssemblyOrderToSourceOrder()
    }

    func setTranscriptAssemblyCues(_ captionIDs: [UUID], selected: Bool) {
        let validIDs = Set(project.captions.map(\.id))
        let selection = Set(captionIDs).intersection(validIDs)
        if selected {
            transcriptAssemblySelection.formUnion(selection)
        } else {
            transcriptAssemblySelection.subtract(selection)
        }
        resetTranscriptAssemblyOrderToSourceOrder()
    }

    func toggleTranscriptCaptionImportance(_ captionID: UUID) {
        guard let index = project.captions.firstIndex(where: { $0.id == captionID }) else { return }
        let important = !project.captions[index].isImportant
        commit { $0.captions[index].isImportant = important }
        status = important ? "Marked transcript cue as important" : "Removed important mark"
    }

    func selectImportantTranscriptCues() {
        let importantCaptions = project.captions.filter(\.isImportant).sorted { $0.startFrame < $1.startFrame }
        transcriptAssemblySelection = Set(importantCaptions.map(\.id))
        transcriptAssemblyOrder = importantCaptions.map(\.id)
        status = transcriptAssemblySelection.isEmpty
            ? "No important transcript cues are marked"
            : "Selected \(transcriptAssemblySelection.count) important transcript cues"
    }

    var canMoveSelectedAssemblyPassageEarlier: Bool { canMoveSelectedAssemblyPassage(by: -1) }
    var canMoveSelectedAssemblyPassageLater: Bool { canMoveSelectedAssemblyPassage(by: 1) }
    var selectedAssemblyPassagePosition: Int? {
        guard let selectedCaptionID,
              let (passages, orderedIndices) = orderedAssemblyPassages(),
              let selectedPassage = passages.firstIndex(where: { $0.contains(selectedCaptionID) }) else { return nil }
        return orderedIndices.firstIndex(of: selectedPassage).map { $0 + 1 }
    }
    var selectedAssemblyPassageCount: Int { orderedAssemblyPassages()?.orderedIndices.count ?? 0 }

    func moveSelectedAssemblyPassage(by offset: Int) {
        guard offset == -1 || offset == 1,
              let selectedCaptionID,
              let (passages, orderedIndices) = orderedAssemblyPassages(),
              let selectedPassage = passages.firstIndex(where: { $0.contains(selectedCaptionID) }),
              let orderIndex = orderedIndices.firstIndex(of: selectedPassage) else { return }
        let destination = orderIndex + offset
        guard orderedIndices.indices.contains(destination) else { return }
        var movedIndices = orderedIndices
        movedIndices.swapAt(orderIndex, destination)
        transcriptAssemblyOrder = movedIndices.flatMap { passages[$0] }
        status = "Moved transcript passage to position \(destination + 1) of \(movedIndices.count)"
    }

    private func canMoveSelectedAssemblyPassage(by offset: Int) -> Bool {
        guard offset == -1 || offset == 1,
              let selectedCaptionID,
              let (passages, orderedIndices) = orderedAssemblyPassages(),
              let selectedPassage = passages.firstIndex(where: { $0.contains(selectedCaptionID) }),
              let orderIndex = orderedIndices.firstIndex(of: selectedPassage) else { return false }
        return orderedIndices.indices.contains(orderIndex + offset)
    }

    private func orderedAssemblyPassages() -> (passages: [[UUID]], orderedIndices: [Int])? {
        guard !transcriptAssemblySelection.isEmpty,
              Set(transcriptAssemblyOrder) == transcriptAssemblySelection,
              let passages = try? EditEngine.transcriptAssemblyPassageIDs(
                in: project,
                captionIDs: transcriptAssemblySelection
              ) else { return nil }
        let passageIndexByID = Dictionary(uniqueKeysWithValues: passages.enumerated().flatMap { pair in
            pair.element.map { ($0, pair.offset) }
        })
        var orderedIndices: [Int] = []
        for captionID in transcriptAssemblyOrder {
            guard let index = passageIndexByID[captionID] else { return nil }
            if orderedIndices.last != index {
                guard !orderedIndices.contains(index) else { return nil }
                orderedIndices.append(index)
            }
        }
        guard orderedIndices.count == passages.count,
              passages.indices.allSatisfy({ index in
                  transcriptAssemblyOrder.filter { passageIndexByID[$0] == index } == passages[index]
              }) else { return nil }
        return (passages, orderedIndices)
    }

    private func resetTranscriptAssemblyOrderToSourceOrder() {
        transcriptAssemblyOrder = project.captions
            .filter { transcriptAssemblySelection.contains($0.id) }
            .sorted {
                if $0.startFrame != $1.startFrame { return $0.startFrame < $1.startFrame }
                return $0.endFrame < $1.endFrame
            }
            .map(\.id)
    }

    func assembleTranscriptSelection() {
        guard !isBusy, !transcriptAssemblySelection.isEmpty else { return }
        do {
            let selectionCount = transcriptAssemblySelection.count
            let assembled = try EditEngine.assembleTranscriptSelection(
                project,
                orderedCaptionIDs: transcriptAssemblyOrder
            )
            sourcePlayer.pause()
            programPlayer.pause()
            project = assembled
            projectURL = nil
            hasUnsavedChanges = true
            selectedClipID = nil
            selectedTitleID = nil
            selectedCaptionID = assembled.captions.first?.id
            selectedTimelineMarkerID = nil
            transcriptAssemblySelection = []
            transcriptAssemblyOrder = []
            undoHistory = []
            redoHistory = []
            playheadFrame = 0
            if let firstVideo = assembled.clips.first(where: { clip in
                assembled.tracks.first(where: { $0.id == clip.trackID })?.kind == .video
            }), let asset = assembled.mediaAssets.first(where: { $0.id == firstVideo.assetID }) {
                selectedAssetID = asset.id
                loadSource(asset, at: firstVideo.sourceIn)
            } else {
                selectedAssetID = assembled.mediaAssets.first?.id
            }
            scheduleRecoveryCheckpoint()
            rebuildProgramPreview()
            status = "Built a separate cut from \(selectionCount) transcript cues. Save it as a new project."
        } catch {
            present(error)
        }
    }

    func selectTranscriptCaption(_ captionID: UUID) {
        guard let caption = project.captions.first(where: { $0.id == captionID }) else { return }
        endSelectedTitleStyleEditing()
        endCaptionStyleEditing()
        selectedCaptionID = caption.id
        selectedTitleID = nil
        selectedClipID = nil
        selectedAssetID = nil
        selectedTimelineMarkerID = nil
        playheadFrame = min(project.durationFrames, caption.startFrame)
        seekProgram(to: playheadFrame)
        status = "Transcript cue at frame \(caption.startFrame)"
    }

    func moveTranscriptSelection(by offset: Int) {
        let ordered = project.captions.sorted { $0.startFrame < $1.startFrame }
        guard !ordered.isEmpty else { return }
        let currentIndex = ordered.firstIndex(where: { $0.id == selectedCaptionID })
        let startIndex = currentIndex ?? (offset < 0 ? ordered.count : -1)
        let nextIndex = min(ordered.count - 1, max(0, startIndex + (offset < 0 ? -1 : 1)))
        selectTranscriptCaption(ordered[nextIndex].id)
    }

    func applySelectedTranscriptText(_ text: String) {
        guard let selectedCaptionID,
              let index = project.captions.firstIndex(where: { $0.id == selectedCaptionID }) else { return }
        let cleaned = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1_000))
        guard !cleaned.isEmpty, cleaned != project.captions[index].text else { return }
        commit { $0.captions[index].text = cleaned }
        rebuildProgramPreview()
        status = "Updated transcript text"
    }

    func rippleCutSelectedTranscriptPhrase() {
        guard let caption = selectedCaption else { return }
        let retainedClipID = selectedClipID
        do {
            let updated = try EditEngine.rippleDelete(project, from: caption.startFrame, to: caption.endFrame)
            try EditEngine.validate(updated)
            commit { $0 = updated }
            transcriptAssemblySelection.formIntersection(Set(updated.captions.map(\.id)))
            resetTranscriptAssemblyOrderToSourceOrder()
            selectedClipID = retainedClipID.flatMap { id in updated.clips.contains(where: { $0.id == id }) ? id : nil }
            selectedTitleID = nil
            let insertionFrame = min(caption.startFrame, updated.durationFrames)
            selectedCaptionID = updated.captions
                .filter { $0.startFrame >= insertionFrame }
                .min(by: { $0.startFrame < $1.startFrame })?.id
            playheadFrame = insertionFrame
            rebuildProgramPreview()
            status = "Removed transcript phrase and rippled all tracks by \(caption.endFrame - caption.startFrame) frames"
        } catch {
            present(error)
        }
    }

    func refreshSpeechLanguages(force: Bool = false) async {
        guard !isRefreshingSpeechLanguages, force || !speechLanguagesLoaded else { return }
        isRefreshingSpeechLanguages = true
        defer { isRefreshingSpeechLanguages = false }
        guard speechTranscriptionService.isAvailable else {
            speechLanguages = []
            speechLanguagesLoaded = true
            speechStatus = "On-device transcription requires macOS 26 or later."
            return
        }
        let available = await speechTranscriptionService.supportedLanguages()
        speechLanguages = available
        speechLanguagesLoaded = true
        if !available.contains(where: { $0.identifier == selectedSpeechLanguageIdentifier }) {
            let preferred = Locale.current.identifier(.bcp47).lowercased()
            selectedSpeechLanguageIdentifier = available.first(where: { $0.identifier == preferred })?.identifier
                ?? available.first(where: { $0.identifier == "en-au" })?.identifier
                ?? available.first(where: { $0.identifier == "en-us" })?.identifier
                ?? available.first?.identifier
                ?? ""
        }
        let installedCount = available.filter(\.isInstalled).count
        speechStatus = available.isEmpty
            ? "No on-device speech languages are available on this Mac."
            : "\(installedCount) on-device language assets installed. Audio stays on this Mac."
    }

    func installSelectedSpeechLanguage() {
        guard !isInstallingSpeechLanguage,
              !selectedSpeechLanguageIdentifier.isEmpty,
              !isTranscribing else { return }
        let identifier = selectedSpeechLanguageIdentifier
        isInstallingSpeechLanguage = true
        speechProgress = 0
        speechStatus = "Preparing on-device speech assets…"
        speechInstallTask = Task { [weak self] in
            guard let self else { return }
            defer {
                isInstallingSpeechLanguage = false
                speechInstallTask = nil
            }
            do {
                try await speechTranscriptionService.prepareLanguage(identifier: identifier) { [weak self] fraction in
                    Task { @MainActor [weak self] in
                        self?.speechProgress = fraction
                        self?.speechStatus = fraction >= 1 ? "Speech language installed." : "Downloading on-device speech language…"
                    }
                }
                await refreshSpeechLanguages(force: true)
                speechProgress = 1
                speechStatus = "Speech language installed."
            } catch is CancellationError {
                speechStatus = "Language download cancelled."
            } catch {
                speechStatus = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    func cancelSpeechLanguageInstall() {
        speechInstallTask?.cancel()
    }

    func startTranscriptionForSelectedClip() {
        guard !isTranscribing,
              let clip = selectedClip,
              let asset = project.mediaAssets.first(where: { $0.id == clip.assetID }) else {
            speechStatus = "Select a video or audio clip on the timeline first."
            return
        }
        guard isMediaAuthorized(assetID: asset.id), FileManager.default.fileExists(atPath: asset.path) else {
            speechStatus = "Relink the selected source media before transcribing."
            return
        }
        guard let language = selectedSpeechLanguage else {
            speechStatus = "Refresh languages and choose a supported language first."
            return
        }
        guard language.isInstalled else {
            speechStatus = "Install the selected on-device language before transcribing."
            return
        }

        let target = SpeechTranscriptionTarget(
            clipID: clip.id,
            assetID: clip.assetID,
            trackID: clip.trackID,
            sourceIn: clip.sourceIn,
            timelineStartFrame: clip.timelineStartFrame,
            durationFrames: clip.durationFrames
        )
        let request = SpeechTranscriptionRequest(
            mediaURL: asset.url,
            sourceStartSeconds: clip.sourceIn.seconds,
            durationSeconds: project.frameRate.time(forFrame: clip.durationFrames).seconds,
            timelineStartFrame: clip.timelineStartFrame,
            clipDurationFrames: clip.durationFrames,
            frameRate: project.frameRate,
            localeIdentifier: language.identifier
        )
        transcriptDraft = []
        transcriptTimedSpans = []
        transcriptWordsMatchDraft = false
        fillerWordCutSuggestions = []
        fillerWordStatus = "Filler suggestions use only individually timed recognition words."
        transcriptTarget = nil
        speechProgress = 0
        isTranscribing = true
        speechStatus = "Preparing selected clip audio…"
        let taskID = UUID()
        speechTranscriptionTaskID = taskID
        speechTranscriptionTask = Task { [weak self] in
            guard let self else { return }
            defer {
                if speechTranscriptionTaskID == taskID {
                    isTranscribing = false
                    speechTranscriptionTask = nil
                    speechTranscriptionTaskID = nil
                }
            }
            do {
                let result = try await speechTranscriptionService.transcribe(request) { [weak self] update in
                    Task { @MainActor [weak self] in
                        guard self?.speechTranscriptionTaskID == taskID else { return }
                        self?.speechProgress = update.fractionCompleted
                        self?.speechStatus = update.message
                    }
                }
                try Task.checkCancellation()
                guard speechTranscriptionTaskID == taskID else { return }
                guard isCurrentTranscriptionTarget(target) else {
                    speechStatus = "The selected clip changed while transcription was running. Select it again and retry."
                    return
                }
                transcriptDraft = result.captions
                transcriptTimedSpans = result.timedSpans
                transcriptWordsMatchDraft = true
                transcriptTarget = target
                speechProgress = 1
                speechStatus = result.captions.isEmpty
                    ? "No speech was recognized. Try another language or inspect the audio."
                    : "\(result.captions.count) timed caption segments are ready for review."
            } catch is CancellationError {
                guard speechTranscriptionTaskID == taskID, !Task.isCancelled else { return }
                speechStatus = "Transcription cancelled."
            } catch {
                guard speechTranscriptionTaskID == taskID else { return }
                speechStatus = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    func cancelTranscription() {
        speechTranscriptionTask?.cancel()
        speechTranscriptionTask = nil
        speechTranscriptionTaskID = nil
        isTranscribing = false
        speechProgress = 0
        transcriptTarget = nil
        transcriptTimedSpans = []
        transcriptWordsMatchDraft = false
        fillerWordCutSuggestions = []
        fillerWordStatus = "Transcription cancelled."
        speechStatus = "Transcription cancelled."
    }

    private func resetTranscriptionState(clearDraft: Bool) {
        speechTranscriptionTask?.cancel()
        speechTranscriptionTask = nil
        speechTranscriptionTaskID = nil
        isTranscribing = false
        speechProgress = 0
        transcriptTarget = nil
        transcriptTimedSpans = []
        fillerWordCutSuggestions = []
        fillerWordStatus = "Filler suggestions use only individually timed recognition words."
        if clearDraft { transcriptDraft = [] }
        transcriptWordsMatchDraft = false
    }

    private func invalidateFillerWordSuggestions() {
        guard !fillerWordCutSuggestions.isEmpty else { return }
        fillerWordCutSuggestions = []
        fillerWordStatus = "The selection or timeline changed. Find specified words again before cutting."
    }

    func updateTranscriptDraft(_ cueID: UUID, text: String) {
        guard let index = transcriptDraft.firstIndex(where: { $0.id == cueID }) else { return }
        transcriptDraft[index].text = String(text.prefix(500))
        transcriptWordsMatchDraft = false
        fillerWordCutSuggestions = []
        fillerWordStatus = "Transcript wording changed. Find specified words again to refresh the suggestions."
    }

    func discardTranscriptDraft() {
        transcriptDraft = []
        transcriptTimedSpans = []
        transcriptWordsMatchDraft = false
        fillerWordCutSuggestions = []
        transcriptTarget = nil
        fillerWordStatus = "Transcript draft discarded."
        speechStatus = "Transcript draft discarded."
    }

    func findSpecifiedFillerWords() {
        guard transcriptWordsMatchDraft else {
            fillerWordCutSuggestions = []
            fillerWordStatus = "Transcript wording changed or word timings are unavailable. Transcribe the unchanged clip again before cutting filler words."
            return
        }
        guard let target = transcriptTarget, isCurrentTranscriptionTarget(target) else {
            fillerWordCutSuggestions = []
            fillerWordStatus = "Select the same unchanged clip used for this transcript before finding words."
            return
        }
        let terms = fillerWordTerms.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        let matches = FillerWordDetector.find(in: transcriptTimedSpans, words: terms)
        fillerWordCutSuggestions = matches.compactMap { match in
            guard let range = match.span.timelineFrameRange(
                startingAt: target.timelineStartFrame,
                clipDurationFrames: target.durationFrames,
                frameRate: project.frameRate
            ) else { return nil }
            return FillerWordCutSuggestion(
                match: match,
                timelineStartFrame: range.lowerBound,
                timelineEndFrame: range.upperBound,
                target: target,
                canRippleCut: EditEngine.canRippleDelete(
                    project,
                    from: range.lowerBound,
                    to: range.upperBound
                )
            )
        }
        if fillerWordCutSuggestions.isEmpty {
            fillerWordStatus = matches.isEmpty
                ? "No exact single-word matches found. Multiword timed runs are left untouched."
                : "Matches were found, but their word intervals are shorter than one project frame."
        } else {
            fillerWordStatus = "Found \(fillerWordCutSuggestions.count) exact word match\(fillerWordCutSuggestions.count == 1 ? "" : "es"). Multiword timed runs were skipped. Review each before cutting."
        }
    }

    func canReviewFillerWord(_ suggestion: FillerWordCutSuggestion) -> Bool {
        isCurrentTranscriptionTarget(suggestion.target)
            && !isBusy
            && suggestion.timelineStartFrame >= 0
            && suggestion.timelineStartFrame < project.durationFrames
    }

    func reviewFillerWord(_ suggestion: FillerWordCutSuggestion) {
        guard canReviewFillerWord(suggestion) else {
            fillerWordStatus = "This word no longer matches the timeline. Transcribe the selected clip again."
            return
        }
        playheadFrame = suggestion.timelineStartFrame
        seekProgram(to: playheadFrame)
        status = "Reviewing \(suggestion.match.word) at frame \(playheadFrame)"
    }

    func canApplyFillerWordCut(_ suggestion: FillerWordCutSuggestion) -> Bool {
        canReviewFillerWord(suggestion)
            && suggestion.timelineEndFrame <= project.durationFrames
            && suggestion.timelineEndFrame > suggestion.timelineStartFrame
            && suggestion.canRippleCut
    }

    func rippleCutFillerWord(_ suggestion: FillerWordCutSuggestion) {
        guard canApplyFillerWordCut(suggestion) else {
            fillerWordStatus = "This cut is stale or crosses a transition. Review the timeline and transcribe again if it changed."
            return
        }
        do {
            var updated = try EditEngine.rippleDelete(
                project,
                from: suggestion.timelineStartFrame,
                to: suggestion.timelineEndFrame
            )
            if let affectedCaption = project.captions.first(where: {
                $0.startFrame < suggestion.timelineEndFrame && $0.endFrame > suggestion.timelineStartFrame
            }),
               let captionIndex = updated.captions.firstIndex(where: { $0.id == affectedCaption.id }),
               let text = FillerWordDetector.removingFirstOccurrence(of: suggestion.match.word, from: affectedCaption.text) {
                if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    updated.captions.remove(at: captionIndex)
                } else {
                    updated.captions[captionIndex].text = text
                }
            }
            let insertionFrame = suggestion.timelineStartFrame
            commit { $0 = updated }
            selectedClipID = project.clips
                .filter { $0.trackID == suggestion.target.trackID }
                .first(where: { $0.timelineStartFrame <= insertionFrame && insertionFrame < $0.timelineEndFrame })?.id
            playheadFrame = min(insertionFrame, project.durationFrames)
            transcriptDraft = []
            transcriptTimedSpans = []
            transcriptWordsMatchDraft = false
            transcriptTarget = nil
            fillerWordCutSuggestions = []
            rebuildProgramPreview()
            speechStatus = "Removed “\(suggestion.match.word)” as one undoable ripple edit. Re-transcribe to refresh the draft."
            fillerWordStatus = speechStatus
        } catch {
            present(error)
        }
    }

    private func isCurrentTranscriptionTarget(_ target: SpeechTranscriptionTarget) -> Bool {
        guard selectedClipID == target.clipID,
              let clip = project.clips.first(where: { $0.id == target.clipID }) else { return false }
        return clip.assetID == target.assetID && clip.trackID == target.trackID
            && clip.sourceIn == target.sourceIn
            && clip.timelineStartFrame == target.timelineStartFrame
            && clip.durationFrames == target.durationFrames
    }

    func applyTranscriptDraft(replacingOverlappingCaptions: Bool) {
        guard canApplyTranscriptDraft, let target = transcriptTarget,
              let captionTrack = project.captionTrack else {
            speechStatus = "The selected clip changed while transcription was running. Review or discard the draft."
            return
        }
        let inserted = transcriptDraft.compactMap { cue -> Caption? in
            let text = cue.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard cue.startFrame < cue.endFrame, !text.isEmpty else { return nil }
            return Caption(trackID: captionTrack.id, startFrame: cue.startFrame, endFrame: cue.endFrame, text: text)
        }
        guard !inserted.isEmpty else {
            speechStatus = "The transcript has no caption text to apply."
            return
        }
        let clipEnd = target.timelineStartFrame + target.durationFrames
        commit { document in
            if replacingOverlappingCaptions {
                document.captions.removeAll { $0.startFrame < clipEnd && $0.endFrame > target.timelineStartFrame }
            }
            document.captions.append(contentsOf: inserted)
            document.captions.sort { $0.startFrame < $1.startFrame }
        }
        rebuildProgramPreview()
        transcriptDraft = []
        transcriptTimedSpans = []
        transcriptWordsMatchDraft = false
        fillerWordCutSuggestions = []
        transcriptTarget = nil
        speechStatus = "Applied \(inserted.count) transcript captions as one undoable edit."
    }

    func saveTranscriptDraft(to url: URL) {
        guard let track = project.captionTrack else { return }
        let captions = transcriptDraft.map {
            Caption(trackID: track.id, startFrame: $0.startFrame, endFrame: $0.endFrame, text: $0.text)
        }
        do {
            try SRTParser.encode(captions, frameRate: project.frameRate)
                .write(to: url, atomically: true, encoding: .utf8)
            speechStatus = "Saved transcript draft to \(url.lastPathComponent)."
        } catch {
            present(error)
        }
    }

    func toggleSourcePlayback() {
        if sourcePlayer.timeControlStatus == .playing { sourcePlayer.pause() }
        else { sourcePlayer.play() }
    }

    func setSourcePlayhead(seconds: Double) {
        guard seconds.isFinite else { return }
        let duration = max(0, selectedAsset?.duration.seconds ?? 0)
        let bounded = min(duration, max(0, seconds))
        sourcePlayheadSeconds = bounded
        sourcePlayer.seek(
            to: CMTime(seconds: bounded, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
    }

    func stepSourcePlayhead(byFrames offset: Int64) {
        let secondsPerFrame = 1 / max(project.frameRate.framesPerSecond, 1)
        setSourcePlayhead(seconds: sourcePlayheadSeconds + Double(offset) * secondsPerFrame)
    }

    func toggleProgramPlayback() {
        if programPlayer.timeControlStatus == .playing {
            programPlayer.pause()
            audioMeterReading = .silence
        }
        else { programPlayer.play() }
    }

    func setPlayhead(seconds: Double) {
        guard seconds.isFinite else { return }
        playheadFrame = max(0, Int64((seconds * project.frameRate.framesPerSecond).rounded()))
        seekProgram(to: playheadFrame)
    }

    func stepPlayhead(byFrames offset: Int64) {
        playheadFrame = min(project.durationFrames, max(0, playheadFrame + offset))
        seekProgram(to: playheadFrame)
    }

    func addTimelineMarker() {
        guard !isBusy else { return }
        let frame = min(max(0, playheadFrame), project.durationFrames)
        if let existing = (project.markers ?? []).first(where: { $0.frame == frame }) {
            selectTimelineMarker(existing)
            status = "Marker already exists at this frame"
            return
        }
        let marker = TimelineMarker(frame: frame, name: "Marker \((project.markers ?? []).count + 1)")
        commit { document in
            document.markers = ((document.markers ?? []) + [marker]).sorted { $0.frame < $1.frame }
        }
        selectTimelineMarker(marker)
        status = "Added marker at frame \(frame)"
    }

    func selectTimelineMarker(_ marker: TimelineMarker) {
        guard project.markers?.contains(where: { $0.id == marker.id }) == true else { return }
        endSelectedTitleStyleEditing()
        endCaptionStyleEditing()
        selectedTimelineMarkerID = marker.id
        selectedAssetID = nil
        selectedClipID = nil
        selectedTitleID = nil
        selectedCaptionID = nil
        playheadFrame = marker.frame
        seekProgram(to: marker.frame)
        status = "Marker · \(marker.name)"
    }

    func renameSelectedTimelineMarker(_ name: String) {
        let cleaned = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        guard !cleaned.isEmpty,
              let selectedTimelineMarkerID,
              let index = project.markers?.firstIndex(where: { $0.id == selectedTimelineMarkerID }),
              project.markers?[index].name != cleaned else { return }
        commit { document in
            var markers = document.markers ?? []
            markers[index].name = cleaned
            document.markers = markers
        }
        status = "Renamed marker"
    }

    func deleteSelectedTimelineMarker() {
        guard let selectedTimelineMarkerID,
              project.markers?.contains(where: { $0.id == selectedTimelineMarkerID }) == true else { return }
        commit { document in document.markers?.removeAll { $0.id == selectedTimelineMarkerID } }
        self.selectedTimelineMarkerID = nil
        status = "Removed marker"
    }

    func jumpToPreviousMarker() {
        guard let marker = (project.markers ?? []).filter({ $0.frame < playheadFrame }).max(by: { $0.frame < $1.frame }) else { return }
        selectTimelineMarker(marker)
    }

    func jumpToNextMarker() {
        guard let marker = (project.markers ?? []).filter({ $0.frame > playheadFrame }).min(by: { $0.frame < $1.frame }) else { return }
        selectTimelineMarker(marker)
    }

    func seekProgram(to frame: Int64) {
        let targetFrame = min(project.durationFrames, max(0, frame))
        if programPreviewSeekAnchorToken != nil {
            programPreviewSeekAnchorFrame = targetFrame
            programPreviewSeekAnchorRevision &+= 1
        }
        let time = project.frameRate.time(forFrame: targetFrame).cmTime
        programPlayer.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    private func restoreProgramPlayheadAfterPreviewRebuild(
        anchorToken: UUID,
        targetFrame: Int64,
        revision: UInt64,
        attempt: Int = 0
    ) {
        let boundedFrame = min(project.durationFrames, max(0, targetFrame))
        playheadFrame = boundedFrame
        let time = project.frameRate.time(forFrame: boundedFrame).cmTime
        programPlayer.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
            Task { @MainActor [weak self] in
                guard let self, self.programPreviewSeekAnchorToken == anchorToken else { return }
                let latestRevision = self.programPreviewSeekAnchorRevision
                let latestFrame = self.programPreviewSeekAnchorFrame ?? self.playheadFrame
                if latestRevision != revision || latestFrame != boundedFrame {
                    self.restoreProgramPlayheadAfterPreviewRebuild(
                        anchorToken: anchorToken,
                        targetFrame: latestFrame,
                        revision: latestRevision
                    )
                    return
                }
                guard finished else {
                    if attempt < 2 {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
                            guard let self, self.programPreviewSeekAnchorToken == anchorToken else { return }
                            self.restoreProgramPlayheadAfterPreviewRebuild(
                                anchorToken: anchorToken,
                                targetFrame: self.programPreviewSeekAnchorFrame ?? boundedFrame,
                                revision: self.programPreviewSeekAnchorRevision,
                                attempt: attempt + 1
                            )
                        }
                    } else {
                        self.playheadFrame = boundedFrame
                        self.programPreviewSeekAnchorFrame = nil
                        self.programPreviewSeekAnchorToken = nil
                        self.status = "Preview could not seek to frame \(boundedFrame)"
                    }
                    return
                }
                self.playheadFrame = boundedFrame
                self.programPreviewSeekAnchorFrame = nil
                self.programPreviewSeekAnchorToken = nil
            }
        }
    }

    func export(to url: URL) async {
        isBusy = true
        exportProgress = nil
        status = "Exporting video…"
        defer {
            isBusy = false
            exportProgress = nil
        }
        do {
            try await VideoExporter.export(project, to: url) { [weak self] fraction in
                guard let self else { return }
                exportProgress = fraction
                status = "Rendering video… \(Int((fraction * 100).rounded()))%"
            }
            status = "Exported \(url.lastPathComponent)"
        } catch {
            present(error)
        }
    }

    func exportFCPXML(to url: URL) {
        guard !isBusy else { return }
        let snapshot = project
        isBusy = true
        status = "Preparing FCPXML and subtitle references…"
        Task { [weak self] in
            do {
                let report = try await Task.detached(priority: .userInitiated) {
                    try FCPXMLExporter.export(snapshot, to: url)
                }.value
                guard let self else { return }
                self.fcpxmlExportReport = report
                self.status = "Exported FCPXML 1.10" + (report.subtitlesURL.map { " and \($0.lastPathComponent)" } ?? "")
            } catch {
                self?.present(error)
            }
            self?.isBusy = false
        }
    }

    func dismissFCPXMLExportReport() {
        fcpxmlExportReport = nil
    }

    func undo() {
        endCaptionStyleEditing()
        endSelectedTitleStyleEditing()
        endSelectedVideoAdjustmentEditing()
        endAudioTrackGainEditing()
        endSelectedAudioGainEditing()
        endSelectedColorAdjustmentEditing()
        guard let previous = undoHistory.popLast() else { return }
        cancelSilenceDetection(clearSuggestions: true)
        invalidateFillerWordSuggestions()
        redoHistory.append(project)
        project = previous
        hasUnsavedChanges = true
        preserveTimelineSelection(in: previous)
        rebuildProgramPreview()
        scheduleRecoveryCheckpoint()
        status = "Undo"
    }

    func redo() {
        endCaptionStyleEditing()
        endSelectedTitleStyleEditing()
        endSelectedVideoAdjustmentEditing()
        endAudioTrackGainEditing()
        endSelectedAudioGainEditing()
        endSelectedColorAdjustmentEditing()
        guard let next = redoHistory.popLast() else { return }
        cancelSilenceDetection(clearSuggestions: true)
        invalidateFillerWordSuggestions()
        undoHistory.append(project)
        project = next
        hasUnsavedChanges = true
        preserveTimelineSelection(in: next)
        rebuildProgramPreview()
        scheduleRecoveryCheckpoint()
        status = "Redo"
    }

    private func preserveTimelineSelection(in document: ProjectDocument) {
        if let selectedClipID, !document.clips.contains(where: { $0.id == selectedClipID }) {
            self.selectedClipID = nil
        }
        if let selectedTitleID, !(document.titles ?? []).contains(where: { $0.id == selectedTitleID }) {
            self.selectedTitleID = nil
        }
        if let selectedCaptionID, !document.captions.contains(where: { $0.id == selectedCaptionID }) {
            self.selectedCaptionID = nil
        }
        if let selectedTimelineMarkerID, !(document.markers ?? []).contains(where: { $0.id == selectedTimelineMarkerID }) {
            self.selectedTimelineMarkerID = nil
        }
    }

    func restoreRecovery() {
        guard let recovered = recoveryCandidate else { return }
        cancelSilenceDetection(clearSuggestions: true)
        resetTranscriptionState(clearDraft: true)
        sourcePlayer.pause()
        sourcePlayer.replaceCurrentItem(with: nil)
        sourceItemStatusObservation = nil
        sourceItemToken = nil
        sourcePreviewStatus = "No media selected"
        project = recovered
        let access = mediaAccessCoordinator.beginProject(recovered)
        mediaAccessMissingAssetIDs = access.missingAssetIDs
        for index in project.mediaAssets.indices {
            let id = project.mediaAssets[index].id
            if let authorizedURL = access.resolvedURLs[id] {
                project.mediaAssets[index].path = authorizedURL.path
            }
        }
        waveformTasks.values.forEach { $0.cancel() }
        waveformTasks.removeAll()
        waveformPeaks.removeAll()
        projectURL = nil
        hasUnsavedChanges = true
        selectedAssetID = recovered.mediaAssets.first?.id
        sourcePlayheadSeconds = 0
        if let firstAsset = project.mediaAssets.first, isMediaAuthorized(assetID: firstAsset.id) {
            loadSource(firstAsset)
        } else if !mediaAccessMissingAssetIDs.isEmpty {
            sourcePreviewStatus = "Choose the media folder to restore access"
            programPreviewStatus = "Media access required"
        }
        selectedClipID = nil
        selectedTitleID = nil
        selectedCaptionID = nil
        selectedTimelineMarkerID = nil
        transcriptAssemblySelection = []
        transcriptAssemblyOrder = []
        undoHistory = []
        redoHistory = []
        recoveryCandidate = nil
        if mediaAccessMissingAssetIDs.isEmpty { rebuildProgramPreview() }
        status = "Recovered \(recovered.name)"
    }

    func discardRecovery() {
        do {
            try ProjectRecoveryRepository.discard()
            recoveryCandidate = nil
            status = "Recovery checkpoint discarded"
        } catch {
            present(error)
        }
    }

    func writeRecoveryCheckpoint() {
        recoveryTask?.cancel()
        guard hasUnsavedChanges else { return }
        do {
            try ProjectRecoveryRepository.save(project)
        } catch {
            present(error)
        }
    }

    func projectEditorialRequest(
        for brief: String,
        visualProfiles: [ProjectMediaVisualProfile] = [],
        footageSegments: [ProjectEditorialFootageSegment] = []
    ) throws -> ProjectEditorialRequest {
        try entitlement.require(.projectAwareMentor)
        try entitlement.require(.autonomousRoughCuts)
        guard !project.mediaAssets.isEmpty else {
            throw ProjectEditorialPlanError.missingPrimaryAsset
        }
        return try ProjectEditorialContextBuilder.request(
            for: brief,
            in: project,
            visualProfiles: visualProfiles,
            footageSegments: footageSegments
        )
    }

    func applyProjectEditorialPlan(
        _ plan: ProjectEditorialPlan,
        from request: ProjectEditorialRequest,
        preparedSourceProject: ProjectDocument? = nil,
        expectedCurrentProjectToken: String? = nil
    ) throws {
        try entitlement.require(.projectAwareMentor)
        try entitlement.require(.autonomousRoughCuts)
        if let expectedCurrentProjectToken,
           try ProjectEditorialContextBuilder.snapshotToken(for: project) != expectedCurrentProjectToken {
            throw ProjectEditorialPlanError.staleProject
        }
        let compileSource = preparedSourceProject ?? project
        guard compileSource.id == project.id else { throw ProjectEditorialPlanError.staleProject }
        let updated = try ProjectEditorialPlanCompiler.compileForReview(plan, for: request, in: compileSource)
        sourcePlayer.pause()
        programPlayer.pause()
        commit { $0 = updated }
        projectURL = nil
        selectedClipID = nil
        selectedTitleID = nil
        selectedCaptionID = updated.captions.first?.id
        selectedTimelineMarkerID = nil
        playheadFrame = 0
        if let firstVideo = updated.clips.first(where: { clip in
            updated.tracks.first(where: { $0.id == clip.trackID })?.kind == .video
        }), let asset = updated.mediaAssets.first(where: { $0.id == firstVideo.assetID }) {
            selectedAssetID = asset.id
        }
        rebuildProgramPreview()
        status = "Built project-wide local AI edit"
    }

    func creativePlanRequest(for brief: String) -> CreativePlanRequest? {
        guard entitlement.allows(.naturalLanguageTimelineEdits) else { return nil }
        guard let selected = selectedClip,
              let selectedTrack = project.tracks.first(where: { $0.id == selected.trackID }),
              let asset = project.mediaAssets.first(where: { $0.id == selected.assetID }) else { return nil }
        let fps = project.frameRate.framesPerSecond
        let selectedContext = CreativePlanClipContext(
            clipID: selected.id,
            assetID: selected.assetID,
            assetName: asset.name,
            trackKind: selectedTrack.kind.rawValue,
            startSeconds: Double(selected.timelineStartFrame) / fps,
            durationSeconds: Double(selected.durationFrames) / fps,
            sourceInSeconds: selected.sourceIn.seconds
        )
        let oppositeKind: TimelineTrack.Kind = selectedTrack.kind == .video ? .audio : .video
        var linkedContext: CreativePlanClipContext?
        if let groupID = selected.linkedGroupID,
           let candidate = project.clips.first(where: { candidate in
                candidate.linkedGroupID == groupID
                    && project.tracks.first(where: { $0.id == candidate.trackID })?.kind == oppositeKind
           }),
           let linkedTrack = project.tracks.first(where: { $0.id == candidate.trackID }),
           let linkedAsset = project.mediaAssets.first(where: { $0.id == candidate.assetID }) {
            linkedContext = CreativePlanClipContext(
                clipID: candidate.id,
                assetID: candidate.assetID,
                assetName: linkedAsset.name,
                trackKind: linkedTrack.kind.rawValue,
                startSeconds: Double(candidate.timelineStartFrame) / fps,
                durationSeconds: Double(candidate.durationFrames) / fps,
                sourceInSeconds: candidate.sourceIn.seconds
            )
        }
        let rangeStart = selected.timelineStartFrame
        let rangeEnd = selected.timelineEndFrame
        let captionContext = CreativePlanContextBuilder.captions(
            from: project.captions,
            overlapping: rangeStart..<rangeEnd,
            frameRate: project.frameRate,
            maximumCount: 40
        )
        return CreativePlanRequest(
            creativeBrief: String(brief.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1_000)),
            frameRate: project.frameRate,
            projectDurationSeconds: Double(project.durationFrames) / fps,
            selectedClip: selectedContext,
            linkedClip: linkedContext,
            captions: Array(captionContext)
        )
    }

    /// Creates a path-free request for the narrowly supported project-wide
    /// audio-gain command. This operation needs clip IDs and mixer state, not a
    /// transcript, so it can be proposed even when speech support is absent.
    func projectAudioGainPlanRequest(for brief: String) -> CreativePlanRequest? {
        guard entitlement.allows(.naturalLanguageTimelineEdits),
              ProjectAudioGainCommand.parse(brief) != nil else { return nil }
        let fps = project.frameRate.framesPerSecond
        let contexts = project.clips
            .filter { clip in project.tracks.first(where: { $0.id == clip.trackID })?.kind == .audio }
            .sorted {
                if $0.timelineStartFrame != $1.timelineStartFrame { return $0.timelineStartFrame < $1.timelineStartFrame }
                return $0.id.uuidString < $1.id.uuidString
            }
            .compactMap { clip -> CreativePlanClipContext? in
                guard let asset = project.mediaAssets.first(where: { $0.id == clip.assetID }) else { return nil }
                return CreativePlanClipContext(
                    clipID: clip.id,
                    assetID: clip.assetID,
                    assetName: asset.name,
                    trackKind: "audio",
                    startSeconds: Double(clip.timelineStartFrame) / fps,
                    durationSeconds: Double(clip.durationFrames) / fps,
                    sourceInSeconds: clip.sourceIn.seconds
                )
            }
        guard let anchor = contexts.first,
              let projectSnapshotToken = try? ProjectEditorialContextBuilder.snapshotToken(for: project) else { return nil }
        return CreativePlanRequest(
            creativeBrief: String(brief.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1_000)),
            frameRate: project.frameRate,
            projectDurationSeconds: Double(project.durationFrames) / fps,
            selectedClip: anchor,
            isProjectScoped: true,
            projectAudioClips: contexts,
            projectSnapshotToken: projectSnapshotToken
        )
    }

    func applyCreativePlan(_ plan: CreativeEditPlan, from request: CreativePlanRequest) throws {
        try entitlement.require(.naturalLanguageTimelineEdits)
        if request.isProjectScoped {
            guard let expected = request.projectSnapshotToken,
                  try ProjectEditorialContextBuilder.snapshotToken(for: project) == expected else {
                throw CreativePlanValidationError.staleProject
            }
            if let command = ProjectAudioGainCommand.parse(request.creativeBrief),
               plan.operations.count != 1
                || plan.operations.first?.action != command.action.rawValue
                || plan.operations.first?.gainDB != command.gainDB {
                throw CreativePlanValidationError.projectWideActionRequired
            }
        } else if selectedClipID != request.selectedClip.clipID {
            throw CreativePlanValidationError.clipNotAllowed(request.selectedClip.clipID)
        }
        let updated = try CreativeEditPlanCompiler.compile(
            plan,
            in: project,
            permittedClipIDs: request.permittedClipIDs,
            allowProjectScope: request.isProjectScoped
        )
        commit { $0 = updated }
        rebuildProgramPreview()
        status = "Applied local edit plan"
    }

    private func commit(_ mutation: (inout ProjectDocument) -> Void) {
        endCaptionStyleEditing()
        endSelectedTitleStyleEditing()
        endSelectedVideoAdjustmentEditing()
        endAudioTrackGainEditing()
        endSelectedAudioFadeEditing()
        endSelectedAudioGainEditing()
        endSelectedColorAdjustmentEditing()
        cancelSilenceDetection(clearSuggestions: true)
        invalidateFillerWordSuggestions()
        undoHistory.append(project)
        if undoHistory.count > 100 { undoHistory.removeFirst() }
        redoHistory.removeAll()
        var updated = project
        mutation(&updated)
        let timelineEnd = updated.durationFrames
        updated.markers = (updated.markers ?? []).filter { $0.frame <= timelineEnd }
        updated.modifiedAt = Date()
        project = updated
        if let selectedTimelineMarkerID,
           updated.markers?.contains(where: { $0.id == selectedTimelineMarkerID }) != true {
            self.selectedTimelineMarkerID = nil
        }
        hasUnsavedChanges = true
        scheduleRecoveryCheckpoint()
    }

    private func scheduleRecoveryCheckpoint() {
        recoveryTask?.cancel()
        let checkpoint = project
        recoveryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            guard let self, hasUnsavedChanges else { return }
            do {
                try ProjectRecoveryRepository.save(checkpoint)
            } catch {
                present(error)
            }
        }
    }

    private func continuePendingProjectAction() {
        guard let action = pendingProjectAction else { return }
        pendingProjectAction = nil
        hasPendingProjectAction = false
        perform(action)
    }

    private func perform(_ action: PendingProjectAction) {
        switch action {
        case .newProject:
            beginNewProject()
        case .openProject(let url, let bookmark):
            loadProject(at: url, bookmark: bookmark)
        case .closeProject:
            showProjectLibrary()
        }
    }

    private func showProjectLibrary() {
        recoveryTask?.cancel()
        previewTask?.cancel()
        programLoadingTask?.cancel()
        programPreviewRequestToken = nil
        sourcePlayer.pause()
        programPlayer.pause()
        mediaAccessCoordinator.endProject(project.id)
        mediaAccessMissingAssetIDs = []
        isInWorkspace = false
        status = "Project library"
    }

    private func loadSource(_ media: MediaAsset, at time: RationalTime = .zero) {
        sourceLoadingTask?.cancel()
        sourceLoadingTask = nil
        sourcePlayheadSeconds = max(0, time.seconds)
        guard isMediaAuthorized(assetID: media.id) else {
            sourcePlayer.replaceCurrentItem(with: nil)
            sourcePlayheadSeconds = 0
            sourceItemStatusObservation = nil
            sourceItemToken = nil
            sourcePreviewStatus = "Choose the media folder to restore access"
            return
        }
        guard FileManager.default.fileExists(atPath: media.path) else {
            sourcePlayer.replaceCurrentItem(with: nil)
            sourcePlayheadSeconds = 0
            sourceItemStatusObservation = nil
            sourceItemToken = nil
            sourcePreviewStatus = "Media is missing"
            status = "Missing media: \(media.path)"
            return
        }
        sourcePlayer.pause()
        let token = UUID()
        sourceItemToken = token
        sourcePreviewStatus = "Preparing"
        sourceItemStatusObservation = nil
        sourcePlayer.replaceCurrentItem(with: nil)
        let item = AVPlayerItem(url: media.url)
        sourcePlayer.replaceCurrentItem(with: item)
        sourceItemStatusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            let itemStatus = item.status.rawValue
            let errorDescription = item.error?.localizedDescription
            Task { @MainActor [weak self] in
                guard let self, self.sourceItemToken == token else { return }
                switch itemStatus {
                case AVPlayerItem.Status.readyToPlay.rawValue:
                    self.sourceLoadingTask?.cancel()
                    self.sourceLoadingTask = nil
                    self.sourcePreviewStatus = "Ready"
                    self.sourcePlayheadSeconds = time.seconds
                    self.sourcePlayer.seek(to: time.cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
                case AVPlayerItem.Status.failed.rawValue:
                    self.sourceLoadingTask?.cancel()
                    self.sourceLoadingTask = nil
                    self.sourcePreviewStatus = "Unavailable: \(errorDescription ?? "Playback failed")"
                default:
                    self.sourcePreviewStatus = "Preparing"
                }
            }
        }
        sourceLoadingTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard let self,
                  self.sourceItemToken == token,
                  self.sourcePreviewStatus == "Preparing",
                  self.sourcePlayer.currentItem?.status == .unknown else { return }
            self.sourcePreviewStatus = "Taking longer than expected"
        }
    }

    private func requestAudioWaveforms() {
        let audioAssetIDs = Set(project.clips.compactMap { clip -> UUID? in
            project.tracks.first(where: { $0.id == clip.trackID })?.kind == .audio ? clip.assetID : nil
        })
        for asset in project.mediaAssets where audioAssetIDs.contains(asset.id) {
            requestWaveform(for: asset)
        }
    }

    func prepareTimelineAudioWaveforms() {
        requestAudioWaveforms()
    }

    private func requestWaveform(for asset: MediaAsset) {
        guard isMediaAuthorized(assetID: asset.id),
              FileManager.default.fileExists(atPath: asset.path),
              waveformPeaks[asset.id] == nil,
              waveformTasks[asset.id] == nil,
              project.clips.contains(where: { clip in
                  clip.assetID == asset.id && project.tracks.first(where: { $0.id == clip.trackID })?.kind == .audio
              }) else { return }
        waveformTasks[asset.id] = Task { [weak self] in
            defer { self?.waveformTasks.removeValue(forKey: asset.id) }
            do {
                let peaks = try await WaveformRepository.shared.peaks(for: asset.url, duration: asset.duration)
                guard let self, !Task.isCancelled else { return }
                self.waveformPeaks[asset.id] = peaks
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.waveformPeaks[asset.id] = []
            }
        }
    }

    private func rebuildProgramPreview() {
        previewTask?.cancel()
        programLoadingTask?.cancel()
        programLoadingTask = nil
        programItemStatusObservation = nil
        programItemToken = nil
        let requestToken = UUID()
        programPreviewRequestToken = requestToken
        programPreviewWarnings = []
        guard !project.clips.isEmpty else {
            programPreviewRequestToken = nil
            programPreviewSeekAnchorFrame = nil
            programPreviewSeekAnchorToken = nil
            programPlayer.pause()
            programPlayer.replaceCurrentItem(with: nil)
            programItemStatusObservation = nil
            programItemToken = nil
            programPreviewStatus = "No timeline clip"
            previewAudioMeter = nil
            previewAudioTrackMeters = [:]
            audioTrackMeterReadings = [:]
            audioMeterReading = .silence
            prepareSourceAndWaveforms()
            return
        }
        guard mediaAccessMissingAssetIDs.isEmpty else {
            programPreviewRequestToken = nil
            programPlayer.pause()
            programPlayer.replaceCurrentItem(with: nil)
            programPreviewStatus = "Media access required"
            previewAudioMeter = nil
            previewAudioTrackMeters = [:]
            audioTrackMeterReadings = [:]
            audioMeterReading = .silence
            return
        }
        programPreviewStatus = "Building preview"
        programLoadingTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard let self,
                  self.programPreviewRequestToken == requestToken,
                  ["Building preview", "Preparing", "Preparing player"].contains(self.programPreviewStatus) else { return }
            self.programPreviewStatus = "Taking longer than expected"
        }
        previewTask = Task { [weak self] in
            guard let self else { return }
            do {
                let composition = try await VideoExporter.makePreviewComposition(
                    project,
                    includeAudioMeter: true,
                    maximumPreviewDimension: 1_920,
                    allowUnavailableMediaLayers: true,
                    applyColorAdjustments: !colorPreviewBypassed
                )
                guard !Task.isCancelled, programPreviewRequestToken == requestToken else { return }
                programPreviewWarnings = composition.previewWarnings
                let item = AVPlayerItem(asset: composition.asset)
                item.videoComposition = composition.videoComposition
                item.audioMix = composition.audioMix
                let token = UUID()
                programItemToken = token
                programItemStatusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
                    let itemStatus = item.status.rawValue
                    let errorDescription = item.error?.localizedDescription
                    Task { @MainActor [weak self] in
                        guard let self, programItemToken == token else { return }
                        switch itemStatus {
                        case AVPlayerItem.Status.readyToPlay.rawValue:
                            programLoadingTask?.cancel()
                            programLoadingTask = nil
                            programPreviewStatus = "Ready"
                            if let anchorToken = programPreviewSeekAnchorToken {
                                restoreProgramPlayheadAfterPreviewRebuild(
                                    anchorToken: anchorToken,
                                    targetFrame: programPreviewSeekAnchorFrame ?? playheadFrame,
                                    revision: programPreviewSeekAnchorRevision
                                )
                            } else {
                                seekProgram(to: playheadFrame)
                            }
                            prepareSourceAndWaveforms()
                        case AVPlayerItem.Status.failed.rawValue:
                            programLoadingTask?.cancel()
                            programLoadingTask = nil
                            programPreviewStatus = "Unavailable: \(errorDescription ?? "Preview failed")"
                            prepareSourceAndWaveforms()
                        default:
                            programPreviewStatus = "Preparing player"
                        }
                    }
                }
                // Capture after composition work finishes, so playback or manual
                // scrubbing during the build remains the desired preview position.
                let seekAnchorToken = UUID()
                programPreviewSeekAnchorFrame = playheadFrame
                programPreviewSeekAnchorToken = seekAnchorToken
                programPreviewSeekAnchorRevision &+= 1
                programPlayer.pause()
                programPlayer.replaceCurrentItem(with: item)
                programPreviewStatus = "Preparing"
                previewAudioMeter = composition.audioMeterState
                previewAudioTrackMeters = composition.audioTrackMeterStates
                audioTrackMeterReadings = composition.audioTrackMeterStates.mapValues { $0.snapshot() }
                audioMeterReading = .silence
            } catch {
                guard !Task.isCancelled, programPreviewRequestToken == requestToken else { return }
                programLoadingTask?.cancel()
                programLoadingTask = nil
                programPlayer.replaceCurrentItem(with: nil)
                programPreviewWarnings = []
                previewAudioMeter = nil
                previewAudioTrackMeters = [:]
                audioTrackMeterReadings = [:]
                audioMeterReading = .silence
                programItemStatusObservation = nil
                programItemToken = nil
                programPreviewStatus = "Unavailable: \(error.localizedDescription)"
                prepareSourceAndWaveforms()
            }
        }
    }

    private func prepareSourceAndWaveforms() {
        if let selectedAsset, sourceItemToken == nil {
            loadSource(selectedAsset)
        }
        requestAudioWaveforms()
    }

    private func present(_ error: Error) {
        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        errorMessage = message
        status = message
    }
}
