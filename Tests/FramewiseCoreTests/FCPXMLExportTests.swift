import Foundation
import FramewiseCore
import Testing

@Suite("FCPXML interchange")
struct FCPXMLExportTests {
    @Test
    func exportsExactSourceRangesLanesFadesAndCompanionCaptions() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let destination = directory.appending(path: "Framewise Cut.fcpxml")
        let existingSidecar = directory.appending(path: "Framewise Cut.captions.srt")
        try Data("leave this existing subtitle file alone".utf8).write(to: existingSidecar)

        var project = makeProject()
        project.name = "Interview & B-roll <Cut>"
        project.markers = [
            TimelineMarker(frame: 15, name: "Beat & pause"),
            TimelineMarker(frame: 75, name: "Closing thought"),
            TimelineMarker(frame: 90, name: "At sequence end")
        ]
        let report = try FCPXMLExporter.export(project, to: destination)

        #expect(report.documentURL == destination)
        #expect(report.subtitlesURL?.lastPathComponent == "Framewise Cut.captions 2.srt")
        #expect(String(data: try Data(contentsOf: existingSidecar), encoding: .utf8) == "leave this existing subtitle file alone")
        #expect(FileManager.default.fileExists(atPath: destination.path))
        #expect(FileManager.default.fileExists(atPath: report.subtitlesURL?.path ?? ""))
        #expect(report.warnings.contains(where: { $0.contains("linked-group identities") }))
        #expect(report.warnings.contains(where: { $0.contains("color adjustment") }))
        #expect(report.warnings.contains(where: { $0.contains("title overlay") }))
        #expect(report.warnings.contains(where: { $0.contains("companion SRT") }))
        #expect(report.warnings.contains(where: { $0.contains("timeline marker(s) at or beyond") }))

        let data = try Data(contentsOf: destination)
        if let fixturePath = ProcessInfo.processInfo.environment["FRAMEWISE_FCPXML_FIXTURE_PATH"] {
            try data.write(to: URL(fileURLWithPath: fixturePath), options: .atomic)
        }
        let document = try XMLDocument(data: data, options: [])
        let clips = try document.nodes(forXPath: "//asset-clip").compactMap { $0 as? XMLElement }
        #expect(clips.count == 4)
        #expect(document.rootElement()?.attribute(forName: "version")?.stringValue == "1.10")
        #expect(String(data: data, encoding: .utf8)?.contains("Interview &amp; B-roll &lt;Cut&gt;") == true)
        let formats = try document.nodes(forXPath: "//resources/format").compactMap { $0 as? XMLElement }
        #expect(formats.count == 3)
        let markers = try document.nodes(forXPath: "//sequence/spine/gap/marker").compactMap { $0 as? XMLElement }
        #expect(markers.count == 2)
        let firstMarker = try #require(markers.first)
        let secondMarker = try #require(markers.dropFirst().first)
        #expect(firstMarker.attribute(forName: "start")?.stringValue == "1001/2000s")
        #expect(firstMarker.attribute(forName: "duration")?.stringValue == "1001/30000s")
        #expect(firstMarker.attribute(forName: "value")?.stringValue == "Beat & pause")
        #expect(secondMarker.attribute(forName: "start")?.stringValue == "1001/400s")
        let referencedMedia = try #require(document.nodes(forXPath: "//media-rep").first as? XMLElement)
        #expect(referencedMedia.attribute(forName: "src")?.stringValue == "file:///tmp/Interview%20&%20Picture.mov")

        let clipByName = Dictionary(uniqueKeysWithValues: clips.compactMap { clip -> (String, XMLElement)? in
            guard let name = clip.attribute(forName: "name")?.stringValue else { return nil }
            return (name, clip)
        })
        let interviewVideo = try #require(clipByName["Interview & Picture (V1)"])
        #expect(interviewVideo.attribute(forName: "lane")?.stringValue == "1")
        #expect(interviewVideo.attribute(forName: "start")?.stringValue == "5/3s")
        #expect(interviewVideo.attribute(forName: "duration")?.stringValue == "1001/1000s")
        #expect(interviewVideo.attribute(forName: "srcEnable")?.stringValue == "video")

        let interviewAudio = try #require(clipByName["Interview & Picture (A1)"])
        #expect(interviewAudio.attribute(forName: "lane")?.stringValue == "-1")
        #expect(interviewAudio.attribute(forName: "enabled")?.stringValue == "1")
        let interviewGain = try #require(interviewAudio.elements(forName: "adjust-volume").first?.elements(forName: "param").first)
        let interviewGainDB = try #require(interviewGain.attribute(forName: "value")?.stringValue)
        #expect(abs((Double(interviewGainDB.replacingOccurrences(of: "dB", with: "")) ?? 0) + 10.0206) < 0.001)

        let broll = try #require(clipByName["B-roll <Shot> (V2)"])
        #expect(broll.attribute(forName: "lane")?.stringValue == "2")
        #expect(broll.attribute(forName: "offset")?.stringValue == "1001/500s")
        #expect(broll.attribute(forName: "srcEnable")?.stringValue == "video")
        #expect(broll.elements(forName: "adjust-crop").count == 1)
        let transform = try #require(broll.elements(forName: "adjust-transform").first)
        #expect(transform.attribute(forName: "scale")?.stringValue == "120 120")
        #expect(broll.elements(forName: "adjust-blend").first?.elements(forName: "param").first?.elements(forName: "fadeIn").count == 1)

