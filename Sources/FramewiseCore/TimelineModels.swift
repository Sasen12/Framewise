import CoreMedia
import Foundation

public struct RationalTime: Codable, Hashable, Sendable {
    public let value: Int64
    public let timescale: Int32

    public init(value: Int64, timescale: Int32) {
        precondition(timescale > 0, "A rational time needs a positive timescale.")
        let divisor = Self.gcd(value.magnitude, UInt64(timescale))
        self.value = value / Int64(divisor)
        self.timescale = timescale / Int32(divisor)
    }

    public static let zero = RationalTime(value: 0, timescale: 1)

    public init(_ time: CMTime) throws {
        guard time.isValid, time.isNumeric, time.timescale > 0 else {
            throw TimelineError.invalidTime
        }
        self.init(value: time.value, timescale: time.timescale)
    }

    public var cmTime: CMTime { CMTime(value: value, timescale: timescale) }
    public var seconds: Double { Double(value) / Double(timescale) }

    public func adding(_ other: RationalTime) -> RationalTime {
        let result = CMTimeAdd(cmTime, other.cmTime)
        return RationalTime(value: result.value, timescale: result.timescale)
    }

    public func subtracting(_ other: RationalTime) -> RationalTime {
        let result = CMTimeSubtract(cmTime, other.cmTime)
        return RationalTime(value: result.value, timescale: result.timescale)
    }

    private static func gcd(_ lhs: UInt64, _ rhs: UInt64) -> UInt64 {
        var a = lhs
        var b = rhs
        while b != 0 { (a, b) = (b, a % b) }
        return max(a, 1)
    }
}

public struct FrameRate: Codable, Hashable, Sendable {
    public let numerator: Int32
    public let denominator: Int32

    public init(numerator: Int32, denominator: Int32 = 1) {
        precondition(numerator > 0 && denominator > 0, "Frame rate must be positive.")
        let divisor = Self.gcd(numerator, denominator)
        self.numerator = numerator / divisor
        self.denominator = denominator / divisor
    }

    public static let fps23976 = FrameRate(numerator: 24_000, denominator: 1_001)
    public static let fps24 = FrameRate(numerator: 24)
    public static let fps25 = FrameRate(numerator: 25)
    public static let fps30 = FrameRate(numerator: 30)
    public static let fps2997 = FrameRate(numerator: 30_000, denominator: 1_001)
    public static let fps48 = FrameRate(numerator: 48)
    public static let fps50 = FrameRate(numerator: 50)
    public static let fps5994 = FrameRate(numerator: 60_000, denominator: 1_001)
    public static let fps60 = FrameRate(numerator: 60)
    public static let fps100 = FrameRate(numerator: 100)
    public static let fps11988 = FrameRate(numerator: 120_000, denominator: 1_001)
    public static let fps120 = FrameRate(numerator: 120)

    /// Project rates currently exposed in setup and verified through the QuickTime export path.
    /// Higher-rate preview compositions work, but AVAssetExportSession currently emits fewer
    /// frames than requested for 60/120 fps sequences, so those rates must not be offered here.
    public static let supportedProjectRates = [fps24, fps25, fps2997, fps30]

    public var framesPerSecond: Double { Double(numerator) / Double(denominator) }

    public var displayName: String {
        let value = framesPerSecond
        let rounded = value.rounded()
        let precision = abs(value - rounded) < 0.000_001 ? 0 : 3
        return "\(value.formatted(.number.precision(.fractionLength(0...precision)))) fps"
    }

    public func isEquivalent(to other: FrameRate) -> Bool {
        Int64(numerator) * Int64(other.denominator) == Int64(other.numerator) * Int64(denominator)
    }

    /// Derives a frame rate only when AVFoundation's exact frame duration agrees with
    /// the track's nominal rate. Invalid, variable, or inconsistent metadata stays unknown.
    public static func detectedSourceRate(frameDuration: RationalTime?, nominalRate: Double) -> FrameRate? {
        guard let frameDuration,
              frameDuration.value > 0,
              frameDuration.timescale > 0,
              nominalRate.isFinite,
              nominalRate > 0 else { return nil }

        let divisor = gcd(UInt64(frameDuration.timescale), UInt64(frameDuration.value))
        let rateNumerator = UInt64(frameDuration.timescale) / divisor
        let rateDenominator = UInt64(frameDuration.value) / divisor
        guard rateNumerator > 0, rateDenominator > 0,
              rateNumerator <= UInt64(Int32.max), rateDenominator <= UInt64(Int32.max) else { return nil }
        let exactRate = FrameRate(numerator: Int32(rateNumerator), denominator: Int32(rateDenominator))
        guard (1...240).contains(exactRate.framesPerSecond),
              abs(exactRate.framesPerSecond - nominalRate) <= max(0.002, nominalRate * 0.0001) else { return nil }
        return exactRate
    }

    public var isSupportedProjectRate: Bool {
        Self.supportedProjectRates.contains { isEquivalent(to: $0) }
    }

    public func time(forFrame frame: Int64) -> RationalTime {
        RationalTime(value: frame * Int64(denominator), timescale: numerator)
    }

    public func frame(for time: RationalTime) -> Int64 {
        let scaled = CMTimeMultiplyByRatio(time.cmTime, multiplier: numerator, divisor: denominator)
        let integral = CMTimeConvertScale(scaled, timescale: 1, method: .roundHalfAwayFromZero)
        return integral.value
    }

    private static func gcd(_ lhs: Int32, _ rhs: Int32) -> Int32 {
        var a = lhs
        var b = rhs
        while b != 0 { (a, b) = (b, a % b) }
        return max(a, 1)
    }

    private static func gcd(_ lhs: UInt64, _ rhs: UInt64) -> UInt64 {
        var a = lhs
        var b = rhs
        while b != 0 { (a, b) = (b, a % b) }
        return max(a, 1)
    }
}

public struct FrameRateMismatchSuggestion: Identifiable, Hashable, Sendable {
    public let projectID: UUID
    public let projectRate: FrameRate
    public let sourceRate: FrameRate

    public var id: UUID { projectID }
    public var canMatch: Bool { sourceRate.isSupportedProjectRate }

    public init(projectID: UUID, projectRate: FrameRate, sourceRate: FrameRate) {
        self.projectID = projectID
        self.projectRate = projectRate
        self.sourceRate = sourceRate
    }
}

public enum FrameRateImportPolicy {
    public static func shouldEvaluateFirstVideo(_ asset: MediaAsset, in project: ProjectDocument) -> Bool {
        asset.hasVideo == true && project.firstVideoFrameRateCheckCompleted == false
    }

    public static func isUnedited(_ project: ProjectDocument) -> Bool {
        project.clips.isEmpty
            && (project.titles ?? []).isEmpty
            && project.captions.isEmpty
            && (project.markers ?? []).isEmpty
    }

    public static func suggestion(for asset: MediaAsset, in project: ProjectDocument) -> FrameRateMismatchSuggestion? {
        guard isUnedited(project),
              let sourceRate = asset.sourceFrameRate,
              !sourceRate.isEquivalent(to: project.frameRate) else { return nil }
        return FrameRateMismatchSuggestion(
            projectID: project.id,
            projectRate: project.frameRate,
            sourceRate: sourceRate
        )
    }
}

public struct MediaAsset: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var path: String
    public var hasVideo: Bool?
    public var duration: RationalTime
    public var width: Int
    public var height: Int
    public var nominalFrameRate: Double
    /// Exact rational cadence when AVFoundation can validate it; nil for unknown or variable-rate media.
    public var sourceFrameRate: FrameRate?
    public var fileSize: Int64?

    public init(
        id: UUID = UUID(), name: String, path: String, duration: RationalTime,
        hasVideo: Bool = false,
        width: Int = 0, height: Int = 0, nominalFrameRate: Double = 0,
        sourceFrameRate: FrameRate? = nil, fileSize: Int64? = nil
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.hasVideo = hasVideo
        self.duration = duration
        self.width = width
        self.height = height
        self.nominalFrameRate = nominalFrameRate
        self.sourceFrameRate = sourceFrameRate
        self.fileSize = fileSize
    }

    public var url: URL { URL(fileURLWithPath: path) }
}

