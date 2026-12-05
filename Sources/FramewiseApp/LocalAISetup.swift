import AppKit
import FramewiseCore
import Observation
import Security

@MainActor
@Observable
final class LocalAISetupController {
    private let provider = OllamaCreativePlanProvider()
    private let installer = OllamaRuntimeInstaller()

    private(set) var models: [LocalAIModel] = []
    private(set) var isWorking = false
    private(set) var isRefreshing = false
    private(set) var hasCheckedRuntime = false
    private(set) var runtimeWasRespondingAtInitialCheck = false
    private(set) var status = "Checking this Mac for existing local AI…"
    private(set) var progress: Double?
    private(set) var availableDiskBytes: Int64?
    private(set) var configuredModelName = ""
    var selectedRecommendationID = ""
    private(set) var ollamaAvailable = false
    var errorMessage: String?

    var hardware: LocalAIHardwareProfile { .current }
    var recommendations: [LocalAIModelRecommendation] { LocalAIModelMemoryPolicy.recommendations(for: hardware) }
    var selectableInstalledModels: [LocalAIModel] {
        LocalAIModelMemoryPolicy.installedModelsForSetup(from: models, hardware: hardware)
    }
    var installedModelsOutsideHardwareTier: [LocalAIModel] {
        let selectable = Set(selectableInstalledModels.map(\.name))
        return models.filter { !selectable.contains($0.name) }
    }
    func needsMemoryCaution(for modelName: String) -> Bool {
        guard let selected = selectableInstalledModels.first(where: { $0.name == modelName }) else { return false }
        return !LocalAIModelMemoryPolicy.canLoadModel(selected, on: hardware, contextTokens: 16_384)
    }
    var hasInstalledRuntime: Bool {
        installer.hasInstalledRuntime
    }
    var runtimeAvailabilityDescription: String {
        if !hasCheckedRuntime { return "Checking Ollama and installed models…" }
        if ollamaAvailable {
            return models.isEmpty
                ? "Ollama is running, but no models are installed yet."
                : "Ollama is connected · \(models.count) installed model\(models.count == 1 ? "" : "s")."
        }
        return hasInstalledRuntime
            ? "Ollama is installed but not running."
            : "No Ollama runtime was found on this Mac."
    }
    var selectedRecommendation: LocalAIModelRecommendation? {
        recommendations.first(where: { $0.id == selectedRecommendationID }) ?? recommendations.first
    }
    var availableDiskLabel: String {
        guard let availableDiskBytes else { return "Unavailable" }
        return ByteCountFormatter.string(fromByteCount: availableDiskBytes, countStyle: .file)
    }

    func hasEnoughDiskSpace(for recommendation: LocalAIModelRecommendation) -> Bool {
        // An already-running Ollama service can use a custom model volume that
        // Framewise cannot discover through Ollama's local API.
        guard !runtimeWasRespondingAtInitialCheck, let availableDiskBytes else { return true }
        return LocalAIStoragePolicy.hasRequiredFreeSpace(availableDiskBytes, for: recommendation)
    }

    init() {
        selectedRecommendationID = LocalAIModelMemoryPolicy.recommendedDownload(for: .current)?.id ?? ""
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        refreshDiskSpace()
        do {
            models = try await provider.availableModels()
            ollamaAvailable = true
            if !hasCheckedRuntime { runtimeWasRespondingAtInitialCheck = true }
            status = models.isEmpty
                ? "Ollama is running, but it has no installed models. Refresh after adding one, or choose a download."
                : "Found \(models.count) installed model\(models.count == 1 ? "" : "s"). Choose a model that fits this Mac's memory tier."
        } catch {
            ollamaAvailable = false
            models = []
            status = hasInstalledRuntime
                ? "Ollama is installed but not responding. Start it and refresh, or keep editing without AI."
                : "Ollama is not installed. You can set it up with permission or keep editing without AI."
        }
        hasCheckedRuntime = true
    }

