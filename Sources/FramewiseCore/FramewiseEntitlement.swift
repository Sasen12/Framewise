import Foundation

/// The source that currently grants access to Framewise features.
///
/// Payment verification is intentionally not implemented here. The app can
/// inject a verified value from a future licensing service without changing
/// feature checks or project data.
public enum FramewiseLicenseState: Codable, Equatable, Sendable {
    case free
    case proPerpetual
    case proSubscription(expiresAt: Date)
    case proTrial(expiresAt: Date)
    case publicBeta
    case internalBuild

    fileprivate func grantsPro(at date: Date) -> Bool {
        switch self {
        case .free:
            false
        case .proPerpetual, .publicBeta, .internalBuild:
            true
        case let .proSubscription(expiresAt), let .proTrial(expiresAt):
            date < expiresAt
        }
    }

    public func displayName(at date: Date = .now) -> String {
        switch self {
        case .free:
            "Free"
        case .proPerpetual:
            "Pro"
        case .proSubscription, .proTrial:
            grantsPro(at: date) ? "Pro" : "Free"
        case .publicBeta:
            "Public Beta"
        case .internalBuild:
            "Internal"
        }
    }
}

/// Capabilities use one shared policy at both the interface and execution
/// boundaries. Content already stored in a project is never part of this gate.
public enum FramewiseFeature: String, CaseIterable, Codable, Equatable, Sendable {
    case manualEditing
    case standardEffects
    case basicTitlesAndCaptions
    case basicColorAndAudio
    case localTranscription
    case localAISetup
    case generalMentor
    case timelineScrollModes

    case projectAwareMentor
    case interactiveMentorDemonstrations
    case naturalLanguageTimelineEdits
    case advancedColorGrading
    case advancedAudioProcessing
    case advancedExport
    case exportAbove1080p
    case semanticFootageSearch
    case advancedModelConfiguration
    case autonomousRoughCuts

    public var isProFeature: Bool {
        switch self {
        case .manualEditing, .standardEffects, .basicTitlesAndCaptions,
             .basicColorAndAudio, .localTranscription, .localAISetup, .generalMentor,
             .timelineScrollModes:
            false
        case .projectAwareMentor, .interactiveMentorDemonstrations,
             .naturalLanguageTimelineEdits, .advancedColorGrading,
             .advancedAudioProcessing, .advancedExport, .exportAbove1080p,
             .semanticFootageSearch, .advancedModelConfiguration, .autonomousRoughCuts:
            true
        }
    }
}

public struct FramewiseEntitlement: Codable, Equatable, Sendable {
    public var license: FramewiseLicenseState

    public init(license: FramewiseLicenseState) {
        self.license = license
    }

    /// The beta deliberately exposes all implemented features.
    public static let publicBeta = Self(license: .publicBeta)

    public func allows(_ feature: FramewiseFeature, at date: Date = .now) -> Bool {
        !feature.isProFeature || license.grantsPro(at: date)
    }

    public func require(_ feature: FramewiseFeature, at date: Date = .now) throws {
        guard allows(feature, at: date) else {
            throw FramewiseEntitlementError.proRequired(feature)
        }
    }

    public func editionName(at date: Date = .now) -> String {
        license.displayName(at: date)
    }
}

public enum FramewiseEntitlementError: LocalizedError, Equatable {
    case proRequired(FramewiseFeature)

    public var feature: FramewiseFeature {
        switch self {
        case let .proRequired(feature): feature
        }
    }

    public var errorDescription: String? {
        switch self {
        case .proRequired:
            "This feature is available with Framewise Pro. Your project and existing edits remain available."
        }
    }
}