public struct TimelineTrack: Codable, Identifiable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case video, audio, titles, captions }
    public var id: UUID
    public var name: String
    public var kind: Kind
    public var isMuted: Bool
    public var isHidden: Bool
    public var isSoloed: Bool
    public var audioGainDB: Double
    public var audioPan: Double
    public var audioLowEQDB: Double
    public var audioMidEQDB: Double
    public var audioHighEQDB: Double
    public var audioCompressorThresholdDB: Double
    public var audioCompressorRatio: Double

    public init(
        id: UUID = UUID(), name: String, kind: Kind,
        isMuted: Bool = false, isHidden: Bool = false,
        isSoloed: Bool = false, audioGainDB: Double = 0,
        audioPan: Double = 0, audioLowEQDB: Double = 0, audioMidEQDB: Double = 0,
        audioHighEQDB: Double = 0, audioCompressorThresholdDB: Double = -18,
        audioCompressorRatio: Double = 1
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.isMuted = isMuted
        self.isHidden = isHidden
        self.isSoloed = isSoloed
        self.audioGainDB = audioGainDB
        self.audioPan = audioPan
        self.audioLowEQDB = audioLowEQDB
        self.audioMidEQDB = audioMidEQDB
        self.audioHighEQDB = audioHighEQDB
        self.audioCompressorThresholdDB = audioCompressorThresholdDB
        self.audioCompressorRatio = audioCompressorRatio
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, kind, isMuted, isHidden, isSoloed, audioGainDB
        case audioPan, audioLowEQDB, audioMidEQDB, audioHighEQDB, audioCompressorThresholdDB, audioCompressorRatio
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        kind = try container.decode(Kind.self, forKey: .kind)
        isMuted = try container.decodeIfPresent(Bool.self, forKey: .isMuted) ?? false
        isHidden = try container.decodeIfPresent(Bool.self, forKey: .isHidden) ?? false
        isSoloed = try container.decodeIfPresent(Bool.self, forKey: .isSoloed) ?? false
        audioGainDB = try container.decodeIfPresent(Double.self, forKey: .audioGainDB) ?? 0
        audioPan = try container.decodeIfPresent(Double.self, forKey: .audioPan) ?? 0
        audioLowEQDB = try container.decodeIfPresent(Double.self, forKey: .audioLowEQDB) ?? 0
        audioMidEQDB = try container.decodeIfPresent(Double.self, forKey: .audioMidEQDB) ?? 0
        audioHighEQDB = try container.decodeIfPresent(Double.self, forKey: .audioHighEQDB) ?? 0
        audioCompressorThresholdDB = try container.decodeIfPresent(Double.self, forKey: .audioCompressorThresholdDB) ?? -18
        audioCompressorRatio = try container.decodeIfPresent(Double.self, forKey: .audioCompressorRatio) ?? 1
    }
}

public enum AudioEQBand: String, CaseIterable, Identifiable, Sendable {
    case low, mid, high
    public var id: String { rawValue }
    public var title: String { rawValue.capitalized }
}

public struct TimelineClip: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var assetID: UUID
    public var trackID: UUID
    public var timelineStartFrame: Int64
    public var durationFrames: Int64
    public var sourceIn: RationalTime
    public var enabled: Bool
    public var linkedGroupID: UUID?
    public var videoAdjustment: VideoAdjustment?
    public var colorAdjustment: ColorAdjustment?
    public var audioGain: Double?
    public var audioNormalizationGainDB: Double?
    public var integratedLoudnessLUFS: Double?
    public var normalizationTargetLUFS: Double?
    public var videoFadeInFrames: Int64?
    public var videoFadeOutFrames: Int64?
    public var audioFadeInFrames: Int64?
    public var audioFadeOutFrames: Int64?

    public init(
        id: UUID = UUID(), assetID: UUID, trackID: UUID,
        timelineStartFrame: Int64, durationFrames: Int64,
        sourceIn: RationalTime = .zero, enabled: Bool = true, linkedGroupID: UUID? = nil,
        videoAdjustment: VideoAdjustment? = nil, colorAdjustment: ColorAdjustment? = nil,
        audioGain: Double? = nil,
        audioNormalizationGainDB: Double? = nil, integratedLoudnessLUFS: Double? = nil,
        normalizationTargetLUFS: Double? = nil,
        videoFadeInFrames: Int64? = nil, videoFadeOutFrames: Int64? = nil,
        audioFadeInFrames: Int64? = nil, audioFadeOutFrames: Int64? = nil
    ) {
        self.id = id
        self.assetID = assetID
        self.trackID = trackID
        self.timelineStartFrame = timelineStartFrame
        self.durationFrames = durationFrames
        self.sourceIn = sourceIn
        self.enabled = enabled
        self.linkedGroupID = linkedGroupID
        self.videoAdjustment = videoAdjustment
        self.colorAdjustment = colorAdjustment
        self.audioGain = audioGain
        self.audioNormalizationGainDB = audioNormalizationGainDB
        self.integratedLoudnessLUFS = integratedLoudnessLUFS
        self.normalizationTargetLUFS = normalizationTargetLUFS
        self.videoFadeInFrames = videoFadeInFrames
        self.videoFadeOutFrames = videoFadeOutFrames
        self.audioFadeInFrames = audioFadeInFrames
        self.audioFadeOutFrames = audioFadeOutFrames
    }

    public var timelineEndFrame: Int64 { timelineStartFrame + durationFrames }
}

public struct VideoAdjustment: Codable, Hashable, Sendable {
    public var scale: Double
    public var offsetX: Double
    public var offsetY: Double
    public var opacity: Double
    public var cropLeft: Double
    public var cropTop: Double
    public var cropRight: Double
    public var cropBottom: Double

    public init(
        scale: Double = 1,
        offsetX: Double = 0,
        offsetY: Double = 0,
        opacity: Double = 1,
        cropLeft: Double = 0,
        cropTop: Double = 0,
        cropRight: Double = 0,
        cropBottom: Double = 0
    ) {
        self.scale = scale
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.opacity = opacity
        self.cropLeft = cropLeft
        self.cropTop = cropTop
        self.cropRight = cropRight
        self.cropBottom = cropBottom
    }
}

public struct ColorAdjustment: Codable, Hashable, Sendable {
    public var exposureEV: Double
    public var contrast: Double
    public var saturation: Double
    /// Kelvin offset from the compositor's neutral 6500 K white point.
    public var temperature: Double
    /// Core Image tint-axis offset from neutral.
    public var tint: Double
    /// Highlight recovery strength, where 0 is the identity setting.
    public var highlightRecovery: Double
    /// Shadow lift strength, where 0 is the identity setting.
    public var shadowLift: Double
    /// Two-axis chroma bias and luminance shift for a primary tonal range.
    public var liftWheel: ColorWheelAdjustment
    public var gammaWheel: ColorWheelAdjustment
    public var gainWheel: ColorWheelAdjustment
    public var offsetWheel: ColorWheelAdjustment
    /// Optional per-channel tone curves. Empty arrays represent an identity curve.
    public var curves: ColorCurveSet

    public init(
        exposureEV: Double = 0,
        contrast: Double = 1,
        saturation: Double = 1,
        temperature: Double = 0,
        tint: Double = 0,
        highlightRecovery: Double = 0,
        shadowLift: Double = 0,
        liftWheel: ColorWheelAdjustment = .neutral,
        gammaWheel: ColorWheelAdjustment = .neutral,
        gainWheel: ColorWheelAdjustment = .neutral,
        offsetWheel: ColorWheelAdjustment = .neutral,
        curves: ColorCurveSet = .identity
    ) {
        self.exposureEV = exposureEV
        self.contrast = contrast
        self.saturation = saturation
        self.temperature = temperature
        self.tint = tint
        self.highlightRecovery = highlightRecovery
        self.shadowLift = shadowLift
        self.liftWheel = liftWheel
        self.gammaWheel = gammaWheel
        self.gainWheel = gainWheel
        self.offsetWheel = offsetWheel
        self.curves = curves
    }

    private enum CodingKeys: String, CodingKey {
        case exposureEV, contrast, saturation, temperature, tint, highlightRecovery, shadowLift
        case liftWheel, gammaWheel, gainWheel, offsetWheel, curves
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        exposureEV = try container.decodeIfPresent(Double.self, forKey: .exposureEV) ?? 0
        contrast = try container.decodeIfPresent(Double.self, forKey: .contrast) ?? 1
        saturation = try container.decodeIfPresent(Double.self, forKey: .saturation) ?? 1
        temperature = try container.decodeIfPresent(Double.self, forKey: .temperature) ?? 0
        tint = try container.decodeIfPresent(Double.self, forKey: .tint) ?? 0
        highlightRecovery = try container.decodeIfPresent(Double.self, forKey: .highlightRecovery) ?? 0
        shadowLift = try container.decodeIfPresent(Double.self, forKey: .shadowLift) ?? 0
        liftWheel = try container.decodeIfPresent(ColorWheelAdjustment.self, forKey: .liftWheel) ?? .neutral
        gammaWheel = try container.decodeIfPresent(ColorWheelAdjustment.self, forKey: .gammaWheel) ?? .neutral
        gainWheel = try container.decodeIfPresent(ColorWheelAdjustment.self, forKey: .gainWheel) ?? .neutral
        offsetWheel = try container.decodeIfPresent(ColorWheelAdjustment.self, forKey: .offsetWheel) ?? .neutral
        curves = try container.decodeIfPresent(ColorCurveSet.self, forKey: .curves) ?? .identity
    }
}