    func startInstalledRuntimeAndRefresh() async {
        guard !isWorking, !isRefreshing else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            status = "Starting the installed Ollama runtime…"
            try await installer.startInstalledRuntime()
            await refresh()
        } catch {
            errorMessage = error.localizedDescription
            status = "Ollama could not be started. You can retry or continue without AI."
            hasCheckedRuntime = true
        }
    }

    func setUp(_ recommendation: LocalAIModelRecommendation) async {
        let runtimeWasAlreadyResponding = runtimeWasRespondingAtInitialCheck
        refreshDiskSpace()
        isWorking = true
        progress = nil
        configuredModelName = ""
        errorMessage = nil
        defer { isWorking = false }
        do {
            status = "Preparing local AI on this Mac…"
            try await installer.ensureRunning { [weak self] message in
                Task { @MainActor in self?.status = message }
            }
            ollamaAvailable = true

            // Ollama may have been installed previously but not running when
            // setup opened. Ask it for its installed models only after it is
            // reachable, so a custom model folder is reused instead of pulling
            // a duplicate of Framewise's recommendation.
            models = try await provider.availableModels()
            switch LocalAIModelMemoryPolicy.setupDecision(
                for: recommendation,
                installedModels: models,
                hardware: .current
            ) {
            case .reuseInstalledModel(let installed):
                configuredModelName = installed.name
                status = "Using your installed \(friendlyModelName(installed.name)) model. It stays on this Mac."
                progress = 1
                return
            case .downloadRecommendation:
                break
            }

            refreshDiskSpace()
            if !runtimeWasAlreadyResponding,
               let availableDiskBytes,
               !LocalAIStoragePolicy.hasRequiredFreeSpace(availableDiskBytes, for: recommendation) {
                let required = recommendation.estimatedSetupSpaceLabel
                throw LocalAISetupError.insufficientDiskSpace(
                    "This download needs about \(required) free on the system drive; \(availableDiskLabel) is available. Your existing models were checked first and can still be selected if you add more space."
                )
            }

            status = "Downloading \(recommendation.displayName)…"
            try await provider.pullModel(named: recommendation.name) { [weak self] update in
                Task { @MainActor in
                    self?.status = update.status
                    self?.progress = update.fractionComplete
                }
            }
            models = try await provider.availableModels()
            guard models.contains(where: { $0.name.caseInsensitiveCompare(recommendation.name) == .orderedSame }) else {
                throw LocalAISetupError.modelNotAvailableAfterDownload
            }
            configuredModelName = recommendation.name
            status = "\(recommendation.displayName) is ready. Future editing runs locally on this Mac."
            progress = 1
        } catch is CancellationError {
            status = "Local AI setup was cancelled. Manual editing remains available."
        } catch {
            errorMessage = error.localizedDescription
            status = "Local AI setup did not finish. Manual editing remains available."
        }
    }

    func reuseInstalledModel(_ name: String) {
        guard selectableInstalledModels.contains(where: { $0.name == name }) else {
            errorMessage = "That model is outside the recommended memory range for this Mac. Choose a smaller installed model or continue without AI."
            return
        }
        configuredModelName = name
        status = name.isEmpty ? "Local AI remains optional." : "\(name) is ready to use locally."
    }

    private func refreshDiskSpace() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let values = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        availableDiskBytes = values?.volumeAvailableCapacityForImportantUsage
    }
}

private func friendlyModelName(_ name: String) -> String {
    if let recommendation = LocalAIModelMemoryPolicy.downloadCatalog.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
        return recommendation.displayName
    }
    let parts = name.split(separator: ":", maxSplits: 1).map(String.init)
    guard parts.count == 2 else { return name }
    return "\(parts[0].replacingOccurrences(of: "-", with: " ").capitalized) · \(parts[1].uppercased())"
}

private struct OllamaRuntimeInstaller {
    private let bundleIdentifier = "com.electron.ollama"
    private let expectedTeamIdentifier = "3MU9H2V9Y9"
    private let downloadURL = URL(string: "https://ollama.com/download/Ollama.dmg")!
    private let tagsURL = URL(string: "http://127.0.0.1:11434/api/tags")!

