import Foundation
@testable import FramewiseCore
import Testing

@Suite("Framewise edition access")
struct EntitlementTests {
    @Test
    func freeKeepsManualEditingAndGeneralMentorAvailable() {
        let entitlement = FramewiseEntitlement(license: .free)

        #expect(entitlement.allows(.manualEditing))
        #expect(entitlement.allows(.standardEffects))
        #expect(entitlement.allows(.basicTitlesAndCaptions))
        #expect(entitlement.allows(.basicColorAndAudio))
        #expect(entitlement.allows(.localTranscription))
        #expect(entitlement.allows(.localAISetup))
        #expect(entitlement.allows(.generalMentor))
        #expect(entitlement.allows(.timelineScrollModes))
        #expect(!entitlement.allows(.projectAwareMentor))
        #expect(!entitlement.allows(.naturalLanguageTimelineEdits))
        #expect(!entitlement.allows(.autonomousRoughCuts))
    }

    @Test
    func publicBetaAndProLicensesUnlockEveryFeature() {
        let perpetual = FramewiseEntitlement(license: .proPerpetual)
        let beta = FramewiseEntitlement.publicBeta
        let internalBuild = FramewiseEntitlement(license: .internalBuild)
        let now = Date(timeIntervalSince1970: 1_000)
        let subscription = FramewiseEntitlement(license: .proSubscription(expiresAt: now.addingTimeInterval(1)))
        let trial = FramewiseEntitlement(license: .proTrial(expiresAt: now.addingTimeInterval(1)))

        for feature in FramewiseFeature.allCases {
            #expect(perpetual.allows(feature, at: now))
            #expect(beta.allows(feature, at: now))
            #expect(internalBuild.allows(feature, at: now))
            #expect(subscription.allows(feature, at: now))
            #expect(trial.allows(feature, at: now))
        }
    }

    @Test
    func expiredTrialOrSubscriptionFallsBackToFreeWithoutRemovingProjectAccess() throws {
        let expiredAt = Date(timeIntervalSince1970: 1_000)
        let afterExpiry = expiredAt.addingTimeInterval(1)
        let expiredTrial = FramewiseEntitlement(license: .proTrial(expiresAt: expiredAt))
        let expiredSubscription = FramewiseEntitlement(license: .proSubscription(expiresAt: expiredAt))

        for entitlement in [expiredTrial, expiredSubscription] {
            #expect(entitlement.editionName(at: afterExpiry) == "Free")
            #expect(entitlement.allows(.manualEditing, at: afterExpiry))
            #expect(entitlement.allows(.basicColorAndAudio, at: afterExpiry))
            #expect(!entitlement.allows(.advancedColorGrading, at: afterExpiry))
        }

        #expect(throws: FramewiseEntitlementError.self) {
            try expiredTrial.require(.projectAwareMentor, at: afterExpiry)
        }
    }
}
