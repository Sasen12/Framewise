import Foundation

public struct FCPXMLExportReport: Sendable {
    public let documentURL: URL
    public let subtitlesURL: URL?
    public let warnings: [String]

    public var summary: String {
        var lines = ["Wrote FCPXML 1.10 to \(documentURL.path)."]
        if let subtitlesURL { lines.append("Wrote the companion subtitles to \(subtitlesURL.path).") }
        if !warnings.isEmpty {
            lines.append("\nItems needing review:\n" + warnings.map { "• \($0)" }.joined(separator: "\n"))
        }
        return lines.joined(separator: "\n")
    }
}

public enum FCPXMLExportError: Error, Equatable, LocalizedError {
    case invalidDestination
    case noVideoClips
    case missingSequenceDimensions
    case overlappingClipsOnTrack(String)
    case invalidXML

    public var errorDescription: String? {
        switch self {
        case .invalidDestination: "Choose a file ending in .fcpxml."
        case .noVideoClips: "Add a video clip to the timeline before exporting an interchange file."
        case .missingSequenceDimensions: "The video used to set the sequence size has no saved frame dimensions. Reimport or relink that media first."
        case .overlappingClipsOnTrack(let name): "Two clips overlap on \(name). Move them to separate tracks before exporting FCPXML."
        case .invalidXML: "Framewise could not verify the generated FCPXML document."
        }
    }
}

/// Exports the exact source references and frame-based arrangement represented by the current timeline.
/// Effects without a documented, equivalent FCPXML representation are reported instead of being dropped silently.
public enum FCPXMLExporter {
    private static let version = "1.10"

    private struct SourceFormat: Hashable {
        var width: Int
        var height: Int
        var frameDuration: RationalTime
    }

