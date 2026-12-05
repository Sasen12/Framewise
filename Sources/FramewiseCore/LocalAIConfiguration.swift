import Darwin
import Foundation
import Darwin.Mach

public enum EditorialQualityPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case fast
    case balanced
    case maximumQuality

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .fast: "Fast"
        case .balanced: "Balanced"
        case .maximumQuality: "Maximum Quality"
        }
    }
}

public struct LocalAIHardwareProfile: Codable, Hashable, Sendable {
    public var physicalMemoryBytes: UInt64
    public var availableMemoryBytes: UInt64
    public var processorCount: Int

    public init(physicalMemoryBytes: UInt64, availableMemoryBytes: UInt64, processorCount: Int = ProcessInfo.processInfo.processorCount) {
        self.physicalMemoryBytes = physicalMemoryBytes
        self.availableMemoryBytes = min(physicalMemoryBytes, availableMemoryBytes)
        self.processorCount = processorCount
    }

    public static var current: Self {
        let physical = ProcessInfo.processInfo.physicalMemory
        return Self(
            physicalMemoryBytes: physical,
            availableMemoryBytes: availablePhysicalMemoryBytes() ?? physical
        )
    }

    public var physicalMemoryLabel: String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: physicalMemoryBytes), countStyle: .memory)
    }

    public var availableMemoryLabel: String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: availableMemoryBytes), countStyle: .memory)
    }

    private static func availablePhysicalMemoryBytes() -> UInt64? {
        var statistics = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &statistics) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        var pageSize: vm_size_t = 0
        guard host_page_size(mach_host_self(), &pageSize) == KERN_SUCCESS, pageSize > 0 else { return nil }
        let reclaimablePages = UInt64(statistics.free_count)
            + UInt64(statistics.inactive_count)
            + UInt64(statistics.purgeable_count)
            + UInt64(statistics.speculative_count)
        return reclaimablePages.multipliedReportingOverflow(by: UInt64(pageSize)).partialValue
    }
}

public struct LocalAIModelCapabilities: Codable, Hashable, Sendable {
    public var maximumContextTokens: Int?
    public var supportsVision: Bool?
    public var supportsTools: Bool?
    public var supportsThinking: Bool?

    public init(
        maximumContextTokens: Int? = nil,
        supportsVision: Bool? = nil,
        supportsTools: Bool? = nil,
        supportsThinking: Bool? = nil
    ) {
        self.maximumContextTokens = maximumContextTokens
        self.supportsVision = supportsVision
        self.supportsTools = supportsTools
        self.supportsThinking = supportsThinking
    }
}

public struct LocalAIModelRecommendation: Codable, Hashable, Identifiable, Sendable {
    public var name: String
    public var sizeBytes: Int64
    public var minimumMemoryBytes: UInt64
    public var description: String
    public var id: String { name }

    /// A concise name for first-run setup. The Ollama tag remains available as
    /// `name` for advanced users and diagnostics, while new users can choose by
    /// model family and size without learning registry syntax.
    public var displayName: String {
        let parts = name.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return name }
        let family: String = switch parts[0].lowercased() {
        case "qwen3.5": "Qwen 3.5"
        case "gemma4": "Gemma 4"
        case "gemma3": "Gemma 3"
        case "gpt-oss": "GPT-OSS"
        default: parts[0].capitalized
        }
        let size = parts[1].split(separator: "-").first.map(String.init)?.uppercased() ?? parts[1]
        return "\(family) · \(size)"
    }

    public var downloadSizeLabel: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }

    public var estimatedSetupSpaceLabel: String {
        ByteCountFormatter.string(
            fromByteCount: LocalAIStoragePolicy.requiredFreeSpaceBytes(for: self),
            countStyle: .file
        )
    }
}

/// A conservative free-space estimate for installing the runtime and one model.
/// Model package sizes are registry estimates; the extra reserve covers the
/// runtime installer, temporary files, and Ollama metadata during first setup.
public enum LocalAIStoragePolicy {
    public static let setupReserveBytes: Int64 = 3_000_000_000