        let audioClips = clips.filter { $0.attribute(forName: "srcEnable")?.stringValue == "audio" }
        #expect(audioClips.compactMap { $0.attribute(forName: "lane")?.stringValue }.sorted() == ["-1", "-2"])
        #expect(audioClips.allSatisfy { $0.elements(forName: "adjust-volume").count == 1 })
        #expect(try #require(clipByName["B-roll <Shot> (A2)"]).attribute(forName: "enabled")?.stringValue == "0")

        let subtitleText = try String(contentsOf: try #require(report.subtitlesURL), encoding: .utf8)
        #expect(subtitleText.contains("Line of dialogue"))
    }

    @Test
    func rejectsAudioOnlyProjectsAndSameLaneVideoOverlaps() throws {
        let audioOnly = ProjectDocument()
        let destination = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).fcpxml")
        #expect(throws: FCPXMLExportError.noVideoClips) {
            try FCPXMLExporter.export(audioOnly, to: destination)
        }

        var project = makeProject()
        let trackID = try #require(project.tracks.first(where: { $0.kind == .video })?.id)
        let existing = try #require(project.clips.first(where: { $0.trackID == trackID }))
        var overlap = existing
        overlap.id = UUID()
        overlap.timelineStartFrame += 10
        overlap.durationFrames = 20
        project.clips.append(overlap)
        #expect(throws: FCPXMLExportError.overlappingClipsOnTrack("V1")) {
            try FCPXMLExporter.export(project, to: destination)
        }
    }

    @Test
    func encodesStandaloneXMLWhenThereAreNoCaptionsAndRejectsOtherExtensions() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        var project = makeProject()
        project.captions = []

        let destination = directory.appending(path: "No Captions.fcpxml")
        let report = try FCPXMLExporter.export(project, to: destination)
        #expect(report.subtitlesURL == nil)
        #expect(report.warnings.allSatisfy { !$0.contains("companion SRT") })

        #expect(throws: FCPXMLExportError.invalidDestination) {
            try FCPXMLExporter.export(project, to: directory.appending(path: "bad.xml"))
        }
    }

    private func makeProject() -> ProjectDocument {
        var project = ProjectDocument(name: "Framewise Test", frameRate: .fps2997)
        let interview = MediaAsset(
            name: "Interview & Picture",
            path: "/tmp/Interview & Picture.mov",
            duration: RationalTime(value: 600, timescale: 1),
            width: 1920,
            height: 1080
        )
        let brollAsset = MediaAsset(
            name: "B-roll <Shot>",
            path: "/tmp/B-roll <Shot>.mov",
            duration: RationalTime(value: 600, timescale: 1),
            width: 3840,
            height: 2160
        )
        project.mediaAssets = [interview, brollAsset]

        let v1 = project.tracks.first(where: { $0.kind == .video })!
        let captions = project.tracks.first(where: { $0.kind == .captions })!
        let a1 = project.tracks.first(where: { $0.kind == .audio })!
        let t1 = project.tracks.first(where: { $0.kind == .titles })!
        let v2 = TimelineTrack(name: "V2", kind: .video)
        let a1Index = project.tracks.firstIndex(where: { $0.id == a1.id })!
        project.tracks[a1Index].audioGainDB = -6
        project.tracks[a1Index].isSoloed = true
        let a2 = TimelineTrack(name: "A2", kind: .audio)
        project.tracks.append(contentsOf: [v2, a2])

        let interviewLink = UUID()
        let brollLink = UUID()
        project.clips = [
            TimelineClip(
                assetID: interview.id, trackID: v1.id,
                timelineStartFrame: 0, durationFrames: 30,
                sourceIn: RationalTime(value: 5, timescale: 3), linkedGroupID: interviewLink
            ),
            TimelineClip(
                assetID: interview.id, trackID: a1.id,
                timelineStartFrame: 0, durationFrames: 30,
                sourceIn: RationalTime(value: 5, timescale: 3), linkedGroupID: interviewLink,
                audioGain: 0.5, audioNormalizationGainDB: 2, audioFadeOutFrames: 5
            ),
            TimelineClip(
                assetID: brollAsset.id, trackID: v2.id,
                timelineStartFrame: 60, durationFrames: 30,
                sourceIn: RationalTime(value: 2, timescale: 1), linkedGroupID: brollLink,
                videoAdjustment: VideoAdjustment(scale: 1.2, offsetX: 0.1, offsetY: -0.1, opacity: 0.75,
                                                 cropLeft: 0.1, cropTop: 0.05, cropRight: 0.1, cropBottom: 0.05),
                colorAdjustment: ColorAdjustment(exposureEV: 0.5),
                videoFadeInFrames: 8
            ),
            TimelineClip(
                assetID: brollAsset.id, trackID: a2.id,
                timelineStartFrame: 60, durationFrames: 30,
                sourceIn: RationalTime(value: 2, timescale: 1), linkedGroupID: brollLink, audioFadeInFrames: 8
            )
        ]
        project.captions = [Caption(trackID: captions.id, startFrame: 5, endFrame: 20, text: "Line of dialogue")]
        project.titles = [TitleOverlay(trackID: t1.id, startFrame: 10, endFrame: 25, text: "Interview title")]
        return project
    }
}