/// The interactive color-picker position and luminance amount for one primary wheel.
/// Values are normalized so the same control surface works across sequence formats.
public struct ColorWheelAdjustment: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var luminance: Double

    public init(x: Double = 0, y: Double = 0, luminance: Double = 0) {
        self.x = x
        self.y = y
        self.luminance = luminance
    }

    public static let neutral = ColorWheelAdjustment()
}

public struct ColorCurvePoint: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct ColorCurveSet: Codable, Hashable, Sendable {
    public var master: [ColorCurvePoint]
    public var red: [ColorCurvePoint]
    public var green: [ColorCurvePoint]
    public var blue: [ColorCurvePoint]

    public init(
        master: [ColorCurvePoint] = [],
        red: [ColorCurvePoint] = [],
        green: [ColorCurvePoint] = [],
        blue: [ColorCurvePoint] = []
    ) {
        self.master = master
        self.red = red
        self.green = green
        self.blue = blue
    }

    public static let identity = ColorCurveSet()

    public func points(for channel: ColorCurveChannel) -> [ColorCurvePoint] {
        switch channel {
        case .master: master
        case .red: red
        case .green: green
        case .blue: blue
        }
    }

    public mutating func set(_ points: [ColorCurvePoint], for channel: ColorCurveChannel) {
        switch channel {
        case .master: master = points
        case .red: red = points
        case .green: green = points
        case .blue: blue = points
        }
    }
}

public enum ColorCurveChannel: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case master, red, green, blue
    public var id: String { rawValue }
    public var title: String { rawValue.capitalized }
}

public enum ColorWheelKind: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case lift, gamma, gain, offset
    public var id: String { rawValue }
    public var title: String { rawValue.capitalized }
}

public struct Caption: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var trackID: UUID
    public var startFrame: Int64
    public var endFrame: Int64
    public var text: String
    public var isImportant: Bool
    public var transcriptionConfidence: Double?
    public var minimumTranscriptionConfidence: Double?

    public init(
        id: UUID = UUID(),
        trackID: UUID,
        startFrame: Int64,
        endFrame: Int64,
        text: String,
        isImportant: Bool = false,
        transcriptionConfidence: Double? = nil,
        minimumTranscriptionConfidence: Double? = nil
    ) {
        self.id = id
        self.trackID = trackID
        self.startFrame = startFrame
        self.endFrame = endFrame
        self.text = text
        self.isImportant = isImportant
        self.transcriptionConfidence = transcriptionConfidence
        self.minimumTranscriptionConfidence = minimumTranscriptionConfidence
    }

    private enum CodingKeys: String, CodingKey {
        case id, trackID, startFrame, endFrame, text, isImportant, transcriptionConfidence, minimumTranscriptionConfidence
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        trackID = try container.decode(UUID.self, forKey: .trackID)
        startFrame = try container.decode(Int64.self, forKey: .startFrame)
        endFrame = try container.decode(Int64.self, forKey: .endFrame)
        text = try container.decode(String.self, forKey: .text)
        isImportant = try container.decodeIfPresent(Bool.self, forKey: .isImportant) ?? false
        transcriptionConfidence = try container.decodeIfPresent(Double.self, forKey: .transcriptionConfidence)
        minimumTranscriptionConfidence = try container.decodeIfPresent(Double.self, forKey: .minimumTranscriptionConfidence)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(trackID, forKey: .trackID)
        try container.encode(startFrame, forKey: .startFrame)
        try container.encode(endFrame, forKey: .endFrame)
        try container.encode(text, forKey: .text)
        try container.encode(isImportant, forKey: .isImportant)
        try container.encodeIfPresent(transcriptionConfidence, forKey: .transcriptionConfidence)
        try container.encodeIfPresent(minimumTranscriptionConfidence, forKey: .minimumTranscriptionConfidence)
    }
}

public struct TitleOverlay: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var trackID: UUID
    public var startFrame: Int64
    public var endFrame: Int64
    public var text: String
    public var fontName: String
    public var fontScale: Double
    public var foreground: RGBAColor
    public var background: RGBAColor
    public var horizontalMarginFraction: Double
    public var verticalPositionFraction: Double

    public init(
        id: UUID = UUID(), trackID: UUID, startFrame: Int64, endFrame: Int64,
        text: String = "Your Title", fontName: String = "Helvetica Neue",
        fontScale: Double = 0.045, foreground: RGBAColor = .white,
        background: RGBAColor = RGBAColor(red: 0, green: 0, blue: 0, alpha: 0.35),
        horizontalMarginFraction: Double = 0.15, verticalPositionFraction: Double = 0.26
    ) {
        self.id = id
        self.trackID = trackID
        self.startFrame = startFrame
        self.endFrame = endFrame
        self.text = text
        self.fontName = fontName
        self.fontScale = fontScale
        self.foreground = foreground
        self.background = background
        self.horizontalMarginFraction = horizontalMarginFraction
        self.verticalPositionFraction = verticalPositionFraction
    }
}

public struct RGBAColor: Codable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public static let white = RGBAColor(red: 1, green: 1, blue: 1)
    public static let black = RGBAColor(red: 0, green: 0, blue: 0)
}

public struct TimelineMarker: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var frame: Int64
    public var name: String

    public init(id: UUID = UUID(), frame: Int64, name: String = "Marker") {
        self.id = id
        self.frame = frame
        self.name = name
    }
}

public struct CaptionStyle: Codable, Hashable, Sendable {
    public var fontName: String
    public var fontScale: Double
    public var foreground: RGBAColor
    public var background: RGBAColor
    public var horizontalMarginFraction: Double
    public var bottomMarginFraction: Double

    public init(
        fontName: String = "Helvetica Neue",
        fontScale: Double = 0.045,
        foreground: RGBAColor = .white,
        background: RGBAColor = RGBAColor(red: 0, green: 0, blue: 0, alpha: 0),
        horizontalMarginFraction: Double = 0.07,
        bottomMarginFraction: Double = 0.055
    ) {
        self.fontName = fontName
        self.fontScale = fontScale
        self.foreground = foreground
        self.background = background
        self.horizontalMarginFraction = horizontalMarginFraction
        self.bottomMarginFraction = bottomMarginFraction
    }
}

public struct ProjectDocument: Codable, Identifiable, Sendable {
    public static let currentSchemaVersion = 3

    public var schemaVersion: Int
    public var id: UUID
    public var name: String
    public var createdAt: Date
    public var modifiedAt: Date
    public var frameRate: FrameRate
    public var mediaAssets: [MediaAsset]
    public var tracks: [TimelineTrack]
    public var clips: [TimelineClip]
    public var captions: [Caption]
    public var captionStyle: CaptionStyle?
    public var markers: [TimelineMarker]?
    /// Optional for projects written before a dedicated master output control existed.
    public var masterAudioGainDB: Double?
    /// Nil means this project predates the one-time first-video rate check.
    public var firstVideoFrameRateCheckCompleted: Bool?

    public init(name: String = "Untitled Project", frameRate: FrameRate = .fps25) {
        let now = Date()
        self.schemaVersion = Self.currentSchemaVersion
        self.id = UUID()
        self.name = name
        self.createdAt = now
        self.modifiedAt = now
        self.frameRate = frameRate
        self.mediaAssets = []
        self.tracks = [
            TimelineTrack(name: "V1", kind: .video),
            TimelineTrack(name: "T1", kind: .titles),
            TimelineTrack(name: "A1", kind: .audio),
            TimelineTrack(name: "CC", kind: .captions)
        ]
        self.clips = []
        self.captions = []
        self.titles = []
        self.captionStyle = CaptionStyle()
        self.markers = []
        self.masterAudioGainDB = 0
        self.firstVideoFrameRateCheckCompleted = false
    }

    public var titles: [TitleOverlay]?
    public var durationFrames: Int64 {
        let clipEnd = clips.reduce(Int64(0)) { max($0, $1.timelineEndFrame) }
        let titleEnd = (titles ?? []).reduce(Int64(0)) { max($0, $1.endFrame) }
        return max(clipEnd, titleEnd)
    }
    public var videoTrack: TimelineTrack? { tracks.first(where: { $0.kind == .video }) }
    public var audioTrack: TimelineTrack? { tracks.first(where: { $0.kind == .audio }) }
    public var titleTrack: TimelineTrack? { tracks.first(where: { $0.kind == .titles }) }
    public var captionTrack: TimelineTrack? { tracks.first(where: { $0.kind == .captions }) }