    public static func requiredFreeSpaceBytes(for recommendation: LocalAIModelRecommendation) -> Int64 {
        let packageBytes = max(0, recommendation.sizeBytes)
        let (required, overflow) = packageBytes.addingReportingOverflow(setupReserveBytes)
        return overflow ? Int64.max : required
    }

    public static func hasRequiredFreeSpace(
        _ availableBytes: Int64,
        for recommendation: LocalAIModelRecommendation
    ) -> Bool {
        availableBytes >= requiredFreeSpaceBytes(for: recommendation)
    }
}

public enum LocalAIModelSetupDecision: Hashable, Sendable {
    case reuseInstalledModel(LocalAIModel)
    case downloadRecommendation(LocalAIModelRecommendation)
}

public struct LocalAIPlanningBudget: Codable, Hashable, Sendable {
    public var contextTokens: Int
    public var outlineOutputTokens: Int
    public var finishingOutputTokens: Int
    public var reviewOutputTokens: Int
    public var maximumBeats: Int
    public var maximumFootageSegments: Int
    public var includesEditorialReview: Bool
    public var targetedOutlineRetries: Int
    public var targetedFinishingRetries: Int
    public var maximumVisionImages: Int
    public var usesDeepReasoning: Bool
}

public struct LocalAIPlanningOptions: Codable, Hashable, Sendable {
    public var qualityPreset: EditorialQualityPreset
    /// `nil` lets Framewise choose a context budget from available memory and model limits.
    public var contextWindowOverride: Int?
    /// `nil` uses the preset's output budget. Overrides are split across the active stages.
    public var inferenceTokenBudgetOverride: Int?
    /// Requests Ollama's optional reasoning mode only when the selected model supports it.
    public var deepEditorialReasoningEnabled: Bool

    public init(
        qualityPreset: EditorialQualityPreset = .balanced,
        contextWindowOverride: Int? = nil,
        inferenceTokenBudgetOverride: Int? = nil,
        deepEditorialReasoningEnabled: Bool = false
    ) {
        self.qualityPreset = qualityPreset
        self.contextWindowOverride = contextWindowOverride
        self.inferenceTokenBudgetOverride = inferenceTokenBudgetOverride
        self.deepEditorialReasoningEnabled = deepEditorialReasoningEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case qualityPreset, contextWindowOverride, inferenceTokenBudgetOverride, deepEditorialReasoningEnabled
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        qualityPreset = try values.decodeIfPresent(EditorialQualityPreset.self, forKey: .qualityPreset) ?? .balanced
        contextWindowOverride = try values.decodeIfPresent(Int.self, forKey: .contextWindowOverride)
        inferenceTokenBudgetOverride = try values.decodeIfPresent(Int.self, forKey: .inferenceTokenBudgetOverride)
        deepEditorialReasoningEnabled = try values.decodeIfPresent(Bool.self, forKey: .deepEditorialReasoningEnabled) ?? false
    }