    public static func export(_ project: ProjectDocument, to destination: URL) throws -> FCPXMLExportReport {
        try EditEngine.validate(project)
        guard destination.pathExtension.lowercased() == "fcpxml" else {
            throw FCPXMLExportError.invalidDestination
        }

        let videoTracks = project.tracks.filter { $0.kind == .video }
        let audioTracks = project.tracks.filter { $0.kind == .audio }
        let trackByID = Dictionary(uniqueKeysWithValues: project.tracks.map { ($0.id, $0) })
        let videoClips = project.clips.filter {
            trackByID[$0.trackID]?.kind == .video
        }
        guard !videoClips.isEmpty else { throw FCPXMLExportError.noVideoClips }

        for track in project.tracks {
            let clips = project.clips.filter { $0.trackID == track.id }.sorted {
                $0.timelineStartFrame < $1.timelineStartFrame
            }
            for (left, right) in zip(clips, clips.dropFirst()) where left.timelineEndFrame > right.timelineStartFrame {
                if track.kind == .video {
                    // A Framewise dissolve is represented by two overlapping clips on different tracks.
                    throw FCPXMLExportError.overlappingClipsOnTrack(track.name)
                }
            }
        }

        let sequenceAsset = videoClips
            .sorted { lhs, rhs in
                let left = project.tracks.firstIndex(where: { $0.id == lhs.trackID }) ?? 0
                let right = project.tracks.firstIndex(where: { $0.id == rhs.trackID }) ?? 0
                if left != right { return left < right }
                return lhs.timelineStartFrame < rhs.timelineStartFrame
            }
            .compactMap { clip in project.mediaAssets.first(where: { $0.id == clip.assetID }) }
            .first(where: { $0.width > 0 && $0.height > 0 })
        guard let sequenceAsset else { throw FCPXMLExportError.missingSequenceDimensions }

        let referencedAssets = project.mediaAssets.filter { asset in
            project.clips.contains(where: { $0.assetID == asset.id })
        }
        var assetIDs: [UUID: String] = [:]
        for (index, asset) in referencedAssets.enumerated() { assetIDs[asset.id] = "r\(index + 2)" }

        var formatsBySignature: [SourceFormat: String] = [:]
        var formatIDByAsset: [UUID: String] = [:]
        var nextResourceID = referencedAssets.count + 2
        for asset in referencedAssets where asset.width > 0 && asset.height > 0 {
            let sourceFormat = SourceFormat(
                width: asset.width,
                height: asset.height,
                frameDuration: Self.frameDuration(for: asset.nominalFrameRate, fallback: project.frameRate)
            )
            let formatID: String
            if let existingID = formatsBySignature[sourceFormat] {
                formatID = existingID
            } else {
                formatID = "r\(nextResourceID)"
                nextResourceID += 1
                formatsBySignature[sourceFormat] = formatID
            }
            formatIDByAsset[asset.id] = formatID
        }

        var videoLaneByTrack: [UUID: Int] = [:]
        for (index, track) in videoTracks.enumerated() { videoLaneByTrack[track.id] = index + 1 }
        var audioLaneByTrack: [UUID: Int] = [:]
        for (index, track) in audioTracks.enumerated() { audioLaneByTrack[track.id] = -(index + 1) }

        let timelineEnd = project.clips.map(\.timelineEndFrame).max() ?? 0
        guard timelineEnd > 0 else { throw FCPXMLExportError.noVideoClips }
        let duration = project.frameRate.time(forFrame: timelineEnd)
        let frameDuration = project.frameRate.time(forFrame: 1)
        let formatID = "r1"

        var warnings: [String] = []
        let usedTitles = (project.titles ?? []).filter { $0.endFrame > 0 && $0.startFrame < timelineEnd }
        if !usedTitles.isEmpty {
            warnings.append("\(usedTitles.count) title overlay(s) are not included. Framewise has no verified Motion title-template identifier to reference safely.")
        }
        let exportedMarkers = (project.markers ?? []).filter { $0.frame < timelineEnd }
        let omittedMarkers = (project.markers ?? []).count - exportedMarkers.count
        if omittedMarkers > 0 {
            warnings.append("\(omittedMarkers) timeline marker(s) at or beyond the final exported clip frame are omitted.")
        }
        let colorClipCount = project.clips.filter { $0.colorAdjustment != nil }.count
        if colorClipCount > 0 {
            warnings.append("\(colorClipCount) clip color adjustment(s) are omitted. Framewise exposure, white balance, highlight/shadow, contrast, and saturation settings have no verified one-to-one FCPXML mapping.")
        }
        if project.clips.contains(where: { $0.audioNormalizationGainDB != nil }) {
            warnings.append("Loudness-normalization measurements and targets are omitted; the applied audio gain is included as a decibel adjustment.")
        }
        if project.clips.contains(where: { $0.linkedGroupID != nil }) {
            warnings.append("Framewise linked-group identities are not preserved. Linked audio and video are exported on separate lanes at matching source and timeline times.")
        }
        if project.clips.contains(where: { $0.videoFadeInFrames != nil || $0.videoFadeOutFrames != nil || $0.audioFadeInFrames != nil || $0.audioFadeOutFrames != nil }) {
            warnings.append("Clip fades are represented as FCPXML opacity and volume animations; they are not exported as named transition presets.")
        }
        if referencedAssets.contains(where: { !FileManager.default.fileExists(atPath: $0.path) }) {
            warnings.append("One or more referenced source files are currently missing. Their saved paths are retained and may need relinking in the destination editor.")
        }
        warnings.append("Original media timecode origins are not stored in Framewise projects, so source in-points use elapsed media time from the start of each file.")
        if !project.captions.isEmpty {
            warnings.append("Caption text and timing are provided in the companion SRT file; caption styling and title-track artwork are not embedded in the XML.")
        }

        let xml = makeXML(
            project: project,
            assets: referencedAssets,
            assetIDs: assetIDs,
            sourceFormats: formatsBySignature,
            formatIDByAsset: formatIDByAsset,
            videoLaneByTrack: videoLaneByTrack,
            audioLaneByTrack: audioLaneByTrack,
            sequenceAsset: sequenceAsset,
            formatID: formatID,
            frameDuration: frameDuration,
            duration: duration,
            markers: exportedMarkers
        )
        guard let data = xml.data(using: .utf8), (try? XMLDocument(data: data, options: [])) != nil else {
            throw FCPXMLExportError.invalidXML
        }

        let fileManager = FileManager.default
        let directory = destination.deletingLastPathComponent()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        var subtitlesURL: URL?
        var wroteSubtitle = false
        if !project.captions.isEmpty {
            let base = destination.deletingPathExtension().lastPathComponent + ".captions"
            var candidate = directory.appendingPathComponent(base).appendingPathExtension("srt")
            var suffix = 2
            while fileManager.fileExists(atPath: candidate.path) {
                candidate = directory.appendingPathComponent("\(base) \(suffix)").appendingPathExtension("srt")
                suffix += 1
            }
            subtitlesURL = candidate
            try Data(SRTParser.encode(SRTParser.clipped(project.captions, to: timelineEnd), frameRate: project.frameRate).utf8)
                .write(to: candidate, options: .atomic)
            wroteSubtitle = true
        }

        do {
            try data.write(to: destination, options: .atomic)
        } catch {
            if wroteSubtitle, let subtitlesURL { try? fileManager.removeItem(at: subtitlesURL) }
            throw error
        }

        return FCPXMLExportReport(documentURL: destination, subtitlesURL: subtitlesURL, warnings: warnings)
    }