    @discardableResult
    public mutating func insertTitle(startFrame: Int64, endFrame: Int64, text: String = "Your Title") -> TitleOverlay {
        let track: TimelineTrack
        if let existingTrack = titleTrack {
            track = existingTrack
        } else {
            track = TimelineTrack(name: "T1", kind: .titles)
            let insertionIndex = tracks.firstIndex(where: { $0.kind == .audio }) ?? tracks.endIndex
            tracks.insert(track, at: insertionIndex)
        }

        let title = TitleOverlay(trackID: track.id, startFrame: startFrame, endFrame: endFrame, text: text)
        var updatedTitles = titles ?? []
        updatedTitles.append(title)
        titles = updatedTitles
        return title
    }
}

public enum TimelineError: Error, Equatable, LocalizedError {
    case invalidTime
    case unknownAsset(UUID)
    case unknownTrack(UUID)
    case invalidClipDuration(UUID)
    case invalidSourceIn(UUID)
    case sourceRangeExceedsAsset(UUID)
    case negativeTimelinePosition(UUID)
    case missingMedia(UUID)
    case invalidSplitPosition
    case invalidTrim
    case invalidMove
    case clipTrackKindMismatch(UUID)
    case clipCollision(UUID)
    case invalidClipEffect(UUID)
    case invalidTransition(UUID)
    case invalidRippleDelete
    case rippleCutCrossesTransition
    case invalidCaptionStyle
    case invalidCaption(UUID)
    case invalidTitleOverlay(UUID)
    case invalidTimelineMarker(UUID)
    case invalidTranscriptSelection
    case invalidTrackAudioGain(UUID)
    case invalidTrackAudioProcessing(UUID)
    case invalidMasterAudioGain

    public var errorDescription: String? {
        switch self {
        case .invalidTime: "The selected time is invalid."
        case .unknownAsset: "A timeline clip refers to media that is no longer in the project."
        case .unknownTrack: "A timeline clip refers to a track that is no longer in the project."
        case .invalidClipDuration: "A clip must be at least one frame long."
        case .invalidSourceIn: "The clip source in-point cannot be negative."
        case .sourceRangeExceedsAsset: "The selected clip range exceeds the source media duration."
        case .negativeTimelinePosition: "A clip cannot start before frame zero."
        case .missingMedia: "The source media is missing. Relink it before editing or exporting."
        case .invalidSplitPosition: "Place the playhead inside the selected clip to split it."
        case .invalidTrim: "That trim would remove the entire clip or go outside its source media."
        case .invalidMove: "The clip cannot be moved to that time or track."
        case .clipTrackKindMismatch: "Video and audio clips must be placed on matching tracks."
        case .clipCollision: "This would overlap another clip on the same video track. Move it to another video track to create an overlay."
        case .invalidClipEffect: "A clip effect value or fade length is outside its supported range."
        case .invalidTransition: "Select a clip immediately after another video clip to add a dissolve."
        case .invalidRippleDelete: "Select a non-empty time range inside the current timeline to ripple delete."
        case .rippleCutCrossesTransition: "This transcript cut crosses a dissolve. Adjust the range so the transition remains intact."
        case .invalidCaptionStyle: "Caption styling values are outside the supported range."
        case .invalidCaption: "A caption has an invalid transcription confidence value."
        case .invalidTitleOverlay: "A title overlay has an invalid track, time range, or style."
        case .invalidTimelineMarker: "A timeline marker has an invalid frame or name."
        case .invalidTranscriptSelection: "Select transcript cues that overlap continuous visible video on the timeline."
        case .invalidTrackAudioGain: "An audio track level must be between −60 and +12 dB."
        case .invalidTrackAudioProcessing: "An audio track pan, equalizer, or compressor setting is outside its supported range."
        case .invalidMasterAudioGain: "The master output level must be between −60 and +12 dB."
        }
    }
}

private struct TranscriptAssemblyPassage {
    var range: Range<Int64>
    var captions: [Caption]
}

public enum EditEngine {
    /// Converts a drop cursor position into the clip's start while preserving the grab point.
    public static func dropStartFrame(at cursorFrame: Int64, grabOffsetFrames: Int64) -> Int64 {
        max(0, cursorFrame - max(0, grabOffsetFrames))
    }

