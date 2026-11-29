import Foundation
@testable import FramewiseCore
import Testing

@Suite("Constrained local creative planning")
struct CreativePlanningTests {
    @Test
    func mockProviderPlanCompilesToOneDeterministicProjectEdit() async throws {
        let fixture = makeFixture()
        let request = makeRequest(fixture: fixture)
        let requestJSON = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        let plan = CreativeEditPlan(
            intent: "Give the selected interview clip a restrained finishing pass.",
            summary: "Slightly lift exposure, lower music on the linked audio, and add a short opening title.",
            operations: [
                CreativeEditOperation(action: "setColor", clipID: fixture.videoID, exposureEV: 0.5, contrast: 1.1, saturation: 0.9),
                CreativeEditOperation(action: "setAudioGain", clipID: fixture.videoID, gainDB: -3),
                CreativeEditOperation(action: "setVideoFade", clipID: fixture.videoID, edge: "in", durationSeconds: 0.5),
                CreativeEditOperation(action: "setAudioFade", clipID: fixture.audioID, edge: "out", durationSeconds: 1),
                CreativeEditOperation(action: "addTitle", durationSeconds: 2, startSeconds: 0.5, text: "A considered title")
            ]
        )
        let provider = FixedCreativePlanProvider(
            models: [LocalAIModel(name: "mock-small", sizeBytes: 12)],
            plan: plan
        )

        let models = try await provider.availableModels()
        let generated = try await provider.generatePlan(for: request, model: models[0].name)
        let compiled = try CreativeEditPlanCompiler.compile(
            generated,
            in: fixture.project,
            permittedClipIDs: request.permittedClipIDs
        )

        #expect(generated == plan)
        #expect(!requestJSON.contains("/private/source/interview.mov"))
        #expect(requestJSON.contains("We keep the story simple."))
        #expect(requestJSON.contains("\"isImportant\":true"))
        #expect(compiled.clips.first(where: { $0.id == fixture.videoID })?.colorAdjustment == ColorAdjustment(exposureEV: 0.5, contrast: 1.1, saturation: 0.9))
        #expect(abs((compiled.clips.first(where: { $0.id == fixture.audioID })?.audioGain ?? 0) - pow(10, -3.0 / 20)) < 0.000_001)
        #expect(compiled.clips.first(where: { $0.id == fixture.videoID })?.videoFadeInFrames == 13)
        #expect(compiled.clips.first(where: { $0.id == fixture.audioID })?.audioFadeOutFrames == 25)
        #expect(compiled.titles?.first?.text == "A considered title")
        #expect(compiled.durationFrames == fixture.project.durationFrames)
        #expect(fixture.project.clips.allSatisfy { $0.colorAdjustment == nil && $0.audioGain == nil })
    }