    private static func makeXML(
        project: ProjectDocument,
        assets: [MediaAsset],
        assetIDs: [UUID: String],
        sourceFormats: [SourceFormat: String],
        formatIDByAsset: [UUID: String],
        videoLaneByTrack: [UUID: Int],
        audioLaneByTrack: [UUID: Int],
        sequenceAsset: MediaAsset,
        formatID: String,
        frameDuration: RationalTime,
        duration: RationalTime,
        markers: [TimelineMarker]
    ) -> String {
        let time = XMLNumber.time
        let number = XMLNumber.decimal
        var lines = [
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
            "<!DOCTYPE fcpxml>",
            "<fcpxml version=\"\(version)\">",
            "  <resources>",
            "    <format id=\"\(formatID)\" frameDuration=\"\(time(frameDuration))\" width=\"\(sequenceAsset.width)\" height=\"\(sequenceAsset.height)\" colorSpace=\"1-1-1 (Rec. 709)\"/>"
        ]

        for (sourceFormat, id) in sourceFormats.sorted(by: { $0.value < $1.value }) {
            lines.append("    <format id=\"\(id)\" frameDuration=\"\(time(sourceFormat.frameDuration))\" width=\"\(sourceFormat.width)\" height=\"\(sourceFormat.height)\" colorSpace=\"1-1-1 (Rec. 709)\"/>")
        }

        for asset in assets {
            guard let id = assetIDs[asset.id] else { continue }
            let hasVideo = asset.width > 0 && asset.height > 0
            let usesAudio = project.clips.contains { clip in
                guard clip.assetID == asset.id, let track = project.tracks.first(where: { $0.id == clip.trackID }) else { return false }
                return track.kind == .audio || (track.kind == .video && clip.linkedGroupID == nil)
            }
            var attributes = [
                "id=\"\(id)\"",
                "name=\"\(xmlEscape(asset.name))\"",
                "start=\"0s\"",
                "duration=\"\(time(asset.duration))\""
            ]
            if hasVideo {
                attributes.append("hasVideo=\"1\"")
                if let sourceFormatID = formatIDByAsset[asset.id] {
                    attributes.append("format=\"\(sourceFormatID)\"")
                }
            }
            if usesAudio { attributes.append("hasAudio=\"1\"") }
            let fileURL = URL(fileURLWithPath: asset.path).standardizedFileURL.absoluteURL
            lines.append("    <asset \(attributes.joined(separator: " "))>")
            lines.append("      <media-rep kind=\"original-media\" src=\"\(xmlEscape(fileURL.absoluteString))\"/>")
            lines.append("    </asset>")
        }

        lines.append("  </resources>")
        lines.append("  <event name=\"Framewise Export\">")
        lines.append("    <project name=\"\(xmlEscape(project.name))\">")
        lines.append("      <sequence format=\"\(formatID)\" duration=\"\(time(duration))\" tcStart=\"0s\" tcFormat=\"NDF\" audioLayout=\"stereo\" audioRate=\"48k\">")
        lines.append("        <spine>")
        lines.append("          <gap name=\"Framewise Timeline\" offset=\"0s\" duration=\"\(time(duration))\">")

        let allLanes = videoLaneByTrack.merging(audioLaneByTrack) { _, rhs in rhs }
        let trackByID = Dictionary(uniqueKeysWithValues: project.tracks.map { ($0.id, $0) })
        let hasSoloedAudioTrack = project.tracks.contains { $0.kind == .audio && $0.isSoloed }
        let orderedClips = project.clips.sorted { lhs, rhs in
            if lhs.timelineStartFrame != rhs.timelineStartFrame { return lhs.timelineStartFrame < rhs.timelineStartFrame }
            return (allLanes[lhs.trackID] ?? 0) > (allLanes[rhs.trackID] ?? 0)
        }
        for clip in orderedClips {
            guard let assetID = assetIDs[clip.assetID],
                  let track = trackByID[clip.trackID],
                  let lane = allLanes[clip.trackID] else { continue }
            let isVideo = track.kind == .video
            let start = project.frameRate.time(forFrame: clip.timelineStartFrame)
            let clipDuration = project.frameRate.time(forFrame: clip.durationFrames)
            let sourceStart = clip.sourceIn
            let laneEnabled = track.kind == .video
                ? !track.isHidden
                : !track.isMuted && (!hasSoloedAudioTrack || track.isSoloed)
            let enabled = clip.enabled && laneEnabled
            let sourceEnable: String
            if track.kind == .audio { sourceEnable = "audio" }
            else if clip.linkedGroupID == nil && !hasSoloedAudioTrack { sourceEnable = "all" }
            else { sourceEnable = "video" }
            let clipName = project.mediaAssets.first(where: { $0.id == clip.assetID })?.name ?? track.name
            lines.append("            <asset-clip name=\"\(xmlEscape(clipName)) (\(xmlEscape(track.name)))\" ref=\"\(assetID)\" lane=\"\(lane)\" offset=\"\(time(start))\" start=\"\(time(sourceStart))\" duration=\"\(time(clipDuration))\" srcEnable=\"\(sourceEnable)\" enabled=\"\(enabled ? 1 : 0)\">")
            if isVideo, let adjustment = clip.videoAdjustment {
                if adjustment.cropLeft > 0 || adjustment.cropTop > 0 || adjustment.cropRight > 0 || adjustment.cropBottom > 0 {
                    let aspectScale = Double(sequenceAsset.width) / Double(sequenceAsset.height)
                    let cropLeft = adjustment.cropLeft * aspectScale * 100
                    let cropRight = adjustment.cropRight * aspectScale * 100
                    let cropTop = adjustment.cropTop * 100
                    let cropBottom = adjustment.cropBottom * 100
                    lines.append("              <adjust-crop mode=\"crop\"><crop-rect left=\"\(number(cropLeft))\" top=\"\(number(cropTop))\" right=\"\(number(cropRight))\" bottom=\"\(number(cropBottom))\"/></adjust-crop>")
                }
                if adjustment.scale != 1 || adjustment.offsetX != 0 || adjustment.offsetY != 0 {
                    let aspectScale = Double(sequenceAsset.width) / Double(sequenceAsset.height)
                    let x = adjustment.offsetX * aspectScale * 100
                    let y = -adjustment.offsetY * 100
                    lines.append("              <adjust-transform scale=\"\(number(adjustment.scale * 100)) \(number(adjustment.scale * 100))\" position=\"\(number(x)) \(number(y))\"/>")
                }
                appendBlendAdjustment(
                    to: &lines,
                    amount: adjustment.opacity,
                    fadeIn: clip.videoFadeInFrames,
                    fadeOut: clip.videoFadeOutFrames,
                    project: project
                )
            } else if isVideo {
                appendBlendAdjustment(
                    to: &lines,
                    amount: 1,
                    fadeIn: clip.videoFadeInFrames,
                    fadeOut: clip.videoFadeOutFrames,
                    project: project
                )
            }
            if track.kind == .audio || sourceEnable == "all" {
                let trackGain = track.kind == .audio ? pow(10, track.audioGainDB / 20) : 1
                let linearGain = (clip.audioGain ?? 1)
                    * pow(10, (clip.audioNormalizationGainDB ?? 0) / 20)
                    * trackGain
                let gainDB = linearGain > 0 ? 20 * log10(linearGain) : -96.0
                if abs(gainDB) > 0.000_1 || clip.audioFadeInFrames != nil || clip.audioFadeOutFrames != nil {
                    lines.append("              <adjust-volume>")
                    var fadeAttributes = ""
                    if let fade = clip.audioFadeInFrames, fade > 0 {
                        fadeAttributes += "<fadeIn duration=\"\(time(project.frameRate.time(forFrame: fade)))\" type=\"linear\"/>"
                    }
                    if let fade = clip.audioFadeOutFrames, fade > 0 {
                        fadeAttributes += "<fadeOut duration=\"\(time(project.frameRate.time(forFrame: fade)))\" type=\"linear\"/>"
                    }
                    lines.append("                <param name=\"amount\" value=\"\(number(gainDB))dB\">\(fadeAttributes)</param>")
                    lines.append("              </adjust-volume>")
                }
            }
            lines.append("            </asset-clip>")
        }

        for marker in markers.sorted(by: { $0.frame < $1.frame }) {
            lines.append("            <marker start=\"\(time(project.frameRate.time(forFrame: marker.frame)))\" duration=\"\(time(frameDuration))\" value=\"\(xmlEscape(marker.name))\"/>")
        }

        lines.append("          </gap>")
        lines.append("        </spine>")
        lines.append("      </sequence>")
        lines.append("    </project>")
        lines.append("  </event>")
        lines.append("</fcpxml>")
        return lines.joined(separator: "\n") + "\n"
    }