    public func budget(
        hardware: LocalAIHardwareProfile,
        modelCapabilities: LocalAIModelCapabilities = LocalAIModelCapabilities()
    ) -> LocalAIPlanningBudget {
        let memoryGiB = max(4, Int(hardware.physicalMemoryBytes / 1_073_741_824))
        let availableGiB = Int(hardware.availableMemoryBytes / 1_073_741_824)
        let effectiveGiB = min(memoryGiB, max(4, availableGiB + min(8, memoryGiB / 4)))
        let hardwareContext = min(131_072, max(8_192, effectiveGiB * 1_024))
        let presetContext: Int
        switch qualityPreset {
        case .fast: presetContext = 4_096
        case .balanced: presetContext = min(32_768, max(8_192, memoryGiB * 1_024))
        case .maximumQuality: presetContext = hardwareContext
        }
        let modelLimit = modelCapabilities.maximumContextTokens.map { max(2_048, $0) } ?? hardwareContext
        let chosen = contextWindowOverride ?? presetContext
        let resolvedContext = max(2_048, min(chosen, min(modelLimit, hardwareContext)))
        let defaults: LocalAIPlanningBudget = switch qualityPreset {
        case .fast:
            LocalAIPlanningBudget(
                contextTokens: resolvedContext, outlineOutputTokens: 768,
                finishingOutputTokens: 512, reviewOutputTokens: 0,
                maximumBeats: 36, maximumFootageSegments: 32, includesEditorialReview: false,
                targetedOutlineRetries: 1, targetedFinishingRetries: 1,
                maximumVisionImages: max(1, min(10, resolvedContext / 3_072)),
                usesDeepReasoning: deepEditorialReasoningEnabled && modelCapabilities.supportsThinking == true
            )
        case .balanced:
            LocalAIPlanningBudget(
                contextTokens: resolvedContext, outlineOutputTokens: 2_048,
                finishingOutputTokens: 1_024, reviewOutputTokens: 0,
                maximumBeats: 96, maximumFootageSegments: 128, includesEditorialReview: false,
                targetedOutlineRetries: 1, targetedFinishingRetries: 1,
                maximumVisionImages: max(1, min(10, resolvedContext / 3_072)),
                usesDeepReasoning: deepEditorialReasoningEnabled && modelCapabilities.supportsThinking == true
            )
        case .maximumQuality:
            LocalAIPlanningBudget(
                contextTokens: resolvedContext, outlineOutputTokens: 4_096,
                finishingOutputTokens: 2_048, reviewOutputTokens: 1_536,
                maximumBeats: 180, maximumFootageSegments: 256, includesEditorialReview: true,
                targetedOutlineRetries: 6, targetedFinishingRetries: 2,
                maximumVisionImages: max(1, min(10, resolvedContext / 3_072)),
                usesDeepReasoning: deepEditorialReasoningEnabled && modelCapabilities.supportsThinking == true
            )
        }
        guard let inferenceTokenBudgetOverride else { return defaults }
        let minimumBudget = defaults.includesEditorialReview ? 768 : 512
        let requested = min(32_768, max(minimumBudget, inferenceTokenBudgetOverride))
        let finishingTokens = max(256, Int((Double(requested) * (qualityPreset == .fast ? 0.40 : qualityPreset == .balanced ? 0.33 : 0.27)).rounded(.down)))
        let reviewTokens = defaults.includesEditorialReview ? max(256, Int((Double(requested) * 0.20).rounded(.down))) : 0
        let outlineTokens = max(256, requested - finishingTokens - reviewTokens)
        return LocalAIPlanningBudget(
            contextTokens: resolvedContext,
            outlineOutputTokens: outlineTokens,
            finishingOutputTokens: finishingTokens,
            reviewOutputTokens: reviewTokens,
            maximumBeats: defaults.maximumBeats,
            maximumFootageSegments: defaults.maximumFootageSegments,
            includesEditorialReview: defaults.includesEditorialReview,
            targetedOutlineRetries: defaults.targetedOutlineRetries,
            targetedFinishingRetries: defaults.targetedFinishingRetries,
            maximumVisionImages: defaults.maximumVisionImages,
            usesDeepReasoning: defaults.usesDeepReasoning
        )
    }
}

public enum LocalAIModelMemoryPolicy {
    public static func setupDecision(
        for recommendation: LocalAIModelRecommendation,
        installedModels: [LocalAIModel]
    ) -> LocalAIModelSetupDecision {
        if let installed = installedModels.first(where: {
            $0.name.caseInsensitiveCompare(recommendation.name) == .orderedSame
        }) {
            return .reuseInstalledModel(installed)
        }
        return .downloadRecommendation(recommendation)
    }

    /// Prefer any model that fits this Mac when an idle Ollama installation is
    /// started during setup. This avoids downloading a second model just because
    /// the service had not been running when Framewise first checked it.
    public static func setupDecision(
        for recommendation: LocalAIModelRecommendation,
        installedModels: [LocalAIModel],
        hardware: LocalAIHardwareProfile,
        contextTokens: Int = 16_384
    ) -> LocalAIModelSetupDecision {
        if let installed = recommendedInstalledModelForSetup(
            from: installedModels,
            hardware: hardware,
            contextTokens: contextTokens
        ) {
            return .reuseInstalledModel(installed)
        }
        return .downloadRecommendation(recommendation)
    }