    @Test
    func compilerRejectsExistingClipOutsideSelectedContextWithoutMutatingSource() throws {
        var fixture = makeFixture()
        let otherVideoTrack = TimelineTrack(name: "V2", kind: .video)
        fixture.project.tracks.append(otherVideoTrack)
        let outsideClip = TimelineClip(
            assetID: fixture.assetID,
            trackID: otherVideoTrack.id,
            timelineStartFrame: 0,
            durationFrames: 100
        )
        fixture.project.clips.append(outsideClip)
        let operation = CreativeEditOperation(
            action: "setColor",
            clipID: outsideClip.id,
            exposureEV: 0.25,
            contrast: 1,
            saturation: 1
        )
        let plan = CreativeEditPlan(intent: "Adjust one clip", summary: "A scoped edit", operations: [operation])

        #expect(throws: CreativePlanValidationError.clipNotAllowed(outsideClip.id)) {
            try CreativeEditPlanCompiler.compile(plan, in: fixture.project, permittedClipIDs: [fixture.videoID, fixture.audioID])
        }
        #expect(fixture.project.clips.first(where: { $0.id == outsideClip.id })?.colorAdjustment == nil)
    }

    @Test(arguments: ["deleteSource", "moveClip", "runShell", "addCaption"])
    func compilerRejectsUnsupportedOperations(action: String) throws {
        let fixture = makeFixture()
        let plan = CreativeEditPlan(
            intent: "Try unsupported work",
            summary: "This action is not in the editor plan contract.",
            operations: [CreativeEditOperation(action: action, clipID: fixture.videoID)]
        )

        #expect(throws: CreativePlanValidationError.unsupportedAction(action)) {
            try CreativeEditPlanCompiler.compile(plan, in: fixture.project, permittedClipIDs: [fixture.videoID, fixture.audioID])
        }
    }

    @Test
    func compilerRejectsMalformedValuesAndTitlesOutsideProjectDuration() throws {
        let fixture = makeFixture()
        let badColor = CreativeEditPlan(
            intent: "Adjust color",
            summary: "The value is beyond the supported range.",
            operations: [CreativeEditOperation(action: "setColor", clipID: fixture.videoID, exposureEV: 2.1, contrast: 1, saturation: 1)]
        )
        let lateTitle = CreativeEditPlan(
            intent: "Add a title",
            summary: "This title would extend the existing documentary.",
            operations: [CreativeEditOperation(action: "addTitle", durationSeconds: 2, startSeconds: 9.9, text: "Too late")]
        )

        #expect(throws: CreativePlanValidationError.self) {
            try CreativeEditPlanCompiler.compile(badColor, in: fixture.project, permittedClipIDs: [fixture.videoID, fixture.audioID])
        }
        #expect(throws: CreativePlanValidationError.self) {
            try CreativeEditPlanCompiler.compile(lateTitle, in: fixture.project, permittedClipIDs: [fixture.videoID, fixture.audioID])
        }
        #expect(fixture.project.titles?.isEmpty == true)
    }

    @Test
    func modelTagsDecodeOllamaNamesAndSizes() throws {
        let data = Data(#"{"models":[{"name":"qwen2:7b","size":4400000000}]}"#.utf8)
        let response = try JSONDecoder().decode(ModelList.self, from: data)

        #expect(response.models == [LocalAIModel(name: "qwen2:7b", sizeBytes: 4_400_000_000)])
    }

    @Test
    func creativePlanCaptionContextDefaultsImportanceForOlderRequests() throws {
        let data = Data(#"{"captionID":"11111111-1111-1111-1111-111111111111","startSeconds":0.4,"endSeconds":1.6,"text":"Earlier project quote"}"#.utf8)
        let decoded = try JSONDecoder().decode(CreativePlanCaptionContext.self, from: data)
        #expect(!decoded.isImportant)
    }

    @Test
    func contextBuilderPreservesImportantQuotesWithinLimitAndRestoresTimelineOrder() {
        let trackID = UUID()
        let captions = (0..<45).map { index in
            let line = "Line " + String(index)
            let isImportant = index == 40 || index == 44
            return Caption(
                trackID: trackID,
                startFrame: Int64(index * 10),
                endFrame: Int64(index * 10 + 5),
                text: line,
                isImportant: isImportant
            )
        }

        let context = CreativePlanContextBuilder.captions(
            from: captions,
            overlapping: 0..<450,
            frameRate: .fps25,
            maximumCount: 10
        )

        #expect(context.count == 10)
        let importantLines = context.filter { $0.isImportant }.map { $0.text }
        let selectedLines = context.map { $0.text }
        let starts = context.map { $0.startSeconds }
        #expect(importantLines == ["Line 40", "Line 44"])
        #expect(selectedLines == ["Line 0", "Line 1", "Line 2", "Line 3", "Line 4", "Line 5", "Line 6", "Line 7", "Line 40", "Line 44"])
        #expect(starts == starts.sorted())
    }

    @Test
    func ollamaHTTPProviderRoundTripsAgainstLocalMockBackend() async throws {
        let fixture = makeFixture()
        let requestContext = makeRequest(fixture: fixture)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockOllamaURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(
            baseURL: URL(string: "http://127.0.0.1:11434")!,
            session: session
        )

        let models = try await provider.availableModels()
        let plan = try await provider.generatePlan(for: requestContext, model: models[0].name)
        let compiled = try CreativeEditPlanCompiler.compile(
            plan,
            in: fixture.project,
            permittedClipIDs: requestContext.permittedClipIDs
        )

        #expect(models.map(\.name) == ["mock-small", "mock-large"])
        #expect(plan.operations.first?.clipID == fixture.videoID)
        #expect(compiled.clips.first(where: { $0.id == fixture.videoID })?.colorAdjustment == ColorAdjustment(exposureEV: 0.25, contrast: 1.05, saturation: 1.1))
    }

    @Test
    func ollamaProviderRejectsRemoteHostsBeforeMakingARequest() async throws {
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://example.com")!)

        do {
            _ = try await provider.availableModels()
            Issue.record("The Ollama provider accepted a non-loopback host.")
        } catch {
            #expect(error.localizedDescription.contains("only to Ollama on this Mac"))
        }
    }

    @Test
    func nonProductionBundleRecoveryPathsAreIsolated() throws {
        guard let bundleIdentifier = Bundle.main.bundleIdentifier,
              bundleIdentifier != "com.framewise.editor" else { return }

        let checkpointURL = try ProjectRecoveryRepository.defaultURL()
        #expect(checkpointURL.lastPathComponent == "Recovery.frameproj")
        #expect(checkpointURL.path.contains("/Profiles/\(bundleIdentifier)/"))
    }

    private func makeFixture() -> PlanFixture {
        var project = ProjectDocument(name: "Creative plan fixture", frameRate: .fps25)
        let asset = MediaAsset(name: "interview.mov", path: "/private/source/interview.mov", duration: RationalTime(value: 20, timescale: 1))
        project.mediaAssets.append(asset)
        let groupID = UUID()
        let video = TimelineClip(assetID: asset.id, trackID: project.videoTrack!.id, timelineStartFrame: 0, durationFrames: 250, linkedGroupID: groupID)
        let audio = TimelineClip(assetID: asset.id, trackID: project.audioTrack!.id, timelineStartFrame: 0, durationFrames: 250, linkedGroupID: groupID)
        project.clips = [video, audio]
        let caption = Caption(trackID: project.captionTrack!.id, startFrame: 10, endFrame: 40, text: "We keep the story simple.", isImportant: true)
        project.captions = [caption]
        return PlanFixture(project: project, assetID: asset.id, videoID: video.id, audioID: audio.id, captionID: caption.id)
    }

    private func makeRequest(fixture: PlanFixture) -> CreativePlanRequest {
        CreativePlanRequest(
            creativeBrief: "Give this interview a natural finish.",
            frameRate: fixture.project.frameRate,
            projectDurationSeconds: Double(fixture.project.durationFrames) / fixture.project.frameRate.framesPerSecond,
            selectedClip: CreativePlanClipContext(
                clipID: fixture.videoID,
                assetID: fixture.assetID,
                assetName: "interview.mov",
                trackKind: "video",
                startSeconds: 0,
                durationSeconds: 10,
                sourceInSeconds: 0
            ),
            linkedClip: CreativePlanClipContext(
                clipID: fixture.audioID,
                assetID: fixture.assetID,
                assetName: "interview.mov",
                trackKind: "audio",
                startSeconds: 0,
                durationSeconds: 10,
                sourceInSeconds: 0
            ),
            captions: [CreativePlanCaptionContext(
                captionID: fixture.captionID,
                startSeconds: 0.4,
                endSeconds: 1.6,
                text: "We keep the story simple.",
                isImportant: true
            )]
        )
    }
}

private struct PlanFixture {
    var project: ProjectDocument
    var assetID: UUID
    var videoID: UUID
    var audioID: UUID
    var captionID: UUID
}

private struct FixedCreativePlanProvider: CreativePlanProvider {
    let models: [LocalAIModel]
    let plan: CreativeEditPlan

    func availableModels() async throws -> [LocalAIModel] { models }

    func generatePlan(for request: CreativePlanRequest, model: String) async throws -> CreativeEditPlan {
        guard model == models.first?.name, request.permittedClipIDs.contains(plan.operations.first?.clipID ?? UUID()) else {
            throw CreativePlanValidationError.invalidIntent
        }
        return plan
    }
}

private struct ModelList: Decodable {
    var models: [LocalAIModel]
}

private final class MockOllamaURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "127.0.0.1"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            guard let url = request.url else { throw MockOllamaError.invalidRequest("missing request URL") }
            let body: Data
            if url.path == "/api/tags" {
                body = Data(#"{"models":[{"name":"mock-large","size":200},{"name":"mock-small","size":100}]}"#.utf8)
            } else if url.path == "/api/chat" {
                body = try chatResponse(for: request)
            } else {
                throw MockOllamaError.unexpectedEndpoint(url.path)
            }
            let response = HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            guard let url = request.url,
                  let response = HTTPURLResponse(url: url, statusCode: 400, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]),
                  let body = try? JSONSerialization.data(withJSONObject: ["error": error.localizedDescription]) else {
                client?.urlProtocol(self, didFailWithError: error)
                return
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}

    private func chatResponse(for request: URLRequest) throws -> Data {
        guard let requestBody = bodyData(for: request),
              let body = try JSONSerialization.jsonObject(with: requestBody) as? [String: Any] else {
            throw MockOllamaError.invalidRequest("missing request body")
        }
        guard body["model"] as? String == "mock-small" else { throw MockOllamaError.invalidRequest("unexpected model") }
        guard body["stream"] as? Bool == false,
              body["keep_alive"] as? String == "2m",
              body["format"] is [String: Any] else {
            throw MockOllamaError.invalidRequest("missing constrained chat options")
        }
        guard let messages = body["messages"] as? [[String: Any]],
              messages.count == 2,
              let systemMessage = messages[0]["content"] as? String,
              let userMessage = messages[1]["content"] as? String,
              let contextStart = userMessage.firstIndex(of: "\n") else {
            throw MockOllamaError.invalidRequest("malformed messages")
        }
        guard systemMessage.contains("Set every unused optional field to null") else {
            throw MockOllamaError.invalidRequest("missing action-specific null-field guidance")
        }
        let contextJSON = String(userMessage[userMessage.index(after: contextStart)...])
        guard !contextJSON.contains("/private/source"),
              let contextData = contextJSON.data(using: .utf8),
              let context = try JSONSerialization.jsonObject(with: contextData) as? [String: Any],
              let selectedClip = context["selectedClip"] as? [String: Any],
              let clipIDString = selectedClip["clipID"] as? String,
              let clipID = UUID(uuidString: clipIDString) else {
            throw MockOllamaError.invalidRequest("selected clip context is missing or includes a local path")
        }
        let plan = CreativeEditPlan(
            intent: "A mock local color pass",
            summary: "Adjust the selected image gently.",
            operations: [CreativeEditOperation(action: "setColor", clipID: clipID, exposureEV: 0.25, contrast: 1.05, saturation: 1.1)]
        )
        let planJSON = try JSONEncoder().encode(plan)
        let planText = String(decoding: planJSON, as: UTF8.self)
        return try JSONSerialization.data(withJSONObject: ["message": ["role": "assistant", "content": planText]])
    }

    private func bodyData(for request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        let capacity = 8_192
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
        defer { buffer.deallocate() }
        var body = Data()
        while true {
            let count = stream.read(buffer, maxLength: capacity)
            if count < 0 { return nil }
            if count == 0 { break }
            body.append(buffer, count: count)
        }
        return body
    }
}

private enum MockOllamaError: Error, LocalizedError {
    case invalidRequest(String)
    case unexpectedEndpoint(String)

    var errorDescription: String? {
        switch self {
        case let .invalidRequest(reason): "Mock Ollama rejected the request: \(reason)"
        case let .unexpectedEndpoint(path): "Mock Ollama received an unexpected path: \(path)"
        }
    }
}