    private static func appendBlendAdjustment(
        to lines: inout [String],
        amount: Double,
        fadeIn: Int64?,
        fadeOut: Int64?,
        project: ProjectDocument
    ) {
        guard amount < 1 || (fadeIn ?? 0) > 0 || (fadeOut ?? 0) > 0 else { return }
        let value = XMLNumber.decimal(amount)
        var transitions = ""
        if let fadeIn, fadeIn > 0 {
            transitions += "<fadeIn duration=\"\(XMLNumber.time(project.frameRate.time(forFrame: fadeIn)))\" type=\"linear\"/>"
        }
        if let fadeOut, fadeOut > 0 {
            transitions += "<fadeOut duration=\"\(XMLNumber.time(project.frameRate.time(forFrame: fadeOut)))\" type=\"linear\"/>"
        }
        lines.append("              <adjust-blend amount=\"\(value)\"><param name=\"amount\" value=\"\(value)\">\(transitions)</param></adjust-blend>")
    }

    private static func xmlEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private static func frameDuration(for nominalFrameRate: Double, fallback: FrameRate) -> RationalTime {
        guard nominalFrameRate.isFinite, nominalFrameRate > 0 else {
            return fallback.time(forFrame: 1)
        }
        let commonRates: [(Double, FrameRate)] = [
            (23.976, FrameRate(numerator: 24_000, denominator: 1_001)),
            (24, .fps24),
            (25, .fps25),
            (29.97, .fps2997),
            (30, .fps30),
            (50, FrameRate(numerator: 50)),
            (59.94, FrameRate(numerator: 60_000, denominator: 1_001)),
            (60, FrameRate(numerator: 60))
        ]
        if let match = commonRates.first(where: { abs($0.0 - nominalFrameRate) < 0.02 }) {
            return match.1.time(forFrame: 1)
        }
        let scaledRate = max(1, Int32((nominalFrameRate * 1_000).rounded()))
        return RationalTime(value: 1_000, timescale: scaledRate)
    }
}

private enum XMLNumber {
    static func time(_ time: RationalTime) -> String {
        if time.value == 0 { return "0s" }
        if time.timescale == 1 { return "\(time.value)s" }
        return "\(time.value)/\(time.timescale)s"
    }

    static func decimal(_ value: Double) -> String {
        guard value.isFinite else { return "0" }
        return String(format: "%.8g", value)
    }
}