    public static func validate(_ project: ProjectDocument) throws {
        if let gain = project.masterAudioGainDB, !gain.isFinite || !(-60...12).contains(gain) {
            throw TimelineError.invalidMasterAudioGain
        }
        for track in project.tracks where !track.audioGainDB.isFinite || !(-60...12).contains(track.audioGainDB) {
            throw TimelineError.invalidTrackAudioGain(track.id)
        }
        for track in project.tracks {
            let eq = [track.audioLowEQDB, track.audioMidEQDB, track.audioHighEQDB]
            guard track.audioPan.isFinite, (-1...1).contains(track.audioPan),
                  eq.allSatisfy({ $0.isFinite && (-12...12).contains($0) }),
                  track.audioCompressorThresholdDB.isFinite, (-60...0).contains(track.audioCompressorThresholdDB),
                  track.audioCompressorRatio.isFinite, (1...12).contains(track.audioCompressorRatio) else {
                throw TimelineError.invalidTrackAudioProcessing(track.id)
            }
        }
        for caption in project.captions {
            let confidenceValues = [caption.transcriptionConfidence, caption.minimumTranscriptionConfidence].compactMap { $0 }
            if !confidenceValues.allSatisfy({ $0.isFinite && (0...1).contains($0) }) {
                throw TimelineError.invalidCaption(caption.id)
            }
        }
        if let style = project.captionStyle {
            let values = [style.fontScale, style.horizontalMarginFraction, style.bottomMarginFraction,
                          style.foreground.red, style.foreground.green, style.foreground.blue, style.foreground.alpha,
                          style.background.red, style.background.green, style.background.blue, style.background.alpha]
            guard values.allSatisfy(\.isFinite), (0.02...0.12).contains(style.fontScale),
                  (0...0.35).contains(style.horizontalMarginFraction),
                  (0...0.4).contains(style.bottomMarginFraction),
                  [style.foreground.red, style.foreground.green, style.foreground.blue, style.foreground.alpha,
                   style.background.red, style.background.green, style.background.blue, style.background.alpha]
                    .allSatisfy({ (0...1).contains($0) }) else {
                throw TimelineError.invalidCaptionStyle
            }
        }
        let assets = Set(project.mediaAssets.map(\.id))
        let tracks = Set(project.tracks.map(\.id))
        for clip in project.clips {
            guard assets.contains(clip.assetID) else { throw TimelineError.unknownAsset(clip.assetID) }
            guard tracks.contains(clip.trackID) else { throw TimelineError.unknownTrack(clip.trackID) }
            guard let track = project.tracks.first(where: { $0.id == clip.trackID }),
                  track.kind == .video || track.kind == .audio else {
                throw TimelineError.clipTrackKindMismatch(clip.id)
            }
            guard clip.durationFrames > 0 else { throw TimelineError.invalidClipDuration(clip.id) }
            guard clip.sourceIn.seconds >= 0 else { throw TimelineError.invalidSourceIn(clip.id) }
            guard clip.timelineStartFrame >= 0 else { throw TimelineError.negativeTimelinePosition(clip.id) }
            guard let asset = project.mediaAssets.first(where: { $0.id == clip.assetID }) else {
                throw TimelineError.unknownAsset(clip.assetID)
            }
            let sourceEnd = clip.sourceIn.adding(project.frameRate.time(forFrame: clip.durationFrames))
            guard CMTimeCompare(sourceEnd.cmTime, asset.duration.cmTime) <= 0 else {
                throw TimelineError.sourceRangeExceedsAsset(clip.id)
            }
            try validateEffects(of: clip)
        }
        for title in project.titles ?? [] {
            guard let track = project.tracks.first(where: { $0.id == title.trackID }),
                  track.kind == .titles,
                  title.startFrame >= 0,
                  title.endFrame > title.startFrame,
                  !title.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw TimelineError.invalidTitleOverlay(title.id)
            }
            let colors = [title.foreground.red, title.foreground.green, title.foreground.blue, title.foreground.alpha,
                          title.background.red, title.background.green, title.background.blue, title.background.alpha]
            guard title.fontScale.isFinite, (0.025...0.2).contains(title.fontScale),
                  title.horizontalMarginFraction.isFinite, (0...0.35).contains(title.horizontalMarginFraction),
                  title.verticalPositionFraction.isFinite, (0.1...0.9).contains(title.verticalPositionFraction),
                  colors.allSatisfy({ $0.isFinite && (0...1).contains($0) }) else {
                throw TimelineError.invalidTitleOverlay(title.id)
            }
        }
        let markers = project.markers ?? []
        guard Set(markers.map(\.id)).count == markers.count else {
            throw TimelineError.invalidTimelineMarker(markers[0].id)
        }
        for marker in markers {
            guard marker.frame >= 0, marker.frame <= project.durationFrames,
                  !marker.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  marker.name.count <= 100 else {
                throw TimelineError.invalidTimelineMarker(marker.id)
            }
        }
    }

    private static func validateEffects(of clip: TimelineClip) throws {
        if let adjustment = clip.videoAdjustment {
            let values = [adjustment.scale, adjustment.offsetX, adjustment.offsetY, adjustment.opacity,
                          adjustment.cropLeft, adjustment.cropTop, adjustment.cropRight, adjustment.cropBottom]
            guard values.allSatisfy(\.isFinite), (0.1...10).contains(adjustment.scale),
                  (-2...2).contains(adjustment.offsetX), (-2...2).contains(adjustment.offsetY),
                  (0...1).contains(adjustment.opacity),
                  (0...1).contains(adjustment.cropLeft), (0...1).contains(adjustment.cropRight),
                  (0...1).contains(adjustment.cropTop), (0...1).contains(adjustment.cropBottom),
                  adjustment.cropLeft + adjustment.cropRight < 1,
                  adjustment.cropTop + adjustment.cropBottom < 1 else {
                throw TimelineError.invalidClipEffect(clip.id)
            }
        }
        if let adjustment = clip.colorAdjustment {
            let wheels = [adjustment.liftWheel, adjustment.gammaWheel, adjustment.gainWheel, adjustment.offsetWheel]
            let curveChannels = ColorCurveChannel.allCases.map { adjustment.curves.points(for: $0) }
            let validWheelValues = wheels.flatMap { [$0.x, $0.y, $0.luminance] }
            let validCurves = curveChannels.allSatisfy { points in
                guard points.isEmpty || (2...12).contains(points.count) else { return false }
                guard points.allSatisfy({ $0.x.isFinite && $0.y.isFinite && (0...1).contains($0.x) && (0...1).contains($0.y) }) else { return false }
                return zip(points, points.dropFirst()).allSatisfy { pair in pair.0.x < pair.1.x }
            }
            guard adjustment.exposureEV.isFinite, (-2...2).contains(adjustment.exposureEV),
                  adjustment.contrast.isFinite, (0.5...1.5).contains(adjustment.contrast),
                  adjustment.saturation.isFinite, (0...2).contains(adjustment.saturation),
                  adjustment.temperature.isFinite, (-2_500...2_500).contains(adjustment.temperature),
                  adjustment.tint.isFinite, (-100...100).contains(adjustment.tint),
                  adjustment.highlightRecovery.isFinite, (0...1).contains(adjustment.highlightRecovery),
                  adjustment.shadowLift.isFinite, (0...1).contains(adjustment.shadowLift),
                  validWheelValues.allSatisfy({ $0.isFinite && (-1...1).contains($0) }),
                  validCurves else {
                throw TimelineError.invalidClipEffect(clip.id)
            }
        }
        if let gain = clip.audioGain, !gain.isFinite || !(0...4).contains(gain) {
            throw TimelineError.invalidClipEffect(clip.id)
        }
        if let gain = clip.audioNormalizationGainDB, !gain.isFinite || !(-60...24).contains(gain) {
            throw TimelineError.invalidClipEffect(clip.id)
        }
        if let loudness = clip.integratedLoudnessLUFS, !loudness.isFinite || !(-120...0).contains(loudness) {
            throw TimelineError.invalidClipEffect(clip.id)
        }
        if let target = clip.normalizationTargetLUFS, !target.isFinite || !(-36 ... -5).contains(target) {
            throw TimelineError.invalidClipEffect(clip.id)
        }
        for fade in [clip.videoFadeInFrames, clip.videoFadeOutFrames, clip.audioFadeInFrames, clip.audioFadeOutFrames].compactMap({ $0 }) {
            guard fade >= 0, fade <= clip.durationFrames else { throw TimelineError.invalidClipEffect(clip.id) }
        }
    }

    public static func split(_ clip: TimelineClip, at frame: Int64, frameRate: FrameRate) throws -> (TimelineClip, TimelineClip) {
        guard frame > clip.timelineStartFrame && frame < clip.timelineEndFrame else {
            throw TimelineError.invalidSplitPosition
        }
        let leftDuration = frame - clip.timelineStartFrame
        var left = clip
        left.durationFrames = leftDuration
        var right = clip
        right.id = UUID()
        right.timelineStartFrame = frame
        right.durationFrames = clip.durationFrames - leftDuration
        right.sourceIn = clip.sourceIn.adding(frameRate.time(forFrame: leftDuration))
        return (left, right)
    }

    public static func move(
        _ clip: TimelineClip,
        to proposedStartFrame: Int64,
        on targetTrackID: UUID,
        in project: ProjectDocument,
        snapToleranceFrames: Int64 = 0,
        snapping: Bool = true,
        playheadFrame: Int64? = nil
    ) throws -> TimelineClip {
        guard proposedStartFrame >= 0,
              let targetTrack = project.tracks.first(where: { $0.id == targetTrackID }),
              let sourceTrack = project.tracks.first(where: { $0.id == clip.trackID }),
              targetTrack.kind == sourceTrack.kind else {
            throw TimelineError.invalidMove
        }

        var startFrame = proposedStartFrame
        if snapping, snapToleranceFrames > 0 {
            let otherClips = project.clips.filter { $0.id != clip.id && $0.trackID == targetTrackID }
            let anchors = [Int64(0)] + (playheadFrame.map { [$0] } ?? [])
                + otherClips.flatMap { [$0.timelineStartFrame, $0.timelineEndFrame] }
            // Snap either edge of the moving clip to timeline landmarks. On a video lane,
            // ignore snap positions that would create a collision so a nearby valid edge
            // can still win.
            let snapPoints = Set(anchors.flatMap { [$0, $0 - clip.durationFrames] })
                .filter { candidate in
                    guard candidate >= 0 else { return false }
                    guard targetTrack.kind == .video else { return true }
                    return !otherClips.contains { other in
                        candidate < other.timelineEndFrame
                            && other.timelineStartFrame < candidate + clip.durationFrames
                    }
                }
            if let nearest = snapPoints.min(by: { abs($0 - proposedStartFrame) < abs($1 - proposedStartFrame) }),
               abs(nearest - proposedStartFrame) <= snapToleranceFrames {
                startFrame = nearest
            }
        }

        var moved = clip
        moved.trackID = targetTrackID
        moved.timelineStartFrame = startFrame
        if targetTrack.kind == .video {
            let collides = project.clips.contains { other in
                guard other.id != clip.id, other.trackID == targetTrackID else { return false }
                return startFrame < other.timelineEndFrame && other.timelineStartFrame < startFrame + clip.durationFrames
            }
            guard !collides else { throw TimelineError.clipCollision(clip.id) }
        }
        return moved
    }

    public static func trimStart(_ clip: TimelineClip, to newStartFrame: Int64, frameRate: FrameRate) throws -> TimelineClip {
        let removedFrames = newStartFrame - clip.timelineStartFrame
        let remainingFrames = clip.durationFrames - removedFrames
        guard newStartFrame >= 0, remainingFrames > 0 else { throw TimelineError.invalidTrim }
        var trimmed = clip
        trimmed.timelineStartFrame = newStartFrame
        trimmed.durationFrames = remainingFrames
        trimmed.sourceIn = clip.sourceIn.adding(frameRate.time(forFrame: removedFrames))
        guard trimmed.sourceIn.seconds >= 0 else { throw TimelineError.invalidTrim }
        return trimmed
    }

    public static func trimEnd(_ clip: TimelineClip, to newEndFrame: Int64) throws -> TimelineClip {
        let duration = newEndFrame - clip.timelineStartFrame
        guard duration > 0 else { throw TimelineError.invalidTrim }
        var trimmed = clip
        trimmed.durationFrames = duration
        return trimmed
    }

    /// Builds a gapless, separately identified project from selected caption intervals.
    /// Original media stays referenced in place and each selected source range is copied
    /// non-destructively into the new document.
    public static func assembleTranscriptSelection(
        _ project: ProjectDocument,
        captionIDs: Set<UUID>
    ) throws -> ProjectDocument {
        let chronologicalIDs = project.captions
            .filter { captionIDs.contains($0.id) }
            .sorted {
                if $0.startFrame != $1.startFrame { return $0.startFrame < $1.startFrame }
                return $0.endFrame < $1.endFrame
            }
            .map(\.id)
        return try assembleTranscriptSelection(project, orderedCaptionIDs: chronologicalIDs)
    }

    /// Returns selected caption groups that touch or overlap in source time. A passage is
    /// the smallest safe unit for rearranging transcript-led assembly without duplicating
    /// overlapping source frames.
    public static func transcriptAssemblyPassageIDs(
        in project: ProjectDocument,
        captionIDs: Set<UUID>
    ) throws -> [[UUID]] {
        try selectedTranscriptPassages(in: project, captionIDs: captionIDs).map { passage in
            passage.captions.map(\.id)
        }
    }

    /// Builds a gapless, separately identified project in the requested passage order.
    /// IDs within any touching/overlapping passage must remain in source order.
    public static func assembleTranscriptSelection(
        _ project: ProjectDocument,
        orderedCaptionIDs: [UUID]
    ) throws -> ProjectDocument {
        let captionIDs = Set(orderedCaptionIDs)
        guard captionIDs.count == orderedCaptionIDs.count else {
            throw TimelineError.invalidTranscriptSelection
        }
        let sourcePassages = try selectedTranscriptPassages(in: project, captionIDs: captionIDs)
        let passageIndexByCaptionID = Dictionary(uniqueKeysWithValues: sourcePassages.enumerated().flatMap { pair in
            pair.element.captions.map { ($0.id, pair.offset) }
        })
        var orderedPassageIndices: [Int] = []
        var seenPassages = Set<Int>()
        for captionID in orderedCaptionIDs {
            guard let passageIndex = passageIndexByCaptionID[captionID] else {
                throw TimelineError.invalidTranscriptSelection
            }
            if orderedPassageIndices.last != passageIndex {
                guard seenPassages.insert(passageIndex).inserted else {
                    throw TimelineError.invalidTranscriptSelection
                }
                orderedPassageIndices.append(passageIndex)
            }
        }
        guard orderedPassageIndices.count == sourcePassages.count else {
            throw TimelineError.invalidTranscriptSelection
        }
        for (index, passage) in sourcePassages.enumerated() {
            let requestedIDs = orderedCaptionIDs.filter { passageIndexByCaptionID[$0] == index }
            guard requestedIDs == passage.captions.map(\.id) else {
                throw TimelineError.invalidTranscriptSelection
            }
        }
        let passages = orderedPassageIndices.map { sourcePassages[$0] }

        return try assembleTranscriptPassages(project, passages: passages)
    }

    /// Builds a gapless edit from explicitly grouped editorial passages. Captions
    /// inside one group may be separated by short uncaptioned gaps; the complete
    /// source range between the first and last cue is retained so words between
    /// cues are not silently removed from the interview audio.
    public static func assembleTranscriptSelection(
        _ project: ProjectDocument,
        orderedCaptionPassages: [[UUID]]
    ) throws -> ProjectDocument {
        try validate(project)
        guard let captionTrackID = project.captionTrack?.id,
              !orderedCaptionPassages.isEmpty,
              orderedCaptionPassages.allSatisfy({ !$0.isEmpty }) else {
            throw TimelineError.invalidTranscriptSelection
        }

        let captionsByID = Dictionary(uniqueKeysWithValues: project.captions.map { ($0.id, $0) })
        let flattenedIDs = orderedCaptionPassages.flatMap { $0 }
        guard Set(flattenedIDs).count == flattenedIDs.count else {
            throw TimelineError.invalidTranscriptSelection
        }

        var passages = [TranscriptAssemblyPassage]()
        for captionIDs in orderedCaptionPassages {
            let captions = captionIDs.compactMap { captionsByID[$0] }
            guard captions.count == captionIDs.count,
                  captions.allSatisfy({
                      $0.trackID == captionTrackID
                          && $0.startFrame >= 0
                          && $0.endFrame > $0.startFrame
                          && $0.endFrame <= project.durationFrames
                          && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                  }) else {
                throw TimelineError.invalidTranscriptSelection
            }
            let chronological = captions.sorted {
                if $0.startFrame != $1.startFrame { return $0.startFrame < $1.startFrame }
                return $0.endFrame < $1.endFrame
            }
            guard chronological.map(\.id) == captionIDs,
                  let first = chronological.first,
                  let last = chronological.last else {
                throw TimelineError.invalidTranscriptSelection
            }

            let range = first.startFrame..<last.endFrame
            let overlappingCaptions = project.captions
                .filter {
                    $0.trackID == captionTrackID
                        && $0.startFrame < range.upperBound
                        && $0.endFrame > range.lowerBound
                }
            guard overlappingCaptions.allSatisfy({
                $0.startFrame >= range.lowerBound && $0.endFrame <= range.upperBound
            }) else {
                throw TimelineError.invalidTranscriptSelection
            }
            let passageCaptions = overlappingCaptions
                .sorted {
                    if $0.startFrame != $1.startFrame { return $0.startFrame < $1.startFrame }
                    return $0.endFrame < $1.endFrame
                }
            guard Set(captionIDs).isSubset(of: Set(passageCaptions.map(\.id))) else {
                throw TimelineError.invalidTranscriptSelection
            }
            passages.append(TranscriptAssemblyPassage(range: range, captions: passageCaptions))
        }

        let sourceOrderedRanges = passages.map(\.range).sorted { $0.lowerBound < $1.lowerBound }
        guard zip(sourceOrderedRanges, sourceOrderedRanges.dropFirst()).allSatisfy({ $0.0.upperBound <= $0.1.lowerBound }) else {
            throw TimelineError.invalidTranscriptSelection
        }
        let visibleVideoTrackIDs = Set(project.tracks
            .filter { $0.kind == .video && !$0.isHidden }
            .map(\.id))
        guard passages.allSatisfy({ hasVisibleVideoCoverage(in: $0.range, project: project, trackIDs: visibleVideoTrackIDs) }) else {
            throw TimelineError.invalidTranscriptSelection
        }

        return try assembleTranscriptPassages(project, passages: passages)
    }

    private static func assembleTranscriptPassages(
        _ project: ProjectDocument,
        passages: [TranscriptAssemblyPassage]
    ) throws -> ProjectDocument {

        var assembled = project
        assembled.id = UUID()
        assembled.name = "\(project.name) Transcript Assembly"
        assembled.createdAt = Date()
        assembled.modifiedAt = assembled.createdAt
        assembled.clips = []
        assembled.captions = []
        assembled.titles = []
        assembled.markers = []

        let trackOrder = Dictionary(uniqueKeysWithValues: project.tracks.enumerated().map { ($1.id, $0) })
        let orderedClips = project.clips.sorted {
            if $0.timelineStartFrame != $1.timelineStartFrame {
                return $0.timelineStartFrame < $1.timelineStartFrame
            }
            return (trackOrder[$0.trackID] ?? .max) < (trackOrder[$1.trackID] ?? .max)
        }
        var destinationStart: Int64 = 0

        for passage in passages {
            let range = passage.range
            var linkedIDs: [UUID: UUID] = [:]
            for clip in orderedClips {
                let intersectionStart = max(clip.timelineStartFrame, range.lowerBound)
                let intersectionEnd = min(clip.timelineEndFrame, range.upperBound)
                guard intersectionEnd > intersectionStart else { continue }

                let trimmedFromStart = intersectionStart - clip.timelineStartFrame
                let trimmedFromEnd = clip.timelineEndFrame - intersectionEnd
                var copy = clip
                copy.id = UUID()
                copy.timelineStartFrame = destinationStart + intersectionStart - range.lowerBound
                copy.durationFrames = intersectionEnd - intersectionStart
                copy.sourceIn = clip.sourceIn.adding(project.frameRate.time(forFrame: trimmedFromStart))
                copy.linkedGroupID = clip.linkedGroupID.map { sourceID in
                    if let existing = linkedIDs[sourceID] { return existing }
                    let created = UUID()
                    linkedIDs[sourceID] = created
                    return created
                }
                if trimmedFromStart > 0 {
                    copy.videoFadeInFrames = remainingFadeIn(
                        clip.videoFadeInFrames,
                        trimmedFrames: trimmedFromStart,
                        durationFrames: copy.durationFrames
                    )
                    copy.audioFadeInFrames = remainingFadeIn(
                        clip.audioFadeInFrames,
                        trimmedFrames: trimmedFromStart,
                        durationFrames: copy.durationFrames
                    )
                }
                if trimmedFromEnd > 0 {
                    copy.videoFadeOutFrames = remainingFadeIn(
                        clip.videoFadeOutFrames,
                        trimmedFrames: trimmedFromEnd,
                        durationFrames: copy.durationFrames
                    )
                    copy.audioFadeOutFrames = remainingFadeIn(
                        clip.audioFadeOutFrames,
                        trimmedFrames: trimmedFromEnd,
                        durationFrames: copy.durationFrames
                    )
                }
                assembled.clips.append(copy)
            }

            for caption in passage.captions {
                assembled.captions.append(Caption(
                    trackID: caption.trackID,
                    startFrame: destinationStart + caption.startFrame - range.lowerBound,
                    endFrame: destinationStart + caption.endFrame - range.lowerBound,
                    text: caption.text,
                    isImportant: caption.isImportant,
                    transcriptionConfidence: caption.transcriptionConfidence,
                    minimumTranscriptionConfidence: caption.minimumTranscriptionConfidence
                ))
            }

            for title in project.titles ?? [] {
                let titleStart = max(title.startFrame, range.lowerBound)
                let titleEnd = min(title.endFrame, range.upperBound)
                guard titleEnd > titleStart else { continue }
                var copy = title
                copy.id = UUID()
                copy.startFrame = destinationStart + titleStart - range.lowerBound
                copy.endFrame = destinationStart + titleEnd - range.lowerBound
                assembled.titles?.append(copy)
            }
            for marker in project.markers ?? [] where marker.frame >= range.lowerBound && marker.frame < range.upperBound {
                var copy = marker
                copy.id = UUID()
                copy.frame = destinationStart + marker.frame - range.lowerBound
                assembled.markers?.append(copy)
            }
            destinationStart += range.upperBound - range.lowerBound
        }

        assembled.clips.sort {
            if $0.timelineStartFrame != $1.timelineStartFrame {
                return $0.timelineStartFrame < $1.timelineStartFrame
            }
            return (trackOrder[$0.trackID] ?? .max) < (trackOrder[$1.trackID] ?? .max)
        }
        assembled.captions.sort {
            if $0.startFrame != $1.startFrame { return $0.startFrame < $1.startFrame }
            return $0.endFrame < $1.endFrame
        }
        try validate(assembled)
        return assembled
    }

    private static func selectedTranscriptPassages(
        in project: ProjectDocument,
        captionIDs: Set<UUID>
    ) throws -> [TranscriptAssemblyPassage] {
        try validate(project)
        guard !captionIDs.isEmpty, let captionTrackID = project.captionTrack?.id else {
            throw TimelineError.invalidTranscriptSelection
        }
        let selectedCaptions = project.captions
            .filter { captionIDs.contains($0.id) }
            .sorted {
                if $0.startFrame != $1.startFrame { return $0.startFrame < $1.startFrame }
                return $0.endFrame < $1.endFrame
            }
        guard selectedCaptions.count == captionIDs.count,
              selectedCaptions.allSatisfy({
                  $0.trackID == captionTrackID
                      && $0.startFrame >= 0
                      && $0.endFrame > $0.startFrame
                      && $0.endFrame <= project.durationFrames
                      && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
              }) else {
            throw TimelineError.invalidTranscriptSelection
        }

        var passages: [TranscriptAssemblyPassage] = []
        for caption in selectedCaptions {
            if let lastIndex = passages.indices.last,
               caption.startFrame <= passages[lastIndex].range.upperBound {
                passages[lastIndex].range = passages[lastIndex].range.lowerBound..<max(
                    passages[lastIndex].range.upperBound,
                    caption.endFrame
                )
                passages[lastIndex].captions.append(caption)
            } else {
                passages.append(TranscriptAssemblyPassage(
                    range: caption.startFrame..<caption.endFrame,
                    captions: [caption]
                ))
            }
        }

        let visibleVideoTrackIDs = Set(project.tracks
            .filter { $0.kind == .video && !$0.isHidden }
            .map(\.id))
        guard passages.allSatisfy({ hasVisibleVideoCoverage(in: $0.range, project: project, trackIDs: visibleVideoTrackIDs) }) else {
            throw TimelineError.invalidTranscriptSelection
        }
        return passages
    }

    private static func hasVisibleVideoCoverage(
        in range: Range<Int64>,
        project: ProjectDocument,
        trackIDs: Set<UUID>
    ) -> Bool {
        let intervals = project.clips.compactMap { clip -> Range<Int64>? in
            guard clip.enabled,
                  trackIDs.contains(clip.trackID),
                  clip.videoAdjustment?.opacity != 0 else { return nil }
            let lower = max(clip.timelineStartFrame, range.lowerBound)
            let upper = min(clip.timelineEndFrame, range.upperBound)
            return upper > lower ? lower..<upper : nil
        }.sorted { $0.lowerBound < $1.lowerBound }

        var coveredUntil = range.lowerBound
        for interval in intervals {
            if interval.lowerBound > coveredUntil { return false }
            coveredUntil = max(coveredUntil, interval.upperBound)
            if coveredUntil >= range.upperBound { return true }
        }
        return false
    }

    private static func remainingFadeIn(_ fadeFrames: Int64?, trimmedFrames: Int64, durationFrames: Int64) -> Int64? {
        guard let fadeFrames else { return nil }
        let remaining = min(durationFrames, fadeFrames - trimmedFrames)
        return remaining > 0 ? remaining : nil
    }

    /// Removes a timeline interval across all tracks, preserves source ranges, and remaps later captions and titles.
    public static func rippleDelete(_ project: ProjectDocument, from startFrame: Int64, to endFrame: Int64) throws -> ProjectDocument {
        try validateRippleDelete(project, from: startFrame, to: endFrame)
        let removedFrames = endFrame - startFrame

        struct ClipGroup {
            var linkedGroupID: UUID?
            var clips: [TimelineClip]
        }
        var groupsByKey: [String: ClipGroup] = [:]
        for clip in project.clips {
            let key = clip.linkedGroupID.map { "linked-\($0.uuidString)" } ?? "clip-\(clip.id.uuidString)"
            groupsByKey[key, default: ClipGroup(linkedGroupID: clip.linkedGroupID, clips: [])].clips.append(clip)
        }

        var updated = project
        updated.clips = []
        let trackOrder = Dictionary(uniqueKeysWithValues: project.tracks.enumerated().map { ($1.id, $0) })
        let groups = groupsByKey.values.sorted { lhs, rhs in
            guard let left = lhs.clips.first, let right = rhs.clips.first else { return lhs.clips.count < rhs.clips.count }
            if left.timelineStartFrame != right.timelineStartFrame { return left.timelineStartFrame < right.timelineStartFrame }
            return (trackOrder[left.trackID] ?? .max) < (trackOrder[right.trackID] ?? .max)
        }
        for group in groups {
            let transformed = group.clips.map {
                rippleParts(for: $0, removing: startFrame..<endFrame, by: removedFrames, frameRate: project.frameRate)
            }
            let createsTwoSidedSplit = transformed.contains(where: { $0.count == 2 })
            let rightLinkedGroupID = createsTwoSidedSplit && group.linkedGroupID != nil ? UUID() : nil
            for parts in transformed {
                for (index, var part) in parts.enumerated() {
                    if group.linkedGroupID != nil {
                        part.linkedGroupID = index == 0 ? group.linkedGroupID : rightLinkedGroupID
                    }
                    updated.clips.append(part)
                }
            }
        }
        updated.clips.sort {
            if $0.timelineStartFrame != $1.timelineStartFrame { return $0.timelineStartFrame < $1.timelineStartFrame }
            return (trackOrder[$0.trackID] ?? .max) < (trackOrder[$1.trackID] ?? .max)
        }

        updated.captions = project.captions.compactMap { caption in
            if caption.endFrame <= startFrame { return caption }
            if caption.startFrame >= endFrame {
                var shifted = caption
                shifted.startFrame -= removedFrames
                shifted.endFrame -= removedFrames
                return shifted
            }
            let overlapStart = max(caption.startFrame, startFrame)
            let overlapEnd = min(caption.endFrame, endFrame)
            let retainedFrames = caption.endFrame - caption.startFrame - max(0, overlapEnd - overlapStart)
            // A transcript phrase mostly removed by the edit should disappear rather than
            // leave a short, misleading fragment on screen.
            guard retainedFrames * 2 >= caption.endFrame - caption.startFrame else { return nil }
            if caption.startFrame < startFrame && caption.endFrame > endFrame {
                var shortened = caption
                shortened.endFrame -= removedFrames
                return shortened.startFrame < shortened.endFrame ? shortened : nil
            }
            if caption.startFrame < startFrame {
                var left = caption
                left.endFrame = startFrame
                return left.startFrame < left.endFrame ? left : nil
            }
            if caption.endFrame > endFrame {
                var right = caption
                right.startFrame = startFrame
                right.endFrame -= removedFrames
                return right.startFrame < right.endFrame ? right : nil
            }
            return nil
        }.sorted { $0.startFrame < $1.startFrame }

        updated.titles = (project.titles ?? []).compactMap { title in
            if title.endFrame <= startFrame { return title }
            if title.startFrame >= endFrame {
                var shifted = title
                shifted.startFrame -= removedFrames
                shifted.endFrame -= removedFrames
                return shifted
            }
            if title.startFrame < startFrame && title.endFrame > endFrame {
                var shortened = title
                shortened.endFrame -= removedFrames
                return shortened
            }
            if title.startFrame < startFrame {
                var left = title
                left.endFrame = startFrame
                return left.startFrame < left.endFrame ? left : nil
            }
            if title.endFrame > endFrame {
                var right = title
                right.startFrame = startFrame
                right.endFrame -= removedFrames
                return right.startFrame < right.endFrame ? right : nil
            }
            return nil
        }
        updated.markers = (project.markers ?? []).compactMap { marker in
            if marker.frame < startFrame { return marker }
            if marker.frame >= endFrame {
                var shifted = marker
                shifted.frame -= removedFrames
                return shifted
            }
            return nil
        }
        try validate(updated)
        return updated
    }

    /// Checks a ripple edit without building a replacement project. Suitable for keeping
    /// timeline buttons responsive while reviewing many candidate ranges.
    public static func canRippleDelete(_ project: ProjectDocument, from startFrame: Int64, to endFrame: Int64) -> Bool {
        (try? validateRippleDelete(project, from: startFrame, to: endFrame)) != nil
    }

    public static func validateRippleDelete(_ project: ProjectDocument, from startFrame: Int64, to endFrame: Int64) throws {
        guard startFrame >= 0, endFrame > startFrame, endFrame <= project.durationFrames else {
            throw TimelineError.invalidRippleDelete
        }
        guard !crossesDissolve(in: project, from: startFrame, to: endFrame) else {
            throw TimelineError.rippleCutCrossesTransition
        }
        let linkedGroups = Dictionary(grouping: project.clips.compactMap { clip -> (UUID, TimelineClip)? in
            guard let groupID = clip.linkedGroupID else { return nil }
            return (groupID, clip)
        }, by: { $0.0 })
        for entries in linkedGroups.values {
            guard let first = entries.first?.1,
                  entries.allSatisfy({
                      $0.1.timelineStartFrame == first.timelineStartFrame
                          && $0.1.durationFrames == first.durationFrames
                          && $0.1.sourceIn == first.sourceIn
                  }) else {
                throw TimelineError.invalidRippleDelete
            }
        }
    }

    private static func rippleParts(
        for clip: TimelineClip,
        removing range: Range<Int64>,
        by removedFrames: Int64,
        frameRate: FrameRate
    ) -> [TimelineClip] {
        if clip.timelineEndFrame <= range.lowerBound { return [clip] }
        if clip.timelineStartFrame >= range.upperBound {
            var shifted = clip
            shifted.timelineStartFrame -= removedFrames
            return [shifted]
        }

        let startsBefore = clip.timelineStartFrame < range.lowerBound
        let endsAfter = clip.timelineEndFrame > range.upperBound
        if startsBefore && endsAfter {
            var left = clip
            left.durationFrames = range.lowerBound - clip.timelineStartFrame
            left.videoFadeOutFrames = nil
            left.audioFadeOutFrames = nil

            var right = clip
            right.id = UUID()
            right.timelineStartFrame = range.lowerBound
            right.durationFrames = clip.timelineEndFrame - range.upperBound
            right.sourceIn = clip.sourceIn.adding(frameRate.time(forFrame: range.upperBound - clip.timelineStartFrame))
            right.videoFadeInFrames = nil
            right.audioFadeInFrames = nil
            return [left, right]
        }
        if startsBefore {
            var left = clip
            left.durationFrames = range.lowerBound - clip.timelineStartFrame
            left.videoFadeOutFrames = nil
            left.audioFadeOutFrames = nil
            return [left]
        }
        if endsAfter {
            var right = clip
            let trimmedFrames = range.upperBound - clip.timelineStartFrame
            right.timelineStartFrame = range.lowerBound
            right.durationFrames = clip.timelineEndFrame - range.upperBound
            right.sourceIn = clip.sourceIn.adding(frameRate.time(forFrame: trimmedFrames))
            right.videoFadeInFrames = nil
            right.audioFadeInFrames = nil
            return [right]
        }
        return []
    }

    private static func crossesDissolve(in project: ProjectDocument, from startFrame: Int64, to endFrame: Int64) -> Bool {
        let videos = project.clips.filter { clip in
            project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video
        }
        for leftIndex in videos.indices {
            for rightIndex in videos.indices where rightIndex > leftIndex {
                let lhs = videos[leftIndex]
                let rhs = videos[rightIndex]
                let overlapStart = max(lhs.timelineStartFrame, rhs.timelineStartFrame)
                let overlapEnd = min(lhs.timelineEndFrame, rhs.timelineEndFrame)
                guard lhs.trackID != rhs.trackID, overlapStart < overlapEnd else { continue }
                let hasTransitionFade = [lhs.videoFadeInFrames, lhs.videoFadeOutFrames, rhs.videoFadeInFrames, rhs.videoFadeOutFrames]
                    .compactMap { $0 }.contains(where: { $0 > 0 })
                if hasTransitionFade && startFrame < overlapEnd && overlapStart < endFrame { return true }
            }
        }
        return false
    }

    public static func crossDissolveBefore(
        clipID: UUID,
        durationFrames: Int64,
        in project: ProjectDocument
    ) throws -> ProjectDocument {
        guard let incoming = project.clips.first(where: { $0.id == clipID }),
              let incomingTrack = project.tracks.first(where: { $0.id == incoming.trackID }),
              incomingTrack.kind == .video,
              let outgoing = project.clips.first(where: { candidate in
                  candidate.id != incoming.id && candidate.trackID == incoming.trackID
                      && candidate.timelineEndFrame == incoming.timelineStartFrame
              }) else {
            throw TimelineError.invalidTransition(clipID)
        }
        let fadeFrames = max(2, durationFrames)
        let handleFrames = fadeFrames / 2
        guard incoming.timelineStartFrame >= handleFrames,
              CMTimeCompare(
                  incoming.sourceIn.cmTime,
                  project.frameRate.time(forFrame: handleFrames).cmTime
              ) >= 0,
              fadeFrames <= incoming.durationFrames + handleFrames,
              fadeFrames <= outgoing.durationFrames + handleFrames else {
            throw TimelineError.invalidTransition(clipID)
        }

        var updated = project
        let videoTracks = project.tracks.filter { $0.kind == .video }
        let topTrack = videoTracks.last ?? incomingTrack
        let outgoingTrackOrder = project.tracks.firstIndex(where: { $0.id == outgoing.trackID }) ?? 0
        let topTrackOrder = project.tracks.firstIndex(where: { $0.id == topTrack.id }) ?? 0
        let overlapsTopTrack = project.clips.contains { candidate in
            candidate.id != incoming.id && candidate.trackID == topTrack.id
                && incoming.timelineStartFrame - handleFrames < candidate.timelineEndFrame
                && candidate.timelineStartFrame < incoming.timelineEndFrame
        }
        let destinationTrackID: UUID
        if topTrackOrder <= outgoingTrackOrder || overlapsTopTrack {
            let track = TimelineTrack(name: "V\(videoTracks.count + 1)", kind: .video)
            if let audioIndex = updated.tracks.firstIndex(where: { $0.kind == .audio }) {
                updated.tracks.insert(track, at: audioIndex)
            } else {
                updated.tracks.append(track)
            }
            destinationTrackID = track.id
        } else {
            destinationTrackID = topTrack.id
        }

        func groupIDs(for clip: TimelineClip) -> [UUID] {
            guard let groupID = clip.linkedGroupID else { return [clip.id] }
            return project.clips.filter { $0.linkedGroupID == groupID }.map(\.id)
        }

        func extend(_ clip: TimelineClip, incoming: Bool) {
            for id in groupIDs(for: clip) {
                guard let index = updated.clips.firstIndex(where: { $0.id == id }) else { continue }
                let kind = updated.tracks.first(where: { $0.id == updated.clips[index].trackID })?.kind
                if incoming {
                    updated.clips[index].timelineStartFrame -= handleFrames
                    updated.clips[index].durationFrames += handleFrames
                    updated.clips[index].sourceIn = updated.clips[index].sourceIn
                        .subtracting(project.frameRate.time(forFrame: handleFrames))
                } else {
                    updated.clips[index].durationFrames += handleFrames
                }
                if kind == .video {
                    if incoming {
                        updated.clips[index].trackID = destinationTrackID
                        updated.clips[index].videoFadeInFrames = fadeFrames
                        if clip.linkedGroupID == nil { updated.clips[index].audioFadeInFrames = fadeFrames }
                    } else if clip.linkedGroupID == nil {
                        updated.clips[index].audioFadeOutFrames = fadeFrames
                    }
                } else if kind == .audio {
                    if incoming { updated.clips[index].audioFadeInFrames = fadeFrames }
                    else { updated.clips[index].audioFadeOutFrames = fadeFrames }
                }
            }
        }
        extend(outgoing, incoming: false)
        extend(incoming, incoming: true)
        try validate(updated)
        return updated
    }
}
