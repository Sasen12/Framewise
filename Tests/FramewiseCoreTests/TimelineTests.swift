import Foundation
import AVFoundation
import AVFAudio
import CoreImage
import CoreMedia
import CoreVideo
import ImageIO
@testable import FramewiseCore
import Testing

@Suite("Timeline timing and project data")
struct TimelineTests {
    @Test
    func timelineRulerUsesAdaptiveIntervalsWithoutCrowdingLabels() {
        let closeView = TimelineRulerScale(pixelsPerSecond: 72, durationSeconds: 60)
        let mediumView = TimelineRulerScale(pixelsPerSecond: 18, durationSeconds: 600)
        let overview = TimelineRulerScale(pixelsPerSecond: 3, durationSeconds: 600)

        #expect(closeView.majorIntervalSeconds == 1)
        #expect(mediumView.majorIntervalSeconds == 5)
        #expect(overview.majorIntervalSeconds == 20)
        #expect(mediumView.majorTickSeconds(through: 27) == [0, 5, 10, 15, 20, 25])
        #expect(mediumView.minorTickSeconds(through: 11) == [1, 2, 3, 4, 6, 7, 8, 9, 11])
        #expect(overview.minorTickSeconds(through: 20) == [4, 8, 12, 16])
    }

    @Test
    func fitTimelineCalculatesVisibleScaleAndCapsLargeSequences() {
        let scale = TimelineRulerScale.fittedPixelsPerSecond(availableWidth: 1_440, durationSeconds: 600)
        #expect(abs(scale * 610 - 1_440) < 0.000_001)
        #expect(TimelineRulerScale.fittedPixelsPerSecond(
            availableWidth: 100,
            durationSeconds: 1,
            trailingBufferSeconds: 0
        ) == 72)
        #expect(TimelineRulerScale.fittedPixelsPerSecond(availableWidth: 0, durationSeconds: 20) == 1)

        let longSequence = TimelineRulerScale(pixelsPerSecond: 72, durationSeconds: 86_400)
        #expect(longSequence.majorTickSeconds(through: 86_400).count <= 601)
    }

    @Test
    func livePreviewSizeCapsLargeSourcesWithoutUpscaling() {
        #expect(VideoExporter.previewRenderSize(
            for: CGSize(width: 3_840, height: 2_160),
            maximumDimension: 1_920
        ) == CGSize(width: 1_920, height: 1_080))
        #expect(VideoExporter.previewRenderSize(
            for: CGSize(width: 2_160, height: 3_840),
            maximumDimension: 1_920
        ) == CGSize(width: 1_080, height: 1_920))
        #expect(VideoExporter.previewRenderSize(
            for: CGSize(width: 1_280, height: 720),
            maximumDimension: 1_920
        ) == CGSize(width: 1_280, height: 720))
    }

    @Test
    func livePreviewKeepsReadableBaseTrackWhenAnOverlayIsOffline() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "FramewisePreviewFallback-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let baseURL = directory.appending(path: "base.mov")
        try await makeTinyVideoFile(at: baseURL)

        var project = ProjectDocument(name: "Preview fallback")
        let baseTrack = project.videoTrack!
        let overlayTrack = TimelineTrack(name: "V2", kind: .video)
        let baseAsset = MediaAsset(
            name: "base.mov",
            path: baseURL.path,
            duration: RationalTime(value: 1, timescale: 1),
            width: 64,
            height: 36,
            nominalFrameRate: 25
        )
        let missingAsset = MediaAsset(
            name: "offline-overlay.mov",
            path: directory.appending(path: "offline-overlay.mov").path,
            duration: RationalTime(value: 1, timescale: 1),
            width: 64,
            height: 36,
            nominalFrameRate: 25
        )
        project.tracks.append(overlayTrack)
        project.mediaAssets = [baseAsset, missingAsset]
        project.clips = [
            TimelineClip(assetID: baseAsset.id, trackID: baseTrack.id, timelineStartFrame: 0, durationFrames: 25),
            TimelineClip(assetID: missingAsset.id, trackID: overlayTrack.id, timelineStartFrame: 0, durationFrames: 25)
        ]

        let preview = try await VideoExporter.makePreviewComposition(
            project,
            maximumPreviewDimension: 1920,
            allowUnavailableMediaLayers: true
        )

        #expect(preview.asset.tracks(withMediaType: .video).count == 1)
        #expect(preview.previewWarnings == ["Video layer unavailable: offline-overlay.mov"])
        await #expect(throws: (any Error).self) {
            _ = try await VideoExporter.makePreviewComposition(project)
        }
    }

    @Test
    func downscaledPreviewKeepsTheEntireSourceFrameVisible() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "FramewisePreviewDownscale-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let sourceURL = directory.appending(path: "source.mov")
        try await makeTinyVideoFile(at: sourceURL)
        var project = ProjectDocument(name: "Downscaled preview")
        let track = try #require(project.videoTrack)
        let asset = MediaAsset(
            name: sourceURL.lastPathComponent,
            path: sourceURL.path,
            duration: RationalTime(value: 1, timescale: 1),
            width: 64,
            height: 36,
            nominalFrameRate: 25
        )
        project.mediaAssets = [asset]
        project.clips = [TimelineClip(assetID: asset.id, trackID: track.id, timelineStartFrame: 0, durationFrames: 25)]

        let preview = try await VideoExporter.makePreviewComposition(project, maximumPreviewDimension: 32)
        let generator = AVAssetImageGenerator(asset: preview.asset)
        generator.videoComposition = preview.videoComposition
        let frame = try generator.copyCGImage(at: CMTime(value: 5, timescale: 25), actualTime: nil)
        #expect(frame.width == 32)
        #expect(frame.height == 18)

        let corner = CGRect(x: frame.width - 1, y: frame.height - 1, width: 1, height: 1)
        let pixelImage = CIImage(cgImage: frame).cropped(to: corner)
        var pixel = [UInt8](repeating: 0, count: 4)
        CIContext().render(
            pixelImage,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: corner,
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        #expect(pixel[0] > 40 || pixel[1] > 40 || pixel[2] > 40)
    }

    @Test(arguments: [
        (FrameRate.fps24, Int64(24), 1.0),
        (FrameRate.fps25, Int64(25), 1.0),
        (FrameRate.fps30, Int64(30), 1.0),
        (FrameRate.fps2997, Int64(30_000), 1_001.0)
    ])
    func frameConversion(rate: FrameRate, frame: Int64, expectedSeconds: Double) {
        let time = rate.time(forFrame: frame)
        #expect(abs(time.seconds - expectedSeconds) < 0.000_001)
        #expect(rate.frame(for: time) == frame)
    }

    @Test
    func sourceFrameRateDetectionPreservesExactRationalRates() {
        let rate5994 = FrameRate.detectedSourceRate(
            frameDuration: RationalTime(value: 1_001, timescale: 60_000),
            nominalRate: 59.94
        )
        let rate60 = FrameRate.detectedSourceRate(
            frameDuration: RationalTime(value: 1, timescale: 60),
            nominalRate: 60
        )
        let rate120 = FrameRate.detectedSourceRate(
            frameDuration: RationalTime(value: 1, timescale: 120),
            nominalRate: 120
        )

        #expect(rate5994 == .fps5994)
        #expect(rate60 == .fps60)
        #expect(rate120 == .fps120)
        #expect(rate5994?.isEquivalent(to: .fps60) == false)
        #expect(!FrameRate(numerator: 5_994, denominator: 100).isEquivalent(to: .fps5994))
        #expect(!FrameRate(numerator: 5_994, denominator: 100).isSupportedProjectRate)
        #expect(rate5994?.isSupportedProjectRate == true)
        #expect(rate60?.isSupportedProjectRate == true)
        #expect(rate120?.isSupportedProjectRate == true)
        #expect(FrameRate.detectedSourceRate(frameDuration: nil, nominalRate: 60) == nil)
        #expect(FrameRate.detectedSourceRate(
            frameDuration: RationalTime(value: 1_001, timescale: 60_000),
            nominalRate: 60
        ) == nil)

        let unusualRate = FrameRate.detectedSourceRate(
            frameDuration: RationalTime(value: 1, timescale: 40),
            nominalRate: 40
        )
        #expect(unusualRate == FrameRate(numerator: 40))
        #expect(unusualRate?.isSupportedProjectRate == false)
    }

    @Test
    func firstVideoFrameRatePolicyIsOneTimeAndKeepsUnknownOrMatchingRatesQuiet() throws {
        var project = ProjectDocument(name: "Rate choice")
        let audio = MediaAsset(name: "audio.wav", path: "/tmp/audio.wav", duration: .zero)
        let matching = MediaAsset(
            name: "matching.mov", path: "/tmp/matching.mov", duration: .zero,
            hasVideo: true, sourceFrameRate: .fps25
        )
        let mismatch = MediaAsset(
            name: "camera.mov", path: "/tmp/camera.mov", duration: .zero,
            hasVideo: true, sourceFrameRate: .fps60
        )
        let supportedMismatch = MediaAsset(
            name: "camera-30.mov", path: "/tmp/camera-30.mov", duration: .zero,
            hasVideo: true, sourceFrameRate: .fps30
        )
        let supportedHighRate = MediaAsset(
            name: "camera-120.mov", path: "/tmp/camera-120.mov", duration: .zero,
            hasVideo: true, sourceFrameRate: .fps120
        )
        let supportedFractionalRate = MediaAsset(
            name: "camera-5994.mov", path: "/tmp/camera-5994.mov", duration: .zero,
            hasVideo: true, sourceFrameRate: .fps5994
        )
        let unknown = MediaAsset(name: "variable.mov", path: "/tmp/variable.mov", duration: .zero, hasVideo: true)
        let unsupported = MediaAsset(
            name: "unusual.mov", path: "/tmp/unusual.mov", duration: .zero,
            hasVideo: true, sourceFrameRate: FrameRate(numerator: 40)
        )

        #expect(project.firstVideoFrameRateCheckCompleted == false)
        #expect(!FrameRateImportPolicy.shouldEvaluateFirstVideo(audio, in: project))
        #expect(FrameRateImportPolicy.shouldEvaluateFirstVideo(matching, in: project))
        #expect(FrameRateImportPolicy.suggestion(for: matching, in: project) == nil)
        #expect(FrameRateImportPolicy.suggestion(for: unknown, in: project) == nil)
        let validSuggestion = try #require(FrameRateImportPolicy.suggestion(for: mismatch, in: project))
        #expect(validSuggestion.canMatch)
        let supportedSuggestion = try #require(FrameRateImportPolicy.suggestion(for: supportedMismatch, in: project))
        #expect(supportedSuggestion.canMatch)
        #expect(try #require(FrameRateImportPolicy.suggestion(for: supportedHighRate, in: project)).canMatch)
        #expect(try #require(FrameRateImportPolicy.suggestion(for: supportedFractionalRate, in: project)).canMatch)
        #expect(!FrameRate.fps5994.isEquivalent(to: .fps60))
        let unsupportedSuggestion = try #require(FrameRateImportPolicy.suggestion(for: unsupported, in: project))
        #expect(!unsupportedSuggestion.canMatch)

        project.firstVideoFrameRateCheckCompleted = true
        #expect(!FrameRateImportPolicy.shouldEvaluateFirstVideo(mismatch, in: project))
        #expect(FrameRateImportPolicy.isUnedited(project))
        project.clips.append(TimelineClip(
            assetID: mismatch.id,
            trackID: project.videoTrack!.id,
            timelineStartFrame: 0,
            durationFrames: 25
        ))
        #expect(!FrameRateImportPolicy.isUnedited(project))
    }

    @Test(arguments: [FrameRate.fps60, FrameRate.fps120])
    func importerAndPreviewPreserveMatchedRates(_ rate: FrameRate) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "FramewiseRateMatch-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appending(path: "source-\(Int(rate.framesPerSecond)).mov")
        try await makeTinyVideoFile(at: sourceURL, width: 64, height: 36, frameRate: rate)

        let imported = try await MediaImporter.inspect(sourceURL)
        #expect(imported.hasVideo == true)
        #expect(imported.sourceFrameRate?.isEquivalent(to: rate) == true)

        var project = ProjectDocument(name: "Rate preview", frameRate: rate)
        let track = try #require(project.videoTrack)
        project.mediaAssets = [imported]
        project.clips = [TimelineClip(
            assetID: imported.id,
            trackID: track.id,
            timelineStartFrame: 0,
            durationFrames: Int64(rate.framesPerSecond.rounded())
        )]
        let preview = try await VideoExporter.makePreviewComposition(project, maximumPreviewDimension: 64)
        #expect(CMTimeCompare(preview.videoComposition.frameDuration, rate.time(forFrame: 1).cmTime) == 0)
    }

    @Test(arguments: [FrameRate.fps24, FrameRate.fps25, FrameRate.fps2997, FrameRate.fps30, FrameRate.fps5994, FrameRate.fps60, FrameRate.fps120])
    func quickTimeExportPreservesSupportedProjectRate(_ rate: FrameRate) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "FramewiseRateExport-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let sourceURL = directory.appending(path: "source.mov")
        let outputURL = directory.appending(path: "export.mov")
        try await makeTinyVideoFile(at: sourceURL, width: 64, height: 36, frameRate: rate)
        let imported = try await MediaImporter.inspect(sourceURL)
        let project = ProjectDocument(
            name: "Export rate verification",
            frameRate: rate
        )
        var populated = project
        populated.mediaAssets = [imported]
        populated.clips = [TimelineClip(
            assetID: imported.id,
            trackID: try #require(populated.videoTrack).id,
            timelineStartFrame: 0,
            durationFrames: Int64(rate.framesPerSecond.rounded())
        )]

        try await VideoExporter.export(populated, to: outputURL)
        let exported = try await MediaImporter.inspect(outputURL)
        #expect(exported.sourceFrameRate?.isEquivalent(to: rate) == true)
    }

    @Test(arguments: [FrameRate.fps5994, FrameRate.fps60, FrameRate.fps120])
    func highRateExportKeepsMovingFramesAndAudioInSync(_ rate: FrameRate) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "FramewiseHighRateAV-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let sourceURL = directory.appending(path: "moving.mov")
        let audioURL = directory.appending(path: "audio.caf")
        let outputURL = directory.appending(path: "matched.mov")
        try await makeTinyVideoFile(at: sourceURL, width: 96, height: 54, frameRate: rate, movingPattern: true)
        try makeTinyAudioFile(at: audioURL)
        let picture = try await MediaImporter.inspect(sourceURL)
        let tone = try await MediaImporter.inspect(audioURL)
        #expect(picture.sourceFrameRate?.isEquivalent(to: rate) == true)

        var project = ProjectDocument(name: "High-rate audio and motion", frameRate: rate)
        let videoTrack = try #require(project.videoTrack)
        let audioTrack = try #require(project.audioTrack)
        let frames = Int64(rate.framesPerSecond.rounded())
        project.mediaAssets = [picture, tone]
        project.clips = [
            TimelineClip(assetID: picture.id, trackID: videoTrack.id, timelineStartFrame: 0, durationFrames: frames),
            TimelineClip(assetID: tone.id, trackID: audioTrack.id, timelineStartFrame: 0,
                         durationFrames: min(frames, Int64(rate.framesPerSecond.rounded(.down))))
        ]

        try await VideoExporter.export(project, to: outputURL)
        let exported = try await MediaImporter.inspect(outputURL)
        #expect(exported.sourceFrameRate?.isEquivalent(to: rate) == true)
        let asset = AVURLAsset(url: outputURL)
        let tracks = try await asset.load(.tracks)
        let audioOut = try #require(tracks.first(where: { $0.mediaType == .audio }))
        let audioRange = try await audioOut.load(.timeRange)
        let expectedDuration = project.frameRate.time(forFrame: project.durationFrames).seconds
        #expect(abs(audioRange.duration.seconds - expectedDuration) <= max(0.04, rate.time(forFrame: 1).seconds * 1.5))
        let audioLevel = try await LoudnessAnalyzer.measure(
            url: outputURL,
            sourceRange: CMTimeRange(start: .zero, duration: CMTime(seconds: min(0.8, expectedDuration), preferredTimescale: 48_000))
        )
        #expect(audioLevel.samplePeakDBFS > -50)

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let first = try generator.copyCGImage(at: rate.time(forFrame: 3).cmTime, actualTime: nil)
        let laterFrame = Int64((rate.framesPerSecond * 0.6).rounded())
        let later = try generator.copyCGImage(at: rate.time(forFrame: laterFrame).cmTime, actualTime: nil)
        #expect(differingPixelCount(first, later) > 100, "A later exported frame should contain different image content, not a duplicated still.")
    }

    @Test
    func frameRateChoiceAndNewMediaMetadataRemainProjectCompatible() throws {
        var project = ProjectDocument(name: "Matched rate", frameRate: .fps120)
        project.firstVideoFrameRateCheckCompleted = true
        let video = MediaAsset(
            name: "120fps.mov", path: "/tmp/120fps.mov", duration: RationalTime(value: 1, timescale: 1),
            hasVideo: true, width: 3_840, height: 2_160, nominalFrameRate: 120, sourceFrameRate: .fps120
        )
        project.mediaAssets = [video]
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "Matched.frameproj")
        try ProjectRepository.save(project, to: file)
        let loaded = try ProjectRepository.load(from: file)

        #expect(loaded.frameRate == .fps120)
        #expect(loaded.firstVideoFrameRateCheckCompleted == true)
        #expect(loaded.mediaAssets.first?.hasVideo == true)
        #expect(loaded.mediaAssets.first?.sourceFrameRate == .fps120)

        var oldProjectObject = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(ProjectDocument())) as? [String: Any])
        oldProjectObject.removeValue(forKey: "firstVideoFrameRateCheckCompleted")
        let oldProject = try JSONDecoder().decode(ProjectDocument.self, from: JSONSerialization.data(withJSONObject: oldProjectObject))
        #expect(oldProject.firstVideoFrameRateCheckCompleted == nil)

        var oldAssetObject = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(video)) as? [String: Any])
        oldAssetObject.removeValue(forKey: "hasVideo")
        oldAssetObject.removeValue(forKey: "sourceFrameRate")
        let oldAsset = try JSONDecoder().decode(MediaAsset.self, from: JSONSerialization.data(withJSONObject: oldAssetObject))
        #expect(oldAsset.hasVideo == nil)
        #expect(oldAsset.sourceFrameRate == nil)
    }

    @Test
    func splitPreservesTimelineAndSourceContinuity() throws {
        let assetID = UUID()
        let trackID = UUID()
        let clip = TimelineClip(
            assetID: assetID,
            trackID: trackID,
            timelineStartFrame: 100,
            durationFrames: 250,
            sourceIn: RationalTime(value: 3, timescale: 2)
        )

        let (left, right) = try EditEngine.split(clip, at: 225, frameRate: .fps25)

        #expect(left.timelineStartFrame == 100)
        #expect(left.durationFrames == 125)
        #expect(right.timelineStartFrame == 225)
        #expect(right.durationFrames == 125)
        #expect(left.timelineEndFrame == right.timelineStartFrame)
        #expect(abs(right.sourceIn.seconds - 6.5) < 0.000_001)
    }

    @Test
    func srtParsesAndRoundTripsAtProjectFrameRate() throws {
        let trackID = UUID()
        let source = """
        1
        00:00:01,200 --> 00:00:02,800
        First caption

        2
        00:00:03,000 --> 00:00:04,000
        Second caption
        """

        let captions = try SRTParser.parse(source, frameRate: .fps25, trackID: trackID)
        #expect(captions.count == 2)
        #expect(captions[0].startFrame == 30)
        #expect(captions[0].endFrame == 70)
        #expect(captions[1].text == "Second caption")

        let encoded = SRTParser.encode(captions, frameRate: .fps25)
        let reparsed = try SRTParser.parse(encoded, frameRate: .fps25, trackID: trackID)
        #expect(reparsed.map(\.startFrame) == captions.map(\.startFrame))
        #expect(reparsed.map(\.endFrame) == captions.map(\.endFrame))
    }

    @Test
    func projectPersistsWithSchemaAndRationalMediaTime() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "Sample.frameproj")
        var project = ProjectDocument(name: "Persistence", frameRate: .fps2997)
        let asset = MediaAsset(
            name: "interview.mov",
            path: "/tmp/interview.mov",
            duration: RationalTime(value: 1_100, timescale: 1)
        )
        project.mediaAssets.append(asset)
        project.clips.append(TimelineClip(
            assetID: asset.id,
            trackID: project.videoTrack!.id,
            timelineStartFrame: 0,
            durationFrames: 30_000,
            sourceIn: RationalTime(value: 1, timescale: 3),
            colorAdjustment: ColorAdjustment(exposureEV: 0.5, contrast: 1.1, saturation: 0.8),
            audioNormalizationGainDB: -4.5,
            integratedLoudnessLUFS: -18.2,
            normalizationTargetLUFS: -16
        ))
        let importantCue = Caption(
            trackID: project.captionTrack!.id,
            startFrame: 40,
            endFrame: 70,
            text: "Key customer statement",
            isImportant: true
        )
        project.captions = [importantCue]

        try ProjectRepository.save(project, to: file)
        let loaded = try ProjectRepository.load(from: file)

        #expect(loaded.schemaVersion == ProjectDocument.currentSchemaVersion)
        #expect(loaded.frameRate == .fps2997)
        #expect(loaded.clips.first?.sourceIn == RationalTime(value: 1, timescale: 3))
        #expect(loaded.clips.first?.colorAdjustment == ColorAdjustment(exposureEV: 0.5, contrast: 1.1, saturation: 0.8))
        #expect(loaded.clips.first?.audioNormalizationGainDB == -4.5)
        #expect(loaded.clips.first?.integratedLoudnessLUFS == -18.2)
        #expect(loaded.clips.first?.normalizationTargetLUFS == -16)
        #expect(loaded.captions == [importantCue])
        #expect(loaded.durationFrames == 30_000)
    }

    @Test
    func titleAndCaptionStylesRoundTripAndExtendProjectDuration() throws {
        var project = ProjectDocument(name: "Title test")
        let title = TitleOverlay(
            trackID: project.titleTrack!.id,
            startFrame: 12,
            endFrame: 112,
            text: "Opening title",
            fontName: "Avenir Next",
            foreground: RGBAColor(red: 1, green: 0.82, blue: 0.3),
            background: RGBAColor(red: 0.05, green: 0.12, blue: 0.25, alpha: 0.72),
            verticalPositionFraction: 0.7
        )
        project.titles = [title]
        project.captionStyle = CaptionStyle(
            fontName: "Georgia",
            fontScale: 0.055,
            foreground: RGBAColor(red: 0.55, green: 0.82, blue: 1),
            background: RGBAColor(red: 0.16, green: 0.18, blue: 0.21, alpha: 0.72)
        )

        let data = try JSONEncoder().encode(project)
        let loaded = try JSONDecoder().decode(ProjectDocument.self, from: data)
        try EditEngine.validate(loaded)

        #expect(loaded.titles?.first == title)
        #expect(loaded.captionStyle == project.captionStyle)
        #expect(loaded.durationFrames == 112)
    }

    @Test
    func versionOneProjectMigratesLegacyBlackCaptionBackplateToPlainText() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: "Legacy.frameproj")
        var project = ProjectDocument(name: "Legacy captions")
        project.schemaVersion = 1
        project.captionStyle = CaptionStyle(
            background: RGBAColor(red: 0, green: 0, blue: 0, alpha: 0.72)
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(project).write(to: file)

        let loaded = try ProjectRepository.load(from: file)

        #expect(loaded.schemaVersion == ProjectDocument.currentSchemaVersion)
        #expect(loaded.captionStyle?.background == CaptionStyle().background)
    }

    @Test
    func versionTwoProjectMigratesLegacyBlackCaptionBackplateToPlainText() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: "LegacyV2.frameproj")
        var project = ProjectDocument(name: "Legacy captions")
        project.schemaVersion = 2
        project.captionStyle = CaptionStyle(
            background: RGBAColor(red: 0, green: 0, blue: 0, alpha: 0.72)
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(project).write(to: file)

        let loaded = try ProjectRepository.load(from: file)

        #expect(loaded.schemaVersion == ProjectDocument.currentSchemaVersion)
        #expect(loaded.captionStyle?.background == CaptionStyle().background)
    }

    @Test
    func versionTwoProjectKeepsIntentionalCaptionBackplate() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: "StyledV2.frameproj")
        var project = ProjectDocument(name: "Styled captions")
        project.schemaVersion = 2
        let customBackplate = RGBAColor(red: 0, green: 0, blue: 0, alpha: 0.55)
        project.captionStyle = CaptionStyle(background: customBackplate)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(project).write(to: file)

        let loaded = try ProjectRepository.load(from: file)

        #expect(loaded.schemaVersion == ProjectDocument.currentSchemaVersion)
        #expect(loaded.captionStyle?.background == customBackplate)
    }

    @Test
    func versionOneProjectKeepsCustomCaptionBackplateColors() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: "Custom.frameproj")
        var project = ProjectDocument(name: "Custom captions")
        project.schemaVersion = 1
        let customBackplate = RGBAColor(red: 0.14, green: 0.18, blue: 0.24, alpha: 0.72)
        project.captionStyle = CaptionStyle(background: customBackplate)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(project).write(to: file)

        let loaded = try ProjectRepository.load(from: file)

        #expect(loaded.schemaVersion == ProjectDocument.currentSchemaVersion)
        #expect(loaded.captionStyle?.background == customBackplate)
    }

    @Test
    func olderProjectWithoutTitleCollectionStillDecodes() throws {
        let data = try JSONEncoder().encode(ProjectDocument(name: "Older project"))
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "titles")
        let olderData = try JSONSerialization.data(withJSONObject: object)

        let loaded = try JSONDecoder().decode(ProjectDocument.self, from: olderData)
        #expect(loaded.name == "Older project")
        #expect(loaded.titles == nil)
        try EditEngine.validate(loaded)
    }

    @Test
    func titleOverlayMustHaveValidTrackAndTimeRange() throws {
        var project = ProjectDocument()
        let titleTrack = project.titleTrack!
        project.titles = [TitleOverlay(trackID: titleTrack.id, startFrame: 20, endFrame: 10)]

        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }
    }

    @Test
    func insertingTitleCreatesAndUsesMissingTitleTrack() throws {
        var project = ProjectDocument(name: "Project without a title lane")
        project.tracks.removeAll(where: { $0.kind == .titles })
        project.titles = nil

        let title = project.insertTitle(startFrame: 0, endFrame: 100)

        #expect(project.titleTrack?.name == "T1")
        #expect(project.titleTrack?.id == title.trackID)
        #expect(project.titles == [title])
        try EditEngine.validate(project)
    }

    @Test
    func colorAdjustmentRejectsValuesOutsideEditorRanges() throws {
        var project = ProjectDocument()
        let asset = MediaAsset(name: "color.mp4", path: "/tmp/color.mp4", duration: RationalTime(value: 5, timescale: 1))
        project.mediaAssets.append(asset)
        project.clips.append(TimelineClip(
            assetID: asset.id,
            trackID: project.videoTrack!.id,
            timelineStartFrame: 0,
            durationFrames: 125,
            colorAdjustment: ColorAdjustment(exposureEV: 3)
        ))

        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }

        project.clips[0].colorAdjustment = ColorAdjustment(temperature: 2_501)
        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }
        project.clips[0].colorAdjustment = ColorAdjustment(highlightRecovery: 1.01)
        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }
        project.clips[0].colorAdjustment = ColorAdjustment(liftWheel: ColorWheelAdjustment(x: 1.1))
        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }
        project.clips[0].colorAdjustment = ColorAdjustment(curves: ColorCurveSet(master: [
            ColorCurvePoint(x: 0, y: 0), ColorCurvePoint(x: 0.8, y: 0.7), ColorCurvePoint(x: 0.6, y: 1)
        ]))
        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }
    }

    @Test
    func colorAdjustmentDecodesLegacyAndRoundTripsExtendedValues() throws {
        let legacyJSON = Data(#"{"exposureEV":0.5,"contrast":1.1,"saturation":0.8}"#.utf8)
        let legacy = try JSONDecoder().decode(ColorAdjustment.self, from: legacyJSON)
        #expect(legacy == ColorAdjustment(exposureEV: 0.5, contrast: 1.1, saturation: 0.8))

        let grade = ColorAdjustment(
            exposureEV: -0.35,
            contrast: 1.12,
            saturation: 0.92,
            temperature: 1_250,
            tint: -18,
            highlightRecovery: 0.35,
            shadowLift: 0.2,
            liftWheel: ColorWheelAdjustment(x: -0.15, y: 0.2, luminance: 0.08),
            gammaWheel: ColorWheelAdjustment(x: 0.1, y: -0.12, luminance: 0.04),
            gainWheel: ColorWheelAdjustment(x: 0.18, y: 0.05, luminance: 0.02),
            offsetWheel: ColorWheelAdjustment(x: -0.05, y: 0.04, luminance: -0.01),
            curves: ColorCurveSet(master: [ColorCurvePoint(x: 0, y: 0), ColorCurvePoint(x: 0.45, y: 0.5), ColorCurvePoint(x: 1, y: 1)], red: [ColorCurvePoint(x: 0, y: 0), ColorCurvePoint(x: 1, y: 0.95)])
        )
        let roundTrip = try JSONDecoder().decode(ColorAdjustment.self, from: JSONEncoder().encode(grade))
        #expect(roundTrip == grade)
    }

    @Test
    @MainActor
    func colorGradeMatchesInPreviewAndRenderedExport() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "FramewiseColorGradeParity-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let sourceURL = directory.appending(path: "source.mov")
        let outputURL = directory.appending(path: "graded.mov")
        try await makeTinyVideoFile(at: sourceURL)
        var project = ProjectDocument(name: "Color grade parity")
        let track = try #require(project.videoTrack)
        let asset = MediaAsset(
            name: sourceURL.lastPathComponent,
            path: sourceURL.path,
            duration: RationalTime(value: 1, timescale: 1),
            width: 64,
            height: 36,
            nominalFrameRate: 25
        )
        project.mediaAssets = [asset]
        project.clips = [TimelineClip(
            assetID: asset.id,
            trackID: track.id,
            timelineStartFrame: 0,
            durationFrames: 25,
            colorAdjustment: ColorAdjustment(
                temperature: 1_500,
                tint: 32,
                highlightRecovery: 0.3,
                shadowLift: 0.25,
                liftWheel: ColorWheelAdjustment(x: -0.12, y: 0.18, luminance: 0.04),
                gammaWheel: ColorWheelAdjustment(x: 0.08, y: -0.06, luminance: 0.025),
                gainWheel: ColorWheelAdjustment(x: 0.1, y: -0.08, luminance: 0.03),
                offsetWheel: ColorWheelAdjustment(x: -0.04, y: 0.035, luminance: -0.01),
                curves: ColorCurveSet(master: [ColorCurvePoint(x: 0, y: 0.04), ColorCurvePoint(x: 0.5, y: 0.55), ColorCurvePoint(x: 1, y: 1)])
            )
        )]

        var ungradedProject = project
        ungradedProject.clips[0].colorAdjustment = nil
        let ungraded = try await VideoExporter.makePreviewComposition(ungradedProject, maximumPreviewDimension: 64)
        let ungradedPixel = try sampleCenterPixel(in: ungraded.asset, videoComposition: ungraded.videoComposition)
        let preview = try await VideoExporter.makePreviewComposition(project, maximumPreviewDimension: 64)
        let previewPixel = try sampleCenterPixel(in: preview.asset, videoComposition: preview.videoComposition)
        let bypassed = try await VideoExporter.makePreviewComposition(
            project, maximumPreviewDimension: 64, applyColorAdjustments: false
        )
        let bypassedPixel = try sampleCenterPixel(in: bypassed.asset, videoComposition: bypassed.videoComposition)
        var reportedProgress: [Double] = []
        try await VideoExporter.export(project, to: outputURL) { fraction in
            reportedProgress.append(fraction)
        }
        let exportedPixel = try sampleCenterPixel(in: AVURLAsset(url: outputURL))

        if #available(macOS 15.0, *) {
            #expect(!reportedProgress.isEmpty)
            #expect(reportedProgress.allSatisfy { (0 ... 1).contains($0) })
            #expect(zip(reportedProgress, reportedProgress.dropFirst()).allSatisfy { $0 <= $1 })
        } else {
            #expect(reportedProgress.isEmpty)
        }
        let previewDifference = zip(ungradedPixel, previewPixel).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        #expect(previewDifference > 8)
        #expect(zip(ungradedPixel, bypassedPixel).allSatisfy { pair in abs(Int(pair.0) - Int(pair.1)) <= 2 })
        #expect(zip(previewPixel, exportedPixel).allSatisfy { pair in abs(Int(pair.0) - Int(pair.1)) <= 40 })
    }

    @Test
    func gradingOtherTimelineShotsDoesNotChangeNeutralShotInPreviewOrExport() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "FramewiseNeutralShotIsolation-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let sourceURL = directory.appending(path: "source.mov")
        try await makeTinyVideoFile(at: sourceURL)
        var project = ProjectDocument(name: "Neutral shot isolation")
        let track = try #require(project.videoTrack)
        let overlayTrack = TimelineTrack(name: "V2", kind: .video)
        project.tracks.append(overlayTrack)
        let asset = MediaAsset(
            name: sourceURL.lastPathComponent,
            path: sourceURL.path,
            duration: RationalTime(value: 1, timescale: 1),
            width: 64,
            height: 36,
            nominalFrameRate: 25
        )
        project.mediaAssets = [asset]
        let primaryClips = [
            TimelineClip(
                assetID: asset.id,
                trackID: track.id,
                timelineStartFrame: 0,
                durationFrames: 25,
                colorAdjustment: ColorAdjustment(exposureEV: 1)
            ),
            TimelineClip(assetID: asset.id, trackID: track.id, timelineStartFrame: 25, durationFrames: 25),
            TimelineClip(
                assetID: asset.id,
                trackID: track.id,
                timelineStartFrame: 50,
                durationFrames: 25,
                colorAdjustment: ColorAdjustment(exposureEV: 1)
            )
        ]
        project.clips = primaryClips + primaryClips.map { clip in
            TimelineClip(
                assetID: clip.assetID,
                trackID: overlayTrack.id,
                timelineStartFrame: clip.timelineStartFrame,
                durationFrames: clip.durationFrames,
                colorAdjustment: clip.colorAdjustment
            )
        }

        var fullyNeutralProject = project
        for index in fullyNeutralProject.clips.indices {
            fullyNeutralProject.clips[index].colorAdjustment = nil
        }

        let neutralPreview = try await VideoExporter.makePreviewComposition(fullyNeutralProject, maximumPreviewDimension: 64)
        let mixedPreview = try await VideoExporter.makePreviewComposition(project, maximumPreviewDimension: 64)
        let neutralFrame = CMTime(value: 35, timescale: 25)
        let neutralPreviewPixel = try sampleCenterPixel(
            in: neutralPreview.asset,
            videoComposition: neutralPreview.videoComposition,
            at: neutralFrame
        )
        let mixedPreviewPixel = try sampleCenterPixel(
            in: mixedPreview.asset,
            videoComposition: mixedPreview.videoComposition,
            at: neutralFrame
        )
        let gradedPreviewPixel = try sampleCenterPixel(
            in: mixedPreview.asset,
            videoComposition: mixedPreview.videoComposition,
            at: CMTime(value: 10, timescale: 25)
        )
        let neutralPreviewDifference = zip(neutralPreviewPixel, mixedPreviewPixel)
            .reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }

        let neutralExportURL = directory.appending(path: "neutral.mov")
        let mixedExportURL = directory.appending(path: "mixed.mov")
        try await VideoExporter.export(fullyNeutralProject, to: neutralExportURL)
        try await VideoExporter.export(project, to: mixedExportURL)
        let neutralExportPixel = try sampleCenterPixel(in: AVURLAsset(url: neutralExportURL), at: neutralFrame)
        let mixedExportPixel = try sampleCenterPixel(in: AVURLAsset(url: mixedExportURL), at: neutralFrame)
        let neutralExportDifference = zip(neutralExportPixel, mixedExportPixel)
            .reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }

        #expect(neutralPreviewDifference <= 4, "A grade on neighboring shots must not shift the neutral Program frame.")
        #expect(neutralExportDifference <= 12, "A grade on neighboring shots must not shift the neutral exported frame.")
        #expect(zip(neutralPreviewPixel, gradedPreviewPixel).contains { abs(Int($0.0) - Int($0.1)) > 8 }, "The intended +1 EV grade should still change the graded shot.")
    }

    @Test
    func videoScopesUseTheCurrentGradedFramePixels() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "FramewiseScopes-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appending(path: "scope.mov")
        try await makeTinyVideoFile(at: source)
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: source))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 256, height: 144)
        let frame = try generator.copyCGImage(at: CMTime(value: 10, timescale: 25), actualTime: nil)
        let analyzer = FramewiseColorScopeAnalyzer.shared
        let clean = try #require(analyzer.analyze(frame: frame, adjustment: ColorAdjustment()))
        let graded = try #require(analyzer.analyze(
            frame: frame,
            adjustment: ColorAdjustment(
                gainWheel: ColorWheelAdjustment(x: 0.35, y: -0.2, luminance: 0.1),
                curves: ColorCurveSet(master: [ColorCurvePoint(x: 0, y: 0), ColorCurvePoint(x: 0.5, y: 0.72), ColorCurvePoint(x: 1, y: 1)])
            )
        ))
        #expect(clean.waveform.count == clean.waveformWidth * clean.waveformHeight)
        #expect(clean.rgbParade.count == 3 * clean.paradeWidth * clean.paradeHeight)
        #expect(clean.histogram.contains(where: { $0 > 0 }))
        #expect(clean.waveform != graded.waveform)
        #expect(clean.vectorscope != graded.vectorscope)
    }

    @Test
    func programFramesForScopesFollowCutsOverlaysAndGradeBypass() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "FramewiseProgramScopeFrame-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appending(path: "scope-program.mov")
        try await makeTinyVideoFile(at: sourceURL)

        var project = ProjectDocument(name: "Program scopes")
        let videoTrack = try #require(project.videoTrack)
        let titleTrack = try #require(project.titleTrack)
        let asset = MediaAsset(
            name: sourceURL.lastPathComponent, path: sourceURL.path,
            duration: RationalTime(value: 1, timescale: 1), width: 64, height: 36, nominalFrameRate: 25
        )
        project.mediaAssets = [asset]
        project.clips = [
            TimelineClip(
                assetID: asset.id, trackID: videoTrack.id, timelineStartFrame: 0, durationFrames: 25,
                colorAdjustment: ColorAdjustment(exposureEV: 1)
            ),
            TimelineClip(assetID: asset.id, trackID: videoTrack.id, timelineStartFrame: 25, durationFrames: 25)
        ]
        _ = project.insertTitle(startFrame: 0, endFrame: 25, text: "PROGRAM TITLE")
        #expect(project.titleTrack?.id == titleTrack.id)

        let gradedFrame = try await VideoExporter.makeProgramFrame(project, atFrame: 10, maximumDimension: 64)
        let bypassedFrame = try await VideoExporter.makeProgramFrame(
            project, atFrame: 10, maximumDimension: 64, applyColorAdjustments: false
        )
        let neutralFrame = try await VideoExporter.makeProgramFrame(project, atFrame: 35, maximumDimension: 64)
        var allNeutral = project
        for index in allNeutral.clips.indices { allNeutral.clips[index].colorAdjustment = nil }
        let neutralReference = try await VideoExporter.makeProgramFrame(allNeutral, atFrame: 35, maximumDimension: 64)
        var withoutTitle = project
        withoutTitle.titles = []
        let frameWithoutTitle = try await VideoExporter.makeProgramFrame(withoutTitle, atFrame: 10, maximumDimension: 64)

        #expect(differingPixelCount(gradedFrame, bypassedFrame) > 0, "Bypass must remove the clip grade from the sampled Program frame.")
        #expect(differingPixelCount(neutralFrame, neutralReference) == 0, "A neighboring grade must not leak across a cut into the sampled Program frame.")
        #expect(differingPixelCount(gradedFrame, frameWithoutTitle) > 0, "Program scope samples include visible timeline titles.")
        let gradedScope = try #require(FramewiseColorScopeAnalyzer.shared.analyze(frame: gradedFrame, adjustment: ColorAdjustment()))
        let bypassedScope = try #require(FramewiseColorScopeAnalyzer.shared.analyze(frame: bypassedFrame, adjustment: ColorAdjustment()))
        #expect(gradedScope.waveform != bypassedScope.waveform)
    }

    @Test
    func audioTrackMixerStateDecodesLegacyAndRoundTrips() throws {
        let legacy = Data(#"{"id":"00000000-0000-0000-0000-000000000001","name":"A1","kind":"audio","isMuted":false,"isHidden":false}"#.utf8)
        var track = try JSONDecoder().decode(TimelineTrack.self, from: legacy)
        #expect(track.audioGainDB == 0)
        #expect(track.audioPan == 0)
        #expect(track.audioCompressorRatio == 1)
        #expect(!track.isSoloed)

        track.audioGainDB = -7.5
        track.audioPan = -0.35
        track.audioLowEQDB = 2.5
        track.audioMidEQDB = -3
        track.audioHighEQDB = 1.5
        track.audioCompressorThresholdDB = -24
        track.audioCompressorRatio = 3.5
        track.isSoloed = true
        let encoded = try JSONEncoder().encode(track)
        #expect(try JSONDecoder().decode(TimelineTrack.self, from: encoded) == track)
    }

    @Test
    func audioTrackLevelValidationRejectsOutOfRangeValues() throws {
        var project = ProjectDocument()
        let audioIndex = try #require(project.tracks.firstIndex(where: { $0.kind == .audio }))
        project.tracks[audioIndex].audioGainDB = -60.01
        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }

        project.tracks[audioIndex].audioGainDB = .infinity
        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }
        project.tracks[audioIndex].audioGainDB = 0
        project.tracks[audioIndex].audioPan = 1.1
        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }
        project.tracks[audioIndex].audioPan = 0
        project.tracks[audioIndex].audioLowEQDB = -12.1
        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }
        project.tracks[audioIndex].audioLowEQDB = 0
        project.tracks[audioIndex].audioCompressorRatio = 13
        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }
        project.tracks[audioIndex].audioCompressorRatio = 1
        project.masterAudioGainDB = 12.1
        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }
    }

    @Test
    func audioMixerSoloRoutesOnlyUnmutedSoloTracks() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "FramewiseAudioSolo-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let videoURL = directory.appending(path: "picture.mov")
        let audioURL = directory.appending(path: "tone.caf")
        try await makeTinyVideoFile(at: videoURL)
        try makeTinyAudioFile(at: audioURL)

        var project = ProjectDocument(name: "Audio solo routing")
        let videoTrack = try #require(project.videoTrack)
        let firstAudioTrack = try #require(project.audioTrack)
        let secondAudioTrack = TimelineTrack(name: "A2", kind: .audio)
        project.tracks.append(secondAudioTrack)

        let picture = MediaAsset(
            name: videoURL.lastPathComponent, path: videoURL.path,
            duration: RationalTime(value: 1, timescale: 1), width: 64, height: 36, nominalFrameRate: 25
        )
        let tone = MediaAsset(
            name: audioURL.lastPathComponent, path: audioURL.path,
            duration: RationalTime(value: 1, timescale: 1)
        )
        project.mediaAssets = [picture, tone]
        project.clips = [
            TimelineClip(assetID: picture.id, trackID: videoTrack.id, timelineStartFrame: 0, durationFrames: 25),
            TimelineClip(assetID: tone.id, trackID: firstAudioTrack.id, timelineStartFrame: 0, durationFrames: 25),
            TimelineClip(assetID: tone.id, trackID: secondAudioTrack.id, timelineStartFrame: 0, durationFrames: 25)
        ]

        let fullMix = try await VideoExporter.makePreviewComposition(project)
        #expect(fullMix.audioMix?.inputParameters.count == 2)

        let secondIndex = try #require(project.tracks.firstIndex(where: { $0.id == secondAudioTrack.id }))
        project.tracks[secondIndex].isSoloed = true
        project.tracks[secondIndex].audioGainDB = -6
        let soloMix = try await VideoExporter.makePreviewComposition(project)
        #expect(soloMix.audioMix?.inputParameters.count == 1)
        let soloParameters = try #require(soloMix.audioMix?.inputParameters.first)
        var startVolume: Float = 0
        var endVolume: Float = 0
        var volumeRange = CMTimeRange.invalid
        #expect(soloParameters.getVolumeRamp(
            for: .zero,
            startVolume: &startVolume,
            endVolume: &endVolume,
            timeRange: &volumeRange
        ))
        #expect(abs(Double(startVolume) - pow(10, -6.0 / 20)) < 0.000_1)

        project.tracks[secondIndex].isMuted = true
        let mutedSoloMix = try await VideoExporter.makePreviewComposition(project)
        #expect(mutedSoloMix.audioMix == nil)
    }

    @Test
    func audioEqualizerAndCompressorChangeRenderedAudio() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "FramewiseAudioDSP-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let videoURL = directory.appending(path: "picture.mov")
        let audioURL = directory.appending(path: "tone.caf")
        try await makeTinyVideoFile(at: videoURL)
        try makeTinyAudioFile(at: audioURL)

        var base = ProjectDocument(name: "Audio DSP verification")
        let videoTrack = try #require(base.videoTrack)
        let audioTrack = try #require(base.audioTrack)
        let picture = MediaAsset(name: videoURL.lastPathComponent, path: videoURL.path, duration: RationalTime(value: 1, timescale: 1), width: 64, height: 36, nominalFrameRate: 25)
        let tone = MediaAsset(name: audioURL.lastPathComponent, path: audioURL.path, duration: RationalTime(value: 1, timescale: 1))
        base.mediaAssets = [picture, tone]
        base.clips = [
            TimelineClip(assetID: picture.id, trackID: videoTrack.id, timelineStartFrame: 0, durationFrames: 25),
            TimelineClip(assetID: tone.id, trackID: audioTrack.id, timelineStartFrame: 0, durationFrames: 25)
        ]

        let baseURL = directory.appending(path: "base.mov")
        try await VideoExporter.export(base, to: baseURL)
        let baseline = try await LoudnessAnalyzer.measure(url: baseURL, sourceRange: CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 1)))

        var equalized = base
        let trackIndex = try #require(equalized.tracks.firstIndex(where: { $0.id == audioTrack.id }))
        equalized.tracks[trackIndex].audioMidEQDB = 12
        let eqURL = directory.appending(path: "eq.mov")
        try await VideoExporter.export(equalized, to: eqURL)
        let eqMeasurement = try await LoudnessAnalyzer.measure(url: eqURL, sourceRange: CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 1)))
        #expect(eqMeasurement.samplePeakDBFS > baseline.samplePeakDBFS + 1.5)

        var compressed = base
        let compressedIndex = try #require(compressed.tracks.firstIndex(where: { $0.id == audioTrack.id }))
        compressed.tracks[compressedIndex].audioCompressorThresholdDB = -28
        compressed.tracks[compressedIndex].audioCompressorRatio = 6
        let compressorURL = directory.appending(path: "compressor.mov")
        try await VideoExporter.export(compressed, to: compressorURL)
        let compressorMeasurement = try await LoudnessAnalyzer.measure(url: compressorURL, sourceRange: CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 1)))
        #expect(compressorMeasurement.integratedLUFS < baseline.integratedLUFS - 4)

        var masterReduced = base
        masterReduced.masterAudioGainDB = -12
        let masterURL = directory.appending(path: "master.mov")
        try await VideoExporter.export(masterReduced, to: masterURL)
        let masterMeasurement = try await LoudnessAnalyzer.measure(url: masterURL, sourceRange: CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 1)))
        #expect(masterMeasurement.integratedLUFS < baseline.integratedLUFS - 10)

        // The balance control is stereo-only. A mono interview source must remain
        // centered instead of being attenuated when a user moves the balance control.
        var monoBalanced = base
        let monoTrackIndex = try #require(monoBalanced.tracks.firstIndex(where: { $0.id == audioTrack.id }))
        monoBalanced.tracks[monoTrackIndex].audioPan = 1
        let monoBalanceURL = directory.appending(path: "mono-balance.mov")
        try await VideoExporter.export(monoBalanced, to: monoBalanceURL)
        let monoBalanceMeasurement = try await LoudnessAnalyzer.measure(url: monoBalanceURL, sourceRange: CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 1)))
        #expect(abs(monoBalanceMeasurement.integratedLUFS - baseline.integratedLUFS) < 0.8)
    }

    @Test
    func audioPreviewMeterMatchesPostFaderPreviewAndExportLevels() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "FramewiseAudioPreviewParity-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let videoURL = directory.appending(path: "picture.mov")
        let audioURL = directory.appending(path: "tone.caf")
        let exportURL = directory.appending(path: "mixed.mov")
        try await makeTinyVideoFile(at: videoURL)
        try makeTinyAudioFile(at: audioURL)

        var project = ProjectDocument(name: "Audio preview parity")
        let videoTrack = try #require(project.videoTrack)
        let audioTrack = try #require(project.audioTrack)
        let picture = MediaAsset(
            name: videoURL.lastPathComponent, path: videoURL.path,
            duration: RationalTime(value: 1, timescale: 1), width: 64, height: 36, nominalFrameRate: 25
        )
        let tone = MediaAsset(name: audioURL.lastPathComponent, path: audioURL.path, duration: RationalTime(value: 1, timescale: 1))
        project.mediaAssets = [picture, tone]
        project.clips = [
            TimelineClip(assetID: picture.id, trackID: videoTrack.id, timelineStartFrame: 0, durationFrames: 25),
            TimelineClip(assetID: tone.id, trackID: audioTrack.id, timelineStartFrame: 0, durationFrames: 25)
        ]
        let trackIndex = try #require(project.tracks.firstIndex(where: { $0.id == audioTrack.id }))
        project.tracks[trackIndex].audioGainDB = -6
        project.tracks[trackIndex].audioMidEQDB = 8
        project.masterAudioGainDB = -3

        let preview = try await VideoExporter.makePreviewComposition(project, includeAudioMeter: true)
        let previewPeakDBFS = try await mixedAudioPeakDBFS(in: preview)
        let meter = try #require(preview.audioTrackMeterStates[audioTrack.id]).snapshot()
        try await VideoExporter.export(project, to: exportURL)
        let exportMeasurement = try await LoudnessAnalyzer.measure(
            url: exportURL,
            sourceRange: CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 1))
        )

        #expect(abs(meter.leftPeakDBFS - previewPeakDBFS) < 1.0)
        #expect(abs(previewPeakDBFS - exportMeasurement.samplePeakDBFS) < 2.0)
    }

    @Test
    func audioMixSamplePeakScanDetectsSummedOverlapAndHonorsMuteSoloAndMaster() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "FramewiseMixPeakScan-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let videoURL = directory.appending(path: "picture.mov")
        let audioURL = directory.appending(path: "tone.caf")
        try await makeTinyVideoFile(at: videoURL)
        try makeTinyAudioFile(at: audioURL)

        var project = ProjectDocument(name: "Post-fader mix peak")
        let videoTrack = try #require(project.videoTrack)
        let audioTrack = try #require(project.audioTrack)
        let secondAudioTrack = TimelineTrack(name: "A2", kind: .audio)
        project.tracks.append(secondAudioTrack)
        let picture = MediaAsset(
            name: videoURL.lastPathComponent, path: videoURL.path,
            duration: RationalTime(value: 1, timescale: 1), width: 64, height: 36, nominalFrameRate: 25
        )
        let tone = MediaAsset(
            name: audioURL.lastPathComponent, path: audioURL.path,
            duration: RationalTime(value: 1, timescale: 1)
        )
        project.mediaAssets = [picture, tone]
        project.clips = [
            TimelineClip(assetID: picture.id, trackID: videoTrack.id, timelineStartFrame: 0, durationFrames: 25),
            TimelineClip(assetID: tone.id, trackID: audioTrack.id, timelineStartFrame: 0, durationFrames: 25)
        ]
        let firstTrackIndex = try #require(project.tracks.firstIndex(where: { $0.id == audioTrack.id }))
        let secondTrackIndex = try #require(project.tracks.firstIndex(where: { $0.id == secondAudioTrack.id }))
        project.tracks[firstTrackIndex].audioGainDB = 12

        let singleTrack = try #require(await VideoExporter.analyzeAudioMixSamplePeak(project))
        #expect(singleTrack.measuredSampleFrames == 48_000)
        #expect(!singleTrack.isClipping)
        #expect(abs(singleTrack.maximumPeakDBFS) < 0.5)

        project.clips.append(TimelineClip(
            assetID: tone.id, trackID: secondAudioTrack.id, timelineStartFrame: 0, durationFrames: 25
        ))
        project.tracks[secondTrackIndex].audioGainDB = 12
        let overlappingMix = try #require(await VideoExporter.analyzeAudioMixSamplePeak(project))
        #expect(overlappingMix.measuredSampleFrames == 48_000)
        #expect(overlappingMix.isClipping)
        #expect(overlappingMix.maximumPeakDBFS > 5)

        project.tracks[secondTrackIndex].isMuted = true
        let mutedMix = try #require(await VideoExporter.analyzeAudioMixSamplePeak(project))
        #expect(!mutedMix.isClipping)
        #expect(abs(mutedMix.maximumPeakDBFS - singleTrack.maximumPeakDBFS) < 0.1)

        project.tracks[secondTrackIndex].isMuted = false
        project.tracks[firstTrackIndex].isSoloed = true
        let soloMix = try #require(await VideoExporter.analyzeAudioMixSamplePeak(project))
        #expect(!soloMix.isClipping)
        #expect(abs(soloMix.maximumPeakDBFS - singleTrack.maximumPeakDBFS) < 0.1)

        project.tracks[firstTrackIndex].isSoloed = false
        project.masterAudioGainDB = -6
        let masterReducedMix = try #require(await VideoExporter.analyzeAudioMixSamplePeak(project))
        #expect(!masterReducedMix.isClipping)
        #expect(abs(masterReducedMix.maximumPeakDBFS) < 0.5)

        project.masterAudioGainDB = 0
        let secondClipIndex = project.clips.firstIndex(where: { $0.trackID == secondAudioTrack.id })!
        project.clips[secondClipIndex].timelineStartFrame = 25
        let nonOverlappingMix = try #require(await VideoExporter.analyzeAudioMixSamplePeak(project))
        #expect(nonOverlappingMix.measuredSampleFrames == 96_000)
        #expect(!nonOverlappingMix.isClipping)
        #expect(abs(nonOverlappingMix.maximumPeakDBFS - singleTrack.maximumPeakDBFS) < 0.1)
    }

    private func mixedAudioPeakDBFS(in composition: TimelineComposition) async throws -> Double {
        let tracks = try await composition.asset.load(.tracks).filter { $0.mediaType == .audio }
        #expect(!tracks.isEmpty)
        let reader = try AVAssetReader(asset: composition.asset)
        reader.timeRange = CMTimeRange(start: .zero, duration: CMTime(value: 25, timescale: 25))
        let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 48_000.0,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ])
        output.audioMix = composition.audioMix
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw LoudnessAnalysisError.sampleReadFailed("preview mix") }
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? LoudnessAnalysisError.sampleReadFailed("preview mix") }

        var peak = 0.0
        while let sampleBuffer = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(sampleBuffer) else {
                throw LoudnessAnalysisError.sampleReadFailed("preview mix")
            }
            let byteCount = CMBlockBufferGetDataLength(block)
            guard byteCount > 0, byteCount.isMultiple(of: MemoryLayout<Float>.size) else {
                throw LoudnessAnalysisError.sampleReadFailed("preview mix")
            }
            var values = [Float](repeating: 0, count: byteCount / MemoryLayout<Float>.size)
            let status = values.withUnsafeMutableBytes { destination in
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: byteCount, destination: destination.baseAddress!)
            }
            guard status == kCMBlockBufferNoErr else { throw LoudnessAnalysisError.sampleReadFailed("preview mix") }
            peak = values.reduce(peak) { max($0, abs(Double($1))) }
        }
        guard reader.status == .completed, peak > 0 else {
            throw reader.error ?? LoudnessAnalysisError.sampleReadFailed("preview mix")
        }
        return 20 * log10(peak)
    }

    private func makeTinyAudioFile(at url: URL) throws {
        let sampleRate = 48_000.0
        let channelCount: AVAudioChannelCount = 1
        let format = try #require(AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: channelCount,
            interleaved: false
        ))
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channelCount,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: true
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sampleRate)))
        buffer.frameLength = AVAudioFrameCount(sampleRate)
        let samples = try #require(buffer.floatChannelData).pointee
        for frame in 0..<Int(sampleRate) {
            samples[frame] = Float(sin(2 * .pi * 440 * Double(frame) / sampleRate)) * 0.25
        }
        try file.write(from: buffer)
    }

    private func sampleCenterPixel(
        in asset: AVAsset,
        videoComposition: AVVideoComposition? = nil,
        at time: CMTime = CMTime(value: 5, timescale: 25)
    ) throws -> [UInt8] {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.videoComposition = videoComposition
        let image = try generator.copyCGImage(at: time, actualTime: nil)
        let bounds = CGRect(x: CGFloat(image.width / 2), y: CGFloat(image.height / 2), width: 1, height: 1)
        let pixelImage = CIImage(cgImage: image).cropped(to: bounds)
        var pixel = [UInt8](repeating: 0, count: 4)
        CIContext().render(
            pixelImage,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: bounds,
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        return pixel
    }

    private func differingPixelCount(_ lhs: CGImage, _ rhs: CGImage) -> Int {
        guard lhs.width == rhs.width, lhs.height == rhs.height else { return .max }
        let rowBytes = lhs.width * 4
        var left = [UInt8](repeating: 0, count: rowBytes * lhs.height)
        var right = [UInt8](repeating: 0, count: rowBytes * rhs.height)
        let bounds = CGRect(x: 0, y: 0, width: lhs.width, height: lhs.height)
        let context = CIContext(options: [.cacheIntermediates: false])
        context.render(
            CIImage(cgImage: lhs), toBitmap: &left, rowBytes: rowBytes, bounds: bounds,
            format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        context.render(
            CIImage(cgImage: rhs), toBitmap: &right, rowBytes: rowBytes, bounds: bounds,
            format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        var changed = 0
        for index in stride(from: 0, to: left.count, by: 4) {
            if abs(Int(left[index]) - Int(right[index])) > 12
                || abs(Int(left[index + 1]) - Int(right[index + 1])) > 12
                || abs(Int(left[index + 2]) - Int(right[index + 2])) > 12 {
                changed += 1
            }
        }
        return changed
    }

    @Test
    func waveformRepositoryFindsToneAndKeepsSilentRangeQuiet() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "tone-and-silence.wav")
        try Self.writeToneAndSilenceWaveFile(to: file)

        let media = try await MediaImporter.inspect(file)
        let peaks = try await WaveformRepository.shared.peaks(for: file, duration: media.duration, binCount: 256)

        #expect(peaks.count == 256)
        #expect(peaks[10] > 0.4)
        #expect(peaks[200] < 0.01)
    }

    @Test
    func audioMeterFlagsPeaksAtDigitalFullScale() {
        let belowFullScale = AudioMeterReading(
            leftPeakDBFS: -0.1, rightPeakDBFS: -3,
            leftRMSDBFS: -18, rightRMSDBFS: -18, channelCount: 2
        )
        let atFullScale = AudioMeterReading(
            leftPeakDBFS: 0, rightPeakDBFS: -6,
            leftRMSDBFS: -18, rightRMSDBFS: -18, channelCount: 2
        )
        let aboveFullScale = AudioMeterReading(
            leftPeakDBFS: -6, rightPeakDBFS: 0.2,
            leftRMSDBFS: -18, rightRMSDBFS: -18, channelCount: 2
        )

        #expect(!belowFullScale.isClipping)
        #expect(atFullScale.isClipping)
        #expect(aboveFullScale.isClipping)
    }

    @Test
    func audioMeterPeakHoldDisplaysAndDecaysRecentPeaks() {
        var hold = AudioMeterPeakHold(holdDuration: 1, fallRateDBPerSecond: 12)
        hold.observe(-6, at: 10)
        hold.observe(-12, at: 10.5)

        #expect(hold.displayedPeak(at: 10.9) == -6)
        #expect(hold.displayedPeak(at: 11.5) == -12)
        #expect(hold.displayedPeak(at: 16) == nil)
    }

    @Test
    func audioMeterPeakHoldKeepsOverloadVisibleForTheHoldWindow() {
        var hold = AudioMeterPeakHold(holdDuration: 1.25)
        hold.observe(-0.2, at: 10)
        #expect(!hold.isClippingHeld(at: 10))

        hold.observe(0, at: 11)
        #expect(hold.isClippingHeld(at: 12.25))
        #expect(!hold.isClippingHeld(at: 12.251))
    }

    @Test
    func audioMeterPeakHoldRefreshesWhenAReadingExceedsTheFallingMarker() {
        var hold = AudioMeterPeakHold(holdDuration: 1, fallRateDBPerSecond: 12)
        hold.observe(-6, at: 10)

        #expect(hold.displayedPeak(at: 12) == -18)
        hold.observe(-20, at: 12.5)
        #expect(hold.displayedPeak(at: 13) == -20)
        #expect(hold.displayedPeak(at: 14) == -26)
    }

    @Test
    func loudnessAnalyzerMeasuresGatedToneAndCalculatesTargetGain() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "tone-and-silence.wav")
        try Self.writeToneAndSilenceWaveFile(to: file)

        let measurement = try await LoudnessAnalyzer.measure(
            url: file,
            sourceRange: CMTimeRange(start: .zero, duration: CMTime(value: 2, timescale: 1))
        )

        #expect(measurement.channelCount == 1)
        #expect((-11 ... -7).contains(measurement.integratedLUFS))
        #expect(abs(measurement.samplePeakDBFS - 20 * log10(0.55)) < 0.1)
        #expect(measurement.gainToTargetLUFS(-16) < 0)
        #expect(abs((measurement.integratedLUFS + measurement.gainToTargetLUFS(-16)) + 16) < 0.05)
    }

    @Test
    func silenceDetectorFindsConservativePaddedQuietRegions() throws {
        var windows = Array(repeating: Float(0.25), count: 100)
        windows.append(contentsOf: repeatElement(0, count: 100))
        windows.append(contentsOf: repeatElement(0.25, count: 100))

        let regions = SilenceDetector.regions(
            from: windows,
            windowDurationSeconds: 0.01,
            settings: SilenceDetectionSettings(
                thresholdDBFS: -42,
                minimumDurationSeconds: 0.6,
                edgePaddingSeconds: 0.08
            )
        )

        #expect(regions.count == 1)
        let region = try #require(regions.first)
        #expect(abs(region.start.seconds - 1.08) < 0.001)
        #expect(abs(region.end.seconds - 1.92) < 0.001)
        #expect(region.averageLevelDBFS <= -119)
        #expect(region.timelineFrameRange(startingAt: 500, frameRate: .fps25) == 527..<548)
    }

    @Test
    func silenceDetectorRejectsShortAndAboveThresholdRuns() {
        var windows = Array(repeating: Float(0.25), count: 30)
        windows.append(contentsOf: repeatElement(0, count: 40))
        windows.append(contentsOf: repeatElement(0.25, count: 5))
        windows.append(contentsOf: repeatElement(0, count: 80))
        windows.append(contentsOf: repeatElement(0.02, count: 10))
        windows.append(contentsOf: repeatElement(0.25, count: 20))

        let regions = SilenceDetector.regions(
            from: windows,
            windowDurationSeconds: 0.01,
            settings: SilenceDetectionSettings(
                thresholdDBFS: -42,
                minimumDurationSeconds: 0.5,
                edgePaddingSeconds: 0.05
            )
        )

        #expect(regions.count == 1)
        #expect(abs((regions[0].end.seconds - regions[0].start.seconds) - 0.7) < 0.001)
        #expect(abs(regions[0].start.seconds - 0.8) < 0.001)
    }

    @Test
    func silenceDetectorStreamsOnlyTheRequestedAudioRange() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "tone-and-silence.wav")
        try Self.writeToneAndSilenceWaveFile(to: file)

        let regions = try await SilenceDetector.detect(
            url: file,
            sourceRange: CMTimeRange(start: CMTime(value: 1, timescale: 1), duration: CMTime(value: 1, timescale: 1)),
            settings: SilenceDetectionSettings(thresholdDBFS: -42, minimumDurationSeconds: 0.6, edgePaddingSeconds: 0.08)
        )

        #expect(regions.count == 1)
        let region = try #require(regions.first)
        #expect(abs(region.start.seconds - 0.08) < 0.02)
        #expect(abs(region.end.seconds - 0.92) < 0.02)
        #expect(region.averageLevelDBFS <= -100)
    }

    private static func writeToneAndSilenceWaveFile(to url: URL) throws {
        let sampleRate: UInt32 = 48_000
        let sampleCount = Int(sampleRate) * 2
        let dataSize = UInt32(sampleCount * MemoryLayout<Int16>.size)
        var data = Data()
        data.append(contentsOf: "RIFF".utf8)
        appendLittleEndian(36 + dataSize, to: &data)
        data.append(contentsOf: "WAVEfmt ".utf8)
        appendLittleEndian(UInt32(16), to: &data)
        appendLittleEndian(UInt16(1), to: &data)
        appendLittleEndian(UInt16(1), to: &data)
        appendLittleEndian(sampleRate, to: &data)
        appendLittleEndian(sampleRate * 2, to: &data)
        appendLittleEndian(UInt16(2), to: &data)
        appendLittleEndian(UInt16(16), to: &data)
        data.append(contentsOf: "data".utf8)
        appendLittleEndian(dataSize, to: &data)
        for sampleIndex in 0..<sampleCount {
            let amplitude = sampleIndex < Int(sampleRate) ? 0.55 : 0
            let sample = Int16((sin(2 * Double.pi * 440 * Double(sampleIndex) / Double(sampleRate)) * amplitude * Double(Int16.max)).rounded())
            appendLittleEndian(sample, to: &data)
        }
        try data.write(to: url)
    }

    private static func appendLittleEndian<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var littleEndian = value.littleEndian
        withUnsafeBytes(of: &littleEndian) { data.append(contentsOf: $0) }
    }

    @Test
    func recoveryCheckpointCanBeLoadedAndDiscarded() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let checkpoint = directory.appending(path: "Recovery.frameproj")
        var project = ProjectDocument(name: "Recovered session")
        project.mediaAssets.append(MediaAsset(
            name: "interview.mov",
            path: "/tmp/interview.mov",
            duration: RationalTime(value: 10, timescale: 1)
        ))

        try ProjectRecoveryRepository.save(project, to: checkpoint)

        #expect(try ProjectRecoveryRepository.load(from: checkpoint)?.name == "Recovered session")
        try ProjectRecoveryRepository.discard(from: checkpoint)
        #expect(try ProjectRecoveryRepository.load(from: checkpoint) == nil)
    }

    @Test
    func validationRejectsClipWithoutAsset() {
        var project = ProjectDocument()
        project.clips.append(TimelineClip(
            assetID: UUID(),
            trackID: project.videoTrack!.id,
            timelineStartFrame: 0,
            durationFrames: 20
        ))
        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }
    }

    @Test
    func validationRejectsSourceRangePastMediaEnd() {
        var project = ProjectDocument()
        let asset = MediaAsset(name: "short.mov", path: "/tmp/short.mov", duration: RationalTime(value: 1, timescale: 1))
        project.mediaAssets.append(asset)
        project.clips.append(TimelineClip(
            assetID: asset.id,
            trackID: project.videoTrack!.id,
            timelineStartFrame: 0,
            durationFrames: 50
        ))
        #expect(throws: TimelineError.sourceRangeExceedsAsset(project.clips[0].id)) {
            try EditEngine.validate(project)
        }
    }

    @Test
    func projectDurationTracksTheFurthestClipEnd() {
        var project = ProjectDocument()
        let asset = MediaAsset(name: "fixture.mov", path: "/tmp/fixture.mov", duration: RationalTime(value: 10, timescale: 1))
        project.mediaAssets.append(asset)
        project.clips.append(TimelineClip(
            assetID: asset.id,
            trackID: project.videoTrack!.id,
            timelineStartFrame: 50,
            durationFrames: 125
        ))
        #expect(project.durationFrames == 175)
    }

    @Test
    func moveSnapsToNeighboringClipAndTrimStartAdvancesSource() throws {
        var project = ProjectDocument()
        let asset = MediaAsset(name: "fixture.mov", path: "/tmp/fixture.mov", duration: RationalTime(value: 20, timescale: 1))
        project.mediaAssets.append(asset)
        let track = project.videoTrack!
        let first = TimelineClip(assetID: asset.id, trackID: track.id, timelineStartFrame: 0, durationFrames: 50)
        let second = TimelineClip(assetID: asset.id, trackID: track.id, timelineStartFrame: 100, durationFrames: 50)
        project.clips = [first, second]

        let moved = try EditEngine.move(second, to: 53, on: track.id, in: project, snapToleranceFrames: 5)
        #expect(moved.timelineStartFrame == first.timelineEndFrame)

        let trimmed = try EditEngine.trimStart(moved, to: 60, frameRate: project.frameRate)
        #expect(trimmed.timelineStartFrame == 60)
        #expect(trimmed.durationFrames == 40)
        #expect(trimmed.sourceIn == project.frameRate.time(forFrame: 10))
    }

    @Test
    func moveCanSnapToPlayhead() throws {
        var project = ProjectDocument()
        let asset = MediaAsset(name: "fixture.mov", path: "/tmp/fixture.mov", duration: RationalTime(value: 20, timescale: 1))
        project.mediaAssets.append(asset)
        let clip = TimelineClip(assetID: asset.id, trackID: project.videoTrack!.id, timelineStartFrame: 100, durationFrames: 50)
        project.clips = [clip]

        let moved = try EditEngine.move(clip, to: 53, on: clip.trackID, in: project, snapToleranceFrames: 5, playheadFrame: 54)

        #expect(moved.timelineStartFrame == 54)
    }

    @Test
    func moveCanSnapTrailingEdgeToPlayhead() throws {
        var project = ProjectDocument()
        let asset = MediaAsset(name: "fixture.mov", path: "/tmp/fixture.mov", duration: RationalTime(value: 20, timescale: 1))
        project.mediaAssets.append(asset)
        let clip = TimelineClip(assetID: asset.id, trackID: project.videoTrack!.id, timelineStartFrame: 100, durationFrames: 50)
        project.clips = [clip]

        let moved = try EditEngine.move(clip, to: 52, on: clip.trackID, in: project, snapToleranceFrames: 5, playheadFrame: 104)

        #expect(moved.timelineEndFrame == 104)
    }

    @Test
    func moveCanSnapTrailingEdgeToNeighborWithoutOverlapping() throws {
        var project = ProjectDocument()
        let asset = MediaAsset(name: "fixture.mov", path: "/tmp/fixture.mov", duration: RationalTime(value: 20, timescale: 1))
        project.mediaAssets.append(asset)
        let track = project.videoTrack!
        let left = TimelineClip(assetID: asset.id, trackID: track.id, timelineStartFrame: 100, durationFrames: 50)
        let moving = TimelineClip(assetID: asset.id, trackID: track.id, timelineStartFrame: 200, durationFrames: 50)
        project.clips = [left, moving]

        let moved = try EditEngine.move(moving, to: 52, on: track.id, in: project, snapToleranceFrames: 3)

        #expect(moved.timelineEndFrame == left.timelineStartFrame)
    }

    @Test
    func dropStartPreservesGrabPointAndClampsAtTimelineZero() {
        #expect(EditEngine.dropStartFrame(at: 125, grabOffsetFrames: 30) == 95)
        #expect(EditEngine.dropStartFrame(at: 12, grabOffsetFrames: 30) == 0)
    }

    @Test
    func differentVideoTracksMayOverlapForBroll() throws {
        var project = ProjectDocument()
        let asset = MediaAsset(name: "fixture.mov", path: "/tmp/fixture.mov", duration: RationalTime(value: 20, timescale: 1))
        project.mediaAssets.append(asset)
        let primary = project.videoTrack!
        let overlay = TimelineTrack(name: "V2", kind: .video)
        project.tracks.insert(overlay, at: 1)
        project.clips = [
            TimelineClip(assetID: asset.id, trackID: primary.id, timelineStartFrame: 0, durationFrames: 250),
            TimelineClip(assetID: asset.id, trackID: overlay.id, timelineStartFrame: 75, durationFrames: 50)
        ]

        try EditEngine.validate(project)
        #expect(project.durationFrames == 250)
    }

    @Test
    func timelineClipCannotBePlacedOnCaptionTrack() {
        var project = ProjectDocument()
        let asset = MediaAsset(name: "fixture.mov", path: "/tmp/fixture.mov", duration: RationalTime(value: 10, timescale: 1))
        project.mediaAssets.append(asset)
        let captionTrack = project.captionTrack!
        project.clips.append(TimelineClip(assetID: asset.id, trackID: captionTrack.id, timelineStartFrame: 0, durationFrames: 25))

        #expect(throws: TimelineError.clipTrackKindMismatch(project.clips[0].id)) {
            try EditEngine.validate(project)
        }
    }

    @Test
    func validationAcceptsTransformCropOpacityAndFades() throws {
        var project = ProjectDocument()
        let asset = MediaAsset(name: "fixture.mov", path: "/tmp/fixture.mov", duration: RationalTime(value: 10, timescale: 1))
        project.mediaAssets.append(asset)
        project.clips.append(TimelineClip(
            assetID: asset.id,
            trackID: project.videoTrack!.id,
            timelineStartFrame: 0,
            durationFrames: 100,
            videoAdjustment: VideoAdjustment(scale: 1.2, offsetX: 0.1, opacity: 0.75, cropLeft: 0.05, cropRight: 0.05),
            videoFadeInFrames: 12,
            audioFadeOutFrames: 10
        ))

        try EditEngine.validate(project)
    }

    @Test
    func validationRejectsInvalidAdjustmentValues() {
        var project = ProjectDocument()
        let asset = MediaAsset(name: "fixture.mov", path: "/tmp/fixture.mov", duration: RationalTime(value: 10, timescale: 1))
        project.mediaAssets.append(asset)
        project.clips.append(TimelineClip(
            assetID: asset.id,
            trackID: project.videoTrack!.id,
            timelineStartFrame: 0,
            durationFrames: 100,
            videoAdjustment: VideoAdjustment(scale: 1, opacity: 1.5)
        ))

        #expect(throws: TimelineError.invalidClipEffect(project.clips[0].id)) {
            try EditEngine.validate(project)
        }
    }

    @Test
    func crossDissolveOverlapsLinkedPictureAndAudioWithoutChangingSequenceEnd() throws {
        var project = ProjectDocument()
        let asset = MediaAsset(name: "fixture.mov", path: "/tmp/fixture.mov", duration: RationalTime(value: 5, timescale: 1))
        project.mediaAssets.append(asset)
        let video = project.videoTrack!
        let audio = project.audioTrack!
        let outgoingGroup = UUID()
        let incomingGroup = UUID()
        let outgoingVideo = TimelineClip(assetID: asset.id, trackID: video.id, timelineStartFrame: 0, durationFrames: 50, linkedGroupID: outgoingGroup)
        let incomingVideo = TimelineClip(assetID: asset.id, trackID: video.id, timelineStartFrame: 50, durationFrames: 50, sourceIn: RationalTime(value: 2, timescale: 1), linkedGroupID: incomingGroup)
        let outgoingAudio = TimelineClip(assetID: asset.id, trackID: audio.id, timelineStartFrame: 0, durationFrames: 50, linkedGroupID: outgoingGroup)
        let incomingAudio = TimelineClip(assetID: asset.id, trackID: audio.id, timelineStartFrame: 50, durationFrames: 50, sourceIn: RationalTime(value: 2, timescale: 1), linkedGroupID: incomingGroup)
        project.clips = [outgoingVideo, incomingVideo, outgoingAudio, incomingAudio]

        let edited = try EditEngine.crossDissolveBefore(clipID: incomingVideo.id, durationFrames: 12, in: project)
        let outgoingPicture = try #require(edited.clips.first(where: { $0.id == outgoingVideo.id }))
        let incomingPicture = try #require(edited.clips.first(where: { $0.id == incomingVideo.id }))
        let outgoingSound = try #require(edited.clips.first(where: { $0.id == outgoingAudio.id }))
        let incomingSound = try #require(edited.clips.first(where: { $0.id == incomingAudio.id }))

        #expect(outgoingPicture.timelineEndFrame == 56)
        #expect(incomingPicture.timelineStartFrame == 44)
        #expect(incomingPicture.timelineEndFrame == 100)
        #expect(incomingPicture.trackID != video.id)
        #expect(incomingPicture.sourceIn == RationalTime(value: 44, timescale: 25))
        #expect(incomingPicture.videoFadeInFrames == 12)
        #expect(outgoingSound.timelineEndFrame == 56)
        #expect(incomingSound.timelineStartFrame == 44)
        #expect(incomingSound.sourceIn == RationalTime(value: 44, timescale: 25))
        #expect(outgoingSound.audioFadeOutFrames == 12)
        #expect(incomingSound.audioFadeInFrames == 12)
        #expect(edited.durationFrames == project.durationFrames)
        try EditEngine.validate(edited)
    }

    @Test
    func crossDissolveRequiresIncomingSourceHandle() throws {
        var project = ProjectDocument()
        let asset = MediaAsset(name: "fixture.mov", path: "/tmp/fixture.mov", duration: RationalTime(value: 5, timescale: 1))
        project.mediaAssets.append(asset)
        let track = project.videoTrack!
        let outgoing = TimelineClip(assetID: asset.id, trackID: track.id, timelineStartFrame: 0, durationFrames: 50)
        let incoming = TimelineClip(assetID: asset.id, trackID: track.id, timelineStartFrame: 50, durationFrames: 50)
        project.clips = [outgoing, incoming]

        #expect(throws: TimelineError.self) {
            try EditEngine.crossDissolveBefore(clipID: incoming.id, durationFrames: 12, in: project)
        }
    }

    @Test
    func rationalFrameConversionRoundsToNearestProjectFrame() {
        #expect(FrameRate.fps2997.frame(for: RationalTime(value: 1_001, timescale: 1_000)) == 30)
        #expect(FrameRate.fps25.frame(for: RationalTime(value: 62, timescale: 25)) == 62)
    }

    @Test
    func captionsAreClippedToTheExportedTimeline() {
        let trackID = UUID()
        let captions = [
            Caption(trackID: trackID, startFrame: 0, endFrame: 25, text: "inside"),
            Caption(trackID: trackID, startFrame: 20, endFrame: 40, text: "crossing"),
            Caption(trackID: trackID, startFrame: 30, endFrame: 50, text: "outside")
        ]

        let clipped = SRTParser.clipped(captions, to: 30)

        #expect(clipped.map(\.text) == ["inside", "crossing"])
        #expect(clipped[1].startFrame == 20)
        #expect(clipped[1].endFrame == 30)
    }

    @Test
    func rippleDeleteRemovesPhraseAcrossTracksAndRemapsLaterCaptions() throws {
        var project = ProjectDocument(name: "Transcript ripple")
        let asset = MediaAsset(name: "Interview.mov", path: "/tmp/Interview.mov", duration: RationalTime(value: 30, timescale: 1))
        project.mediaAssets = [asset]
        let video = project.videoTrack!
        let audio = project.audioTrack!
        let title = project.titleTrack!
        let captions = project.captionTrack!
        let brollTrack = TimelineTrack(name: "V2", kind: .video)
        project.tracks.insert(brollTrack, at: 1)
        let linkedGroup = UUID()
        let videoClip = TimelineClip(assetID: asset.id, trackID: video.id, timelineStartFrame: 0, durationFrames: 500, linkedGroupID: linkedGroup)
        let audioClip = TimelineClip(assetID: asset.id, trackID: audio.id, timelineStartFrame: 0, durationFrames: 500, linkedGroupID: linkedGroup)
        let broll = TimelineClip(assetID: asset.id, trackID: brollTrack.id, timelineStartFrame: 50, durationFrames: 200)
        project.clips = [videoClip, audioClip, broll]
        project.captions = [
            Caption(trackID: captions.id, startFrame: 0, endFrame: 50, text: "Before"),
            Caption(trackID: captions.id, startFrame: 100, endFrame: 150, text: "Removed phrase"),
            Caption(trackID: captions.id, startFrame: 90, endFrame: 160, text: "Overlapping phrase"),
            Caption(trackID: captions.id, startFrame: 150, endFrame: 200, text: "After")
        ]
        project.titles = [
            TitleOverlay(trackID: title.id, startFrame: 0, endFrame: 500, text: "Interview title"),
            TitleOverlay(trackID: title.id, startFrame: 200, endFrame: 250, text: "After edit")
        ]

        let edited = try EditEngine.rippleDelete(project, from: 100, to: 150)

        #expect(project.clips.count == 3)
        let videoParts = edited.clips.filter { $0.trackID == video.id }.sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        let audioParts = edited.clips.filter { $0.trackID == audio.id }.sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        #expect(videoParts.count == 2)
        #expect(audioParts.count == 2)
        #expect(videoParts.map(\.timelineStartFrame) == [0, 100])
        #expect(audioParts.map(\.timelineStartFrame) == [0, 100])
        #expect(videoParts.map(\.durationFrames) == [100, 350])
        #expect(audioParts.map(\.durationFrames) == [100, 350])
        #expect(videoParts[1].sourceIn.seconds == 6)
        #expect(audioParts[1].sourceIn.seconds == 6)
        #expect(videoParts[0].linkedGroupID == audioParts[0].linkedGroupID)
        #expect(videoParts[1].linkedGroupID == audioParts[1].linkedGroupID)
        #expect(videoParts[0].linkedGroupID != videoParts[1].linkedGroupID)

        let brollParts = edited.clips.filter { $0.trackID == brollTrack.id }.sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        #expect(brollParts.count == 2)
        #expect(brollParts.map(\.timelineStartFrame) == [50, 100])
        #expect(brollParts.map(\.durationFrames) == [50, 100])
        #expect(brollParts[1].sourceIn.seconds == 4)

        #expect(edited.captions.map(\.text) == ["Before", "After"])
        #expect(edited.captions.map(\.startFrame) == [0, 100])
        #expect(edited.titles?.map(\.endFrame) == [450, 200])
        try EditEngine.validate(edited)
    }

    @Test
    func rippleDeleteKeepsCaptionTimeOutsideAWordSizedCut() throws {
        var project = ProjectDocument(name: "Timed filler word")
        let asset = MediaAsset(name: "Interview.mov", path: "/tmp/Interview.mov", duration: RationalTime(value: 10, timescale: 1))
        project.mediaAssets = [asset]
        let video = try #require(project.videoTrack)
        let captions = try #require(project.captionTrack)
        project.clips = [TimelineClip(assetID: asset.id, trackID: video.id, timelineStartFrame: 0, durationFrames: 250)]
        project.captions = [
            Caption(trackID: captions.id, startFrame: 25, endFrame: 200, text: "I, um, think so.")
        ]

        let edited = try EditEngine.rippleDelete(project, from: 50, to: 55)

        #expect(edited.captions.count == 1)
        #expect(edited.captions[0].startFrame == 25)
        #expect(edited.captions[0].endFrame == 195)
        #expect(edited.captions[0].text == "I, um, think so.")
    }

    @Test
    func rippleDeleteRefusesInvalidRangesAndRangesThatCrossDissolves() throws {
        let asset = MediaAsset(name: "Edit.mov", path: "/tmp/Edit.mov", duration: RationalTime(value: 20, timescale: 1))
        var project = ProjectDocument(name: "Dissolve")
        project.mediaAssets = [asset]
        let track = project.videoTrack!
        let first = TimelineClip(assetID: asset.id, trackID: track.id, timelineStartFrame: 0, durationFrames: 250)
        let second = TimelineClip(
            assetID: asset.id,
            trackID: track.id,
            timelineStartFrame: 250,
            durationFrames: 250,
            sourceIn: RationalTime(value: 10, timescale: 1)
        )
        project.clips = [first, second]
        project = try EditEngine.crossDissolveBefore(clipID: second.id, durationFrames: 25, in: project)

        #expect(throws: TimelineError.invalidRippleDelete) {
            try EditEngine.rippleDelete(project, from: 200, to: 200)
        }
        #expect(!EditEngine.canRippleDelete(project, from: 200, to: 200))
        #expect(throws: TimelineError.rippleCutCrossesTransition) {
            try EditEngine.rippleDelete(project, from: 245, to: 250)
        }
        #expect(!EditEngine.canRippleDelete(project, from: 245, to: 250))
        #expect(EditEngine.canRippleDelete(project, from: 50, to: 75))
    }

    @Test
    func transcriptAssemblyMakesSeparateGaplessProjectAndKeepsLinkedSourceRanges() throws {
        var project = ProjectDocument(name: "Interview review")
        let asset = MediaAsset(name: "Interview.mov", path: "/tmp/Interview.mov", duration: RationalTime(value: 30, timescale: 1))
        project.mediaAssets = [asset]
        let video = project.videoTrack!
        let audio = project.audioTrack!
        let titleTrack = project.titleTrack!
        let captionTrack = project.captionTrack!
        let brollTrack = TimelineTrack(name: "V2", kind: .video)
        project.tracks.insert(brollTrack, at: 1)

        let sourceGroup = UUID()
        let sourceIn = RationalTime(value: 1, timescale: 1)
        let interviewVideo = TimelineClip(
            assetID: asset.id, trackID: video.id, timelineStartFrame: 0, durationFrames: 500,
            sourceIn: sourceIn, linkedGroupID: sourceGroup, videoFadeInFrames: 10, videoFadeOutFrames: 10
        )
        let interviewAudio = TimelineClip(
            assetID: asset.id, trackID: audio.id, timelineStartFrame: 0, durationFrames: 500,
            sourceIn: sourceIn, linkedGroupID: sourceGroup, audioFadeInFrames: 10, audioFadeOutFrames: 10
        )
        let broll = TimelineClip(assetID: asset.id, trackID: brollTrack.id, timelineStartFrame: 40, durationFrames: 190)
        let title = TitleOverlay(trackID: titleTrack.id, startFrame: 45, endFrame: 225, text: "Interview")
        let first = Caption(trackID: captionTrack.id, startFrame: 50, endFrame: 75, text: "First selected cue", isImportant: true)
        let adjacent = Caption(trackID: captionTrack.id, startFrame: 75, endFrame: 100, text: "Adjacent selected cue")
        let unselected = Caption(trackID: captionTrack.id, startFrame: 150, endFrame: 175, text: "Leave this behind")
        let last = Caption(trackID: captionTrack.id, startFrame: 200, endFrame: 225, text: "Last selected cue")
        project.clips = [interviewVideo, interviewAudio, broll]
        project.titles = [title]
        project.captions = [first, adjacent, unselected, last]

        let assembled = try EditEngine.assembleTranscriptSelection(project, captionIDs: [first.id, adjacent.id, last.id])

        #expect(assembled.id != project.id)
        #expect(assembled.name == "Interview review Transcript Assembly")
        #expect(project.clips == [interviewVideo, interviewAudio, broll])
        #expect(project.captions.contains(unselected))
        #expect(assembled.captions.map(\.text) == [first.text, adjacent.text, last.text])
        #expect(assembled.captions.first?.isImportant == true)
        #expect(assembled.captions.dropFirst().allSatisfy { !$0.isImportant })
        #expect(assembled.captions.map(\.startFrame) == [0, 25, 50])
        #expect(assembled.captions.map(\.endFrame) == [25, 50, 75])
        #expect(assembled.durationFrames == 75)

        let videoParts = assembled.clips.filter { $0.trackID == video.id }.sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        let audioParts = assembled.clips.filter { $0.trackID == audio.id }.sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        #expect(videoParts.map(\.timelineStartFrame) == [0, 50])
        #expect(audioParts.map(\.timelineStartFrame) == [0, 50])
        #expect(videoParts.map(\.durationFrames) == [50, 25])
        #expect(audioParts.map(\.durationFrames) == [50, 25])
        #expect(videoParts.map(\.sourceIn) == [RationalTime(value: 3, timescale: 1), RationalTime(value: 9, timescale: 1)])
        #expect(audioParts.map(\.sourceIn) == videoParts.map(\.sourceIn))
        #expect(videoParts.map(\.linkedGroupID) == audioParts.map(\.linkedGroupID))
        #expect(videoParts[0].linkedGroupID != videoParts[1].linkedGroupID)
        #expect(videoParts[0].videoFadeInFrames == nil)
        #expect(audioParts[0].audioFadeInFrames == nil)
        #expect(assembled.titles?.map(\.text) == ["Interview", "Interview"])
        try EditEngine.validate(assembled)
    }

    @Test
    func transcriptAssemblyRejectsCueRangesWithPictureGaps() throws {
        var project = ProjectDocument(name: "Interview with a gap")
        let asset = MediaAsset(name: "Interview.mov", path: "/tmp/Interview.mov", duration: RationalTime(value: 20, timescale: 1))
        project.mediaAssets = [asset]
        let video = project.videoTrack!
        let captionTrack = project.captionTrack!
        project.clips = [
            TimelineClip(assetID: asset.id, trackID: video.id, timelineStartFrame: 0, durationFrames: 100),
            TimelineClip(assetID: asset.id, trackID: video.id, timelineStartFrame: 150, durationFrames: 100)
        ]
        let cue = Caption(trackID: captionTrack.id, startFrame: 90, endFrame: 160, text: "Crosses missing picture")
        project.captions = [cue]

        #expect(throws: TimelineError.invalidTranscriptSelection) {
            try EditEngine.assembleTranscriptSelection(project, captionIDs: [cue.id])
        }
        #expect(throws: TimelineError.invalidTranscriptSelection) {
            try EditEngine.assembleTranscriptSelection(project, captionIDs: [UUID()])
        }
    }

    @Test
    func transcriptAssemblyCanReorderWholePassagesAndKeepsLinkedAudio() throws {
        var project = ProjectDocument(name: "Interview order")
        let asset = MediaAsset(name: "Interview.mov", path: "/tmp/Interview.mov", duration: RationalTime(value: 30, timescale: 1))
        project.mediaAssets = [asset]
        let videoTrack = project.videoTrack!
        let audioTrack = project.audioTrack!
        let captionTrack = project.captionTrack!
        let linkedID = UUID()
        project.clips = [
            TimelineClip(assetID: asset.id, trackID: videoTrack.id, timelineStartFrame: 0, durationFrames: 500, linkedGroupID: linkedID),
            TimelineClip(assetID: asset.id, trackID: audioTrack.id, timelineStartFrame: 0, durationFrames: 500, linkedGroupID: linkedID)
        ]
        let opening = Caption(trackID: captionTrack.id, startFrame: 10, endFrame: 20, text: "Opening")
        let middle = Caption(trackID: captionTrack.id, startFrame: 100, endFrame: 120, text: "Middle")
        let closing = Caption(trackID: captionTrack.id, startFrame: 200, endFrame: 230, text: "Closing")
        project.captions = [opening, middle, closing]

        let assembled = try EditEngine.assembleTranscriptSelection(
            project,
            orderedCaptionIDs: [closing.id, opening.id, middle.id]
        )

        #expect(assembled.captions.map(\.text) == ["Closing", "Opening", "Middle"])
        #expect(assembled.captions.map(\.startFrame) == [0, 30, 40])
        let assembledVideo = assembled.clips.filter { $0.trackID == videoTrack.id }
        let assembledAudio = assembled.clips.filter { $0.trackID == audioTrack.id }
        #expect(assembledVideo.map { project.frameRate.frame(for: $0.sourceIn) } == [200, 10, 100])
        #expect(assembledVideo.map(\.timelineStartFrame) == assembledAudio.map(\.timelineStartFrame))
        #expect(assembledVideo.map(\.durationFrames) == assembledAudio.map(\.durationFrames))
        #expect(zip(assembledVideo, assembledAudio).allSatisfy { $0.linkedGroupID == $1.linkedGroupID })
        #expect(project.captions.map(\.text) == ["Opening", "Middle", "Closing"])
    }

    @Test
    func transcriptAssemblyRejectsReorderingInsideATouchingPassage() throws {
        var project = ProjectDocument(name: "Interview order")
        let asset = MediaAsset(name: "Interview.mov", path: "/tmp/Interview.mov", duration: RationalTime(value: 10, timescale: 1))
        project.mediaAssets = [asset]
        let video = project.videoTrack!
        let captionTrack = project.captionTrack!
        project.clips = [TimelineClip(assetID: asset.id, trackID: video.id, timelineStartFrame: 0, durationFrames: 250)]
        let first = Caption(trackID: captionTrack.id, startFrame: 10, endFrame: 20, text: "First half")
        let second = Caption(trackID: captionTrack.id, startFrame: 20, endFrame: 30, text: "Second half")
        let later = Caption(trackID: captionTrack.id, startFrame: 100, endFrame: 120, text: "Later")
        project.captions = [first, second, later]

        #expect(try EditEngine.transcriptAssemblyPassageIDs(in: project, captionIDs: [first.id, second.id, later.id]) == [
            [first.id, second.id], [later.id]
        ])
        #expect(throws: TimelineError.invalidTranscriptSelection) {
            try EditEngine.assembleTranscriptSelection(project, orderedCaptionIDs: [first.id, later.id, second.id])
        }
    }

    @Test
    func captionImportanceDefaultsFalseAndRoundTripsWhileLegacyJSONStillLoads() throws {
        let caption = Caption(
            trackID: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
            startFrame: 12,
            endFrame: 30,
            text: "A significant customer quote",
            isImportant: true,
            transcriptionConfidence: 0.84
        )
        let encoded = try JSONEncoder().encode(caption)
        let decoded = try JSONDecoder().decode(Caption.self, from: encoded)
        #expect(decoded == caption)

        let legacyJSON = Data(#"{"id":"11111111-1111-1111-1111-111111111111","trackID":"22222222-2222-2222-2222-222222222222","startFrame":12,"endFrame":30,"text":"A significant customer quote"}"#.utf8)
        let legacy = try JSONDecoder().decode(Caption.self, from: legacyJSON)
        #expect(!legacy.isImportant)
        #expect(legacy.transcriptionConfidence == nil)
    }

    @Test
    func timelineValidationRejectsOutOfRangeCaptionConfidence() {
        var project = ProjectDocument(name: "Invalid transcript confidence")
        let trackID = project.captionTrack!.id
        let caption = Caption(
            trackID: trackID, startFrame: 0, endFrame: 10, text: "Uncertain words",
            transcriptionConfidence: 0.8, minimumTranscriptionConfidence: 1.2
        )
        project.captions = [caption]

        #expect(throws: TimelineError.invalidCaption(caption.id)) {
            try EditEngine.validate(project)
        }
    }

    @Test
    func timelineMarkersRoundTripAndProjectsWithoutMarkersStillDecode() throws {
        var project = ProjectDocument(name: "Marker compatibility")
        let marker = TimelineMarker(frame: 0, name: "Opening")
        project.markers = [marker]

        let encoded = try JSONEncoder().encode(project)
        let decoded = try JSONDecoder().decode(ProjectDocument.self, from: encoded)
        #expect(decoded.markers == [marker])

        var legacyObject = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacyObject.removeValue(forKey: "markers")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyObject)
        let legacyProject = try JSONDecoder().decode(ProjectDocument.self, from: legacyData)
        #expect(legacyProject.markers == nil)
    }

    @Test
    func timelineMarkerValidationRejectsBadFramesNamesAndDuplicateIDs() throws {
        let id = UUID()
        var project = ProjectDocument()
        project.markers = [TimelineMarker(id: id, frame: -1, name: "Negative")]
        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }

        project.markers = [TimelineMarker(id: id, frame: 1, name: "Past End")]
        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }

        project.markers = [TimelineMarker(id: id, frame: 0, name: "  ")]
        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }

        project.markers = [TimelineMarker(id: id, frame: 0, name: String(repeating: "x", count: 101))]
        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }

        project.markers = [TimelineMarker(id: id, frame: 0), TimelineMarker(id: id, frame: 0)]
        #expect(throws: TimelineError.self) { try EditEngine.validate(project) }
    }

    @Test
    func rippleDeleteDropsMarkersInCutAndShiftsMarkersAtAndAfterCutEnd() throws {
        var project = ProjectDocument(name: "Marker ripple")
        let asset = MediaAsset(name: "Edit.mov", path: "/tmp/Edit.mov", duration: RationalTime(value: 10, timescale: 1))
        project.mediaAssets = [asset]
        let video = try #require(project.videoTrack)
        project.clips = [TimelineClip(assetID: asset.id, trackID: video.id, timelineStartFrame: 0, durationFrames: 250)]
        project.markers = [
            TimelineMarker(frame: 25, name: "Before"),
            TimelineMarker(frame: 100, name: "Cut Start"),
            TimelineMarker(frame: 149, name: "Inside"),
            TimelineMarker(frame: 150, name: "Cut End"),
            TimelineMarker(frame: 225, name: "After"),
            TimelineMarker(frame: 250, name: "Sequence End")
        ]

        let edited = try EditEngine.rippleDelete(project, from: 100, to: 150)

        #expect(edited.markers?.map(\.name) == ["Before", "Cut End", "After", "Sequence End"])
        #expect(edited.markers?.map(\.frame) == [25, 100, 175, 200])
        try EditEngine.validate(edited)
    }

    @Test
    func transcriptAssemblyCarriesMarkersWithTheirSelectedPassages() throws {
        var project = ProjectDocument(name: "Marker passages")
        let asset = MediaAsset(name: "Interview.mov", path: "/tmp/Interview.mov", duration: RationalTime(value: 20, timescale: 1))
        project.mediaAssets = [asset]
        let video = try #require(project.videoTrack)
        let captions = try #require(project.captionTrack)
        project.clips = [TimelineClip(assetID: asset.id, trackID: video.id, timelineStartFrame: 0, durationFrames: 500)]
        let early = Caption(trackID: captions.id, startFrame: 10, endFrame: 20, text: "Early")
        let later = Caption(trackID: captions.id, startFrame: 100, endFrame: 120, text: "Later")
        project.captions = [early, later]
        project.markers = [
            TimelineMarker(frame: 10, name: "Early In"),
            TimelineMarker(frame: 15, name: "Early Note"),
            TimelineMarker(frame: 20, name: "Early Out"),
            TimelineMarker(frame: 100, name: "Later In"),
            TimelineMarker(frame: 110, name: "Later Note"),
            TimelineMarker(frame: 120, name: "Later Out")
        ]

        let assembled = try EditEngine.assembleTranscriptSelection(project, orderedCaptionIDs: [later.id, early.id])

        #expect(assembled.markers?.map(\.name) == ["Later In", "Later Note", "Early In", "Early Note"])
        #expect(assembled.markers?.map(\.frame) == [0, 10, 20, 25])
        #expect(assembled.markers?.allSatisfy { marker in !(project.markers ?? []).contains(where: { $0.id == marker.id }) } == true)
        try EditEngine.validate(assembled)
    }

    @Test
    func mentorSourceFrameSamplingStaysInsideSelectedClipAndIncludesCurrentPlayhead() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "FramewiseMentorFrames-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: url) }
        try await makeTinyVideoFile(at: url)

        var project = ProjectDocument(name: "Mentor frame sample", frameRate: .fps25)
        let videoTrack = try #require(project.videoTrack)
        let asset = MediaAsset(
            name: "Sample.mov",
            path: url.path,
            duration: RationalTime(value: 1, timescale: 1),
            width: 64,
            height: 36,
            nominalFrameRate: 25
        )
        project.mediaAssets = [asset]
        let clip = TimelineClip(
            assetID: asset.id,
            trackID: videoTrack.id,
            timelineStartFrame: 50,
            durationFrames: 25
        )

        let samples = try await ProjectMediaVisionAnalyzer.mentorSourceFrames(
            for: clip,
            asset: asset,
            projectFrameRate: project.frameRate,
            focusFrame: 62
        )

        #expect(samples.count == 3)
        #expect(samples.allSatisfy { $0.origin == .source })
        #expect(samples.map { $0.timestamp.seconds } == samples.map { $0.timestamp.seconds }.sorted())
        #expect(samples.allSatisfy { $0.timestamp.seconds >= 0 && $0.timestamp.seconds < 1 })
        #expect(samples.contains { abs($0.timestamp.seconds - 0.48) < 0.02 })
        #expect(samples.allSatisfy { !$0.jpegData.isEmpty && $0.jpegData.count <= 1_500_000 })
    }

    @Test
    func mentorProgramFramesIncludeComposedTimelineLayersAndEffects() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "FramewiseMentorProgramFrames-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "sample.mov")
        try await makeTinyVideoFile(at: url, width: 640, height: 360)

        var project = ProjectDocument(name: "Mentor Program frames", frameRate: .fps25)
        let videoTrack = try #require(project.videoTrack)
        let titleTrack = try #require(project.titleTrack)
        let captionTrack = try #require(project.captionTrack)
        let asset = MediaAsset(
            name: "Sample.mov",
            path: url.path,
            duration: RationalTime(value: 1, timescale: 1),
            width: 640,
            height: 360,
            nominalFrameRate: 25
        )
        project.mediaAssets = [asset]
        project.clips = [TimelineClip(
            assetID: asset.id,
            trackID: videoTrack.id,
            timelineStartFrame: 50,
            durationFrames: 25,
            videoAdjustment: VideoAdjustment(scale: 0.9, opacity: 0.9),
            colorAdjustment: ColorAdjustment(exposureEV: 1.2)
        )]
        project.titles = [TitleOverlay(
            trackID: titleTrack.id,
            startFrame: 50,
            endFrame: 75,
            text: "PROGRAM TITLE",
            fontScale: 0.11,
            foreground: .white,
            background: RGBAColor(red: 0.8, green: 0.05, blue: 0.05, alpha: 0.95),
            horizontalMarginFraction: 0.05,
            verticalPositionFraction: 0.5
        )]
        project.captions = [Caption(
            trackID: captionTrack.id,
            startFrame: 50,
            endFrame: 75,
            text: "PROGRAM CAPTION"
        )]
        project.captionStyle = CaptionStyle(
            fontScale: 0.11,
            foreground: .white,
            background: RGBAColor(red: 0, green: 0, blue: 0, alpha: 0.9),
            horizontalMarginFraction: 0.05,
            bottomMarginFraction: 0.05
        )

        let samples = try await ProjectMediaVisionAnalyzer.mentorProgramFrames(
            in: project,
            selectedClipID: project.clips[0].id,
            focusFrame: 62,
            maximumDimension: 640
        )

        #expect(samples.count == 3)
        #expect(samples.allSatisfy { $0.origin == .programOutput })
        #expect(samples.map { $0.timestamp.seconds } == samples.map { $0.timestamp.seconds }.sorted())
        #expect(samples.allSatisfy { $0.timestamp.seconds >= 2 && $0.timestamp.seconds < 3 })
        #expect(samples.contains { abs($0.timestamp.seconds - 2.48) < 0.02 })
        #expect(samples.allSatisfy { !$0.jpegData.isEmpty && $0.jpegData.count <= 1_500_000 })

        let comparisonFrames = try await ProjectMediaVisionAnalyzer.mentorSourceAndProgramFrames(
            in: project,
            selectedClipID: project.clips[0].id,
            focusFrame: 62,
            maximumDimension: 640
        )
        #expect(comparisonFrames.count == 2)
        #expect(comparisonFrames.map(\.origin) == [.source, .programOutput])
        #expect(abs(comparisonFrames[0].timestamp.seconds - 0.48) < 0.02)
        #expect(abs(comparisonFrames[1].timestamp.seconds - 2.48) < 0.02)
        let sourceLuma = try #require(ProjectVisualFrameStatisticsAnalyzer.luminance(for: comparisonFrames[0]))
        let programLuma = try #require(ProjectVisualFrameStatisticsAnalyzer.luminance(for: comparisonFrames[1]))
        #expect((0...1).contains(sourceLuma.mean))
        #expect((0...1).contains(programLuma.mean))
        #expect((0...1).contains(programLuma.nearBlackPercent))
        #expect((0...1).contains(programLuma.nearWhitePercent))

        let focusedSample = try #require(samples.first { abs($0.timestamp.seconds - 2.48) < 0.02 })
        let programSource = try #require(CGImageSourceCreateWithData(focusedSample.jpegData as CFData, nil))
        let programFrame = try #require(CGImageSourceCreateImageAtIndex(programSource, 0, nil))

        var withoutText = project
        withoutText.captions = []
        withoutText.titles = []
        let noTextComposition = try await VideoExporter.makePreviewComposition(
            withoutText,
            includeAudio: false,
            includeCoreAnimationOverlays: false,
            maximumPreviewDimension: 640
        )
        let noTextGenerator = AVAssetImageGenerator(asset: noTextComposition.asset)
        noTextGenerator.videoComposition = noTextComposition.videoComposition
        let gradedFrame = try noTextGenerator.copyCGImage(at: CMTime(value: 62, timescale: 25), actualTime: nil)
        #expect(differingPixelCount(programFrame, gradedFrame) > 500, "Program still should include title/caption overlays.")

        withoutText.clips[0].colorAdjustment = nil
        let ungradedComposition = try await VideoExporter.makePreviewComposition(
            withoutText,
            includeAudio: false,
            maximumPreviewDimension: 640
        )
        let ungradedGenerator = AVAssetImageGenerator(asset: ungradedComposition.asset)
        ungradedGenerator.videoComposition = ungradedComposition.videoComposition
        let ungradedFrame = try ungradedGenerator.copyCGImage(at: CMTime(value: 62, timescale: 25), actualTime: nil)
        #expect(differingPixelCount(gradedFrame, ungradedFrame) > 500, "Program still should include the saved color grade.")
    }

    private func makeTinyVideoFile(
        at url: URL,
        width: Int = 64,
        height: Int = 36,
        frameRate: FrameRate = .fps25,
        movingPattern: Bool = false
    ) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        writer.movieTimeScale = 240_000
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoExpectedSourceFrameRateKey: max(1, Int(frameRate.framesPerSecond.rounded())),
                AVVideoAverageNonDroppableFrameRateKey: frameRate.framesPerSecond,
                AVVideoAverageBitRateKey: max(1_000_000, width * height * Int(frameRate.framesPerSecond.rounded()))
            ]
        ])
        input.mediaTimeScale = 240_000
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height
            ]
        )
        guard writer.canAdd(input) else { throw writer.error ?? NSError(domain: "FramewiseTimelineTests", code: 1) }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? NSError(domain: "FramewiseTimelineTests", code: 2) }
        writer.startSession(atSourceTime: .zero)

        guard let pool = adaptor.pixelBufferPool else {
            throw writer.error ?? NSError(domain: "FramewiseTimelineTests", code: 3)
        }
        let frameCount = Int(frameRate.framesPerSecond.rounded())
        for frame in 0..<frameCount {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(2))
            }
            var buffer: CVPixelBuffer?
            let status = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &buffer)
            guard status == kCVReturnSuccess, let buffer else {
                throw NSError(domain: "FramewiseTimelineTests", code: Int(status))
            }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let baseAddress = CVPixelBufferGetBaseAddress(buffer) {
                let bytes = baseAddress.assumingMemoryBound(to: UInt8.self)
                let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
                for y in 0..<height {
                    for x in 0..<width {
                        let offset = y * bytesPerRow + x * 4
                        bytes[offset] = movingPattern ? UInt8((x * 3 + frame * 7) % 256) : 40
                        bytes[offset + 1] = movingPattern ? UInt8((y * 5 + frame * 11) % 256) : 130
                        bytes[offset + 2] = movingPattern ? UInt8((x + y + frame * 13) % 256) : 220
                        bytes[offset + 3] = 255
                    }
                }
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            let presentationTime = CMTime(
                value: Int64(frame) * Int64(frameRate.denominator),
                timescale: frameRate.numerator
            )
            guard adaptor.append(buffer, withPresentationTime: presentationTime) else {
                throw writer.error ?? NSError(domain: "FramewiseTimelineTests", code: 4)
            }
        }

        input.markAsFinished()
        await withCheckedContinuation { continuation in
            writer.finishWriting { continuation.resume() }
        }
        guard writer.status == .completed else {
            throw writer.error ?? NSError(domain: "FramewiseTimelineTests", code: 5)
        }
    }
}