    /// Setup choices are based on the Mac's physical memory tier, not the
    /// transient amount of currently reclaimable RAM. Ollama package size is
    /// only a lower-bound estimate, so live memory remains a warning at setup
    /// time and a separate guard for analysis tasks that need extra headroom.
    public static func installedModelsForSetup(
        from models: [LocalAIModel],
        hardware: LocalAIHardwareProfile,
        contextTokens: Int = 16_384
    ) -> [LocalAIModel] {
        let physicalBudget = setupModelBudgetBytes(for: hardware, contextTokens: contextTokens)
        return models
            .filter { $0.sizeBytes > 0 && UInt64($0.sizeBytes) <= physicalBudget }
            .sorted {
                if $0.sizeBytes != $1.sizeBytes { return $0.sizeBytes < $1.sizeBytes }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
    }

    public static func recommendedInstalledModelForSetup(
        from models: [LocalAIModel],
        hardware: LocalAIHardwareProfile,
        contextTokens: Int = 16_384
    ) -> LocalAIModel? {
        installedModelsForSetup(from: models, hardware: hardware, contextTokens: contextTokens).last
    }

    private static func setupModelBudgetBytes(
        for hardware: LocalAIHardwareProfile,
        contextTokens: Int
    ) -> UInt64 {
        let physical = hardware.physicalMemoryBytes
        let reserve = max(5_000_000_000, physical / 8)
        let contextReserve = UInt64(max(0, contextTokens)) * 32_768
        let postReserve = physical > reserve + contextReserve ? physical - reserve - contextReserve : 0
        return min(physical / 2, postReserve)
    }

    /// Ollama package size is a lower-bound estimate. This reserves room for the
    /// editor, media decoding, context cache, and normal macOS use; it has no fixed
    /// model-size ceiling, so larger Macs can recommend larger local models.
    public static func recommendedModel(
        from models: [LocalAIModel],
        hardware: LocalAIHardwareProfile,
        contextTokens: Int = 16_384
    ) -> LocalAIModel? {
        return models
            .filter { canLoadModel($0, on: hardware, contextTokens: contextTokens) }
            .max {
                if $0.sizeBytes != $1.sizeBytes { return $0.sizeBytes < $1.sizeBytes }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
    }

    /// Filters installed vision models by package estimate, a protected memory
    /// reserve, context cache, and live available memory. This is a conservative
    /// launch gate; it is not a peak-memory or performance certification.
    public static func visionModelsAvailableOnThisMac(
        from models: [LocalAIModel],
        hardware: LocalAIHardwareProfile,
        contextTokens: Int = 4_096
    ) -> [LocalAIModel] {
        models
            .filter { $0.supportsVision && canLoadModel($0, on: hardware, contextTokens: contextTokens) }
            .sorted {
                if $0.sizeBytes != $1.sizeBytes { return $0.sizeBytes < $1.sizeBytes }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
    }

    public static func canLoadModel(
        _ model: LocalAIModel,
        on hardware: LocalAIHardwareProfile,
        contextTokens: Int
    ) -> Bool {
        guard model.sizeBytes > 0 else { return false }
        let reserve = max(3_000_000_000, hardware.physicalMemoryBytes / 10)
        let physicalBudget = hardware.physicalMemoryBytes > reserve ? hardware.physicalMemoryBytes - reserve : 0
        let availableBudget = hardware.availableMemoryBytes > reserve ? hardware.availableMemoryBytes - reserve : 0
        let runtimeBudget = min(physicalBudget, availableBudget)
        let contextReserve = UInt64(max(0, contextTokens)) * 32_768
        // Never allow a model that takes most of a machine's memory merely
        // because it happens to be free at this moment. Package size is still
        // only a lower-bound estimate of actual runtime memory.
        let modelBudget = min(
            hardware.physicalMemoryBytes / 2,
            runtimeBudget > contextReserve ? runtimeBudget - contextReserve : 0
        )
        return UInt64(model.sizeBytes) <= modelBudget
    }

    public static let downloadCatalog: [LocalAIModelRecommendation] = [
        .init(name: "qwen3.5:4b", sizeBytes: 4_000_000_000, minimumMemoryBytes: 16_000_000_000, description: "Fits the model-download estimate for this 16 GB Mac tier."),
        .init(name: "gemma3:4b", sizeBytes: 3_400_000_000, minimumMemoryBytes: 16_000_000_000, description: "Another compact local option for Macs with 16 GB memory."),
        .init(name: "qwen3.5:9b", sizeBytes: 7_600_000_000, minimumMemoryBytes: 32_000_000_000, description: "A larger option for Macs with at least 32 GB memory."),
        .init(name: "gemma4:12b", sizeBytes: 8_000_000_000, minimumMemoryBytes: 32_000_000_000, description: "A current 12B local option for Macs with at least 32 GB memory."),
        .init(name: "gemma3:12b", sizeBytes: 8_200_000_000, minimumMemoryBytes: 32_000_000_000, description: "An alternative 12B local option for Macs with at least 32 GB memory."),
        .init(name: "gpt-oss:20b", sizeBytes: 14_000_000_000, minimumMemoryBytes: 64_000_000_000, description: "A reasoning focused text model for larger Macs."),
        .init(name: "qwen3.5:27b", sizeBytes: 20_000_000_000, minimumMemoryBytes: 64_000_000_000, description: "A larger multimodal model for 64 GB Macs."),
        .init(name: "gemma4:26b", sizeBytes: 19_000_000_000, minimumMemoryBytes: 64_000_000_000, description: "A 26B local option for Macs with at least 64 GB memory."),
        .init(name: "qwen3.5:35b", sizeBytes: 22_000_000_000, minimumMemoryBytes: 96_000_000_000, description: "A deeper local model for high memory Macs."),
        .init(name: "gemma4:31b", sizeBytes: 20_000_000_000, minimumMemoryBytes: 96_000_000_000, description: "A larger reasoning and vision option for high memory Macs."),
        .init(name: "gpt-oss:120b", sizeBytes: 65_000_000_000, minimumMemoryBytes: 256_000_000_000, description: "A substantial reasoning model for very high memory Macs."),
        .init(name: "qwen3.5:122b", sizeBytes: 81_000_000_000, minimumMemoryBytes: 256_000_000_000, description: "A very large multimodal model for workstation class memory.")
    ]

    public static func recommendations(for hardware: LocalAIHardwareProfile) -> [LocalAIModelRecommendation] {
        let safeDownloadBudget = UInt64(Double(hardware.physicalMemoryBytes) * 0.35)
        return downloadCatalog
            .filter { UInt64($0.sizeBytes) <= safeDownloadBudget && $0.minimumMemoryBytes <= hardware.physicalMemoryBytes }
            .sorted {
                if $0.sizeBytes != $1.sizeBytes { return $0.sizeBytes > $1.sizeBytes }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
    }

    public static func recommendedDownload(for hardware: LocalAIHardwareProfile) -> LocalAIModelRecommendation? {
        recommendations(for: hardware).first
    }

    /// Compatibility entry point for callers that only have physical memory.
    public static func recommendedModel(from models: [LocalAIModel], physicalMemoryBytes: UInt64) -> LocalAIModel? {
        recommendedModel(
            from: models,
            hardware: LocalAIHardwareProfile(physicalMemoryBytes: physicalMemoryBytes, availableMemoryBytes: physicalMemoryBytes)
        )
    }
}

public protocol ProjectEditorialPlanningProvider: Sendable {
    func generateProjectPlan(
        for request: ProjectEditorialRequest,
        model: String,
        options: LocalAIPlanningOptions,
        modelCapabilities: LocalAIModelCapabilities,
        segmentImages: [String: Data]
    ) async throws -> ProjectEditorialPlan
}

public protocol LocalAIModelCapabilityProvider: Sendable {
    func modelCapabilities(for model: String) async throws -> LocalAIModelCapabilities
}