    var hasInstalledRuntime: Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) != nil
            || findOllamaExecutable() != nil
    }

    func startInstalledRuntime() async throws {
        if await serviceResponds() { return }
        if let application = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            try await open(application)
            try await waitForService()
            return
        }
        if let executable = findOllamaExecutable() {
            try launchServer(executable)
            try await waitForService()
            return
        }
        throw LocalAISetupError.runtimeNotInstalled
    }

    func ensureRunning(progress: @escaping @MainActor (String) -> Void) async throws {
        if await serviceResponds() { return }

        if let application = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            await progress("Starting the existing Ollama app…")
            try await open(application)
            try await waitForService()
            return
        }

        if let executable = findOllamaExecutable() {
            await progress("Starting the installed local runtime…")
            try launchServer(executable)
            try await waitForService()
            return
        }

        await progress("Downloading the signed Ollama app…")
        let download = try await URLSession.shared.download(from: downloadURL)
        guard let response = downloadResponse(download) else {
            try FileManager.default.removeItem(at: download.0)
            throw LocalAISetupError.downloadFailed
        }
        let finalHost = response.url?.host?.lowercased() ?? ""
        guard response.statusCode == 200,
              finalHost == "ollama.com" || finalHost == "github.com" || finalHost.hasSuffix(".githubusercontent.com") else {
            try? FileManager.default.removeItem(at: download.0)
            throw LocalAISetupError.untrustedDownload
        }

        let temporaryRoot = FileManager.default.temporaryDirectory.appendingPathComponent("FramewiseOllamaSetup-\(UUID().uuidString)", isDirectory: true)
        let mountPoint = temporaryRoot.appendingPathComponent("mount", isDirectory: true)
        try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)
        let diskImage = temporaryRoot.appendingPathComponent("Ollama.dmg")
        try FileManager.default.moveItem(at: download.0, to: diskImage)
        defer {
            _ = try? run("/usr/bin/hdiutil", ["detach", mountPoint.path, "-quiet"])
            try? FileManager.default.removeItem(at: temporaryRoot)
        }

        _ = try run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-mountpoint", mountPoint.path, diskImage.path])
        guard let downloadedApplication = try FileManager.default.contentsOfDirectory(at: mountPoint, includingPropertiesForKeys: nil)
            .first(where: { $0.pathExtension == "app" && $0.lastPathComponent == "Ollama.app" }) else {
            throw LocalAISetupError.applicationNotFound
        }
        try validateDownloadedApplication(downloadedApplication)

        let applicationsFolder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: applicationsFolder, withIntermediateDirectories: true)
        let installedApplication = applicationsFolder.appendingPathComponent("Ollama.app", isDirectory: true)
        guard !FileManager.default.fileExists(atPath: installedApplication.path) else {
            throw LocalAISetupError.applicationAlreadyExists(installedApplication.path)
        }
        await progress("Installing Ollama in your Applications folder…")
        try FileManager.default.copyItem(at: downloadedApplication, to: installedApplication)
        try validateDownloadedApplication(installedApplication)
        await progress("Starting Ollama…")
        try await open(installedApplication)
        try await waitForService()
    }

    private func downloadResponse(_ result: (URL, URLResponse)) -> HTTPURLResponse? {
        result.1 as? HTTPURLResponse
    }

    private func validateDownloadedApplication(_ application: URL) throws {
        let signature = try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", application.path])
        _ = signature
        let details = try run("/usr/bin/codesign", ["-dv", "--verbose=4", application.path], includeStandardError: true)
        guard details.contains("TeamIdentifier=\(expectedTeamIdentifier)") else {
            throw LocalAISetupError.untrustedSignature
        }
        _ = try run("/usr/sbin/spctl", ["--assess", "--type", "execute", "--verbose=2", application.path])
    }

    private func serviceResponds() async -> Bool {
        var request = URLRequest(url: tagsURL, timeoutInterval: 2)
        request.httpMethod = "GET"
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return false }
        return (200..<300).contains(http.statusCode) && http.url?.host == "127.0.0.1"
    }

    private func waitForService() async throws {
        for _ in 0..<45 {
            if await serviceResponds() { return }
            try await Task.sleep(for: .seconds(1))
        }
        throw LocalAISetupError.runtimeDidNotStart
    }

    @MainActor
    private func open(_ url: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            }
        }
    }

    private func findOllamaExecutable() -> URL? {
        for path in ["/opt/homebrew/bin/ollama", "/usr/local/bin/ollama", "/usr/bin/ollama"] where FileManager.default.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }

    private func launchServer(_ executable: URL) throws {
        let process = Process()
        process.executableURL = executable
        process.arguments = ["serve"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    private func run(_ executable: String, _ arguments: [String], includeStandardError: Bool = false) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = includeStandardError ? output : FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw LocalAISetupError.installCommandFailed(executable)
        }
        return String(decoding: data, as: UTF8.self)
    }
}

private enum LocalAISetupError: Error, LocalizedError {
    case downloadFailed
    case untrustedDownload
    case applicationNotFound
    case applicationAlreadyExists(String)
    case untrustedSignature
    case installCommandFailed(String)
    case runtimeDidNotStart
    case runtimeNotInstalled
    case insufficientDiskSpace(String)
    case modelNotAvailableAfterDownload

    var errorDescription: String? {
        switch self {
        case .downloadFailed: "The local AI app could not be downloaded. Check your internet connection and try again."
        case .untrustedDownload: "The local AI app download could not be verified as official. It was not installed."
        case .applicationNotFound: "The downloaded package did not contain the local AI app."
        case .applicationAlreadyExists(let path): "A local AI app is already at \(path). Open it or remove it before installing a new copy."
        case .untrustedSignature: "macOS could not verify the local AI app's publisher signature. The app was not opened."
        case .installCommandFailed(let command): "macOS could not complete setup: \(URL(fileURLWithPath: command).lastPathComponent)."
        case .runtimeDidNotStart: "The local AI app did not finish starting. You can retry setup or continue with manual editing."
        case .runtimeNotInstalled: "Ollama is not installed. Setup can install it after you choose to continue."
        case .insufficientDiskSpace(let explanation): explanation
        case .modelNotAvailableAfterDownload: "The download finished, but the local AI model is not ready yet. Refresh available models or try setup again."
        }
    }
}
