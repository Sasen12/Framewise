import Foundation
import Testing
@testable import FramewiseCore

@Suite("Project Editorial Agent")
struct ProjectEditorialAgentTests {
    @Test
    func toolsCompileAReversibleRuntimeValidDraftAndSupportTargetedChanges() throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(
            for: "Tell a short story about outdoor work.", in: fixture.project,
            footageSegments: [fixture.brollSegment]
        )
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 3, maximumSeconds: 3)
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)

        let info = try object(draft.execute(name: "inspect_project", arguments: json([:])))
        #expect(info["completePassageCount"] as? Int == 3)
        #expect(info["timelineExists"] as? Bool == false)

        let matches = try object(draft.execute(name: "search_passages", arguments: json(["query": "second outdoor", "limit": 4])))
        let searchResults = try #require(matches["results"] as? [[String: Any]])
        #expect(searchResults.first?["id"] as? String == "B002")
        #expect(searchResults.first?["text"] as? String == "Second thought about outdoor work.")

        let unavailable = try object(draft.execute(name: "make_rough_cut", arguments: json([
            "passage_ids": ["B001", "B099"], "intent": "Tell a true story.", "summary": "A short interview story.", "picture_asset_id": "A001"
        ])))
        #expect(unavailable["ok"] as? Bool == false)
        #expect(draft.hasDraft == false)

        let made = try object(draft.execute(name: "make_rough_cut", arguments: json([
            "passage_ids": ["B001", "B002", "B003"],
            "intent": "Build a short story from complete interview moments.",
            "summary": "Three supplied thoughts establish, develop, and resolve the topic.",
            "picture_asset_id": "A001"
        ])))
        #expect(made["ok"] as? Bool == true)
        #expect(made["durationSeconds"] as? Double == 3)
        #expect(made["compiledClipCount"] as? Int == 6)
        #expect(fixture.project.clips.isEmpty)

        let cutaway = try object(draft.execute(name: "add_cutaway", arguments: json([
            "segment_id": "S001", "passage_id": "B001", "rationale": "The sampled frame supports the outdoor-work line."
        ])))
        #expect(cutaway["ok"] as? Bool == true)
        #expect(cutaway["cutaways"] as? [[String: String]] == [["segment": "S001", "over": "B001", "reason": "The sampled frame supports the outdoor-work line."]])

        let revised = try object(draft.execute(name: "revise_rough_cut", arguments: json([
            "action": "move", "passage_id": "B003", "other_id": "B002"
        ])))
        #expect(revised["ok"] as? Bool == true)
        let (plan, compiled) = try draft.finalizedResult()
        #expect(plan.orderedBeatIDs == [request.beats[0].id, request.beats[2].id, request.beats[1].id])
        #expect(plan.brollPlacements.count == 1)
        #expect(compiled.clips.count == 7)
        #expect(try EditEngine.validate(compiled) == ())
        #expect(fixture.project.clips.isEmpty)
    }

    @Test
    func rejectsUnsupportedCutawayWithoutChangingDraft() throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(
            for: "Tell the story.", in: fixture.project,
            footageSegments: [fixture.computerSegment]
        )
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)
        let made = try object(draft.execute(name: "make_rough_cut", arguments: json([
            "passage_ids": ["B001", "B002", "B003"],
            "intent": "Use the interview.", "summary": "Use the complete supplied interview thoughts.",
            "picture_asset_id": "A001"
        ])))
        #expect(made["ok"] as? Bool == true)
        let result = try object(draft.execute(name: "add_cutaway", arguments: json([
            "segment_id": "S001", "passage_id": "B001", "rationale": "A computer shot for an outdoor-work line."
        ])))
        #expect(result["ok"] as? Bool == false)
        #expect(result["draftChanged"] as? Bool == false)
        let review = try object(draft.execute(name: "inspect_draft", arguments: json([:])))
        #expect((review["cutaways"] as? [Any])?.isEmpty == true)
    }

    @Test
    func ollamaAgentExecutesMultiTurnToolCallsThenReturnsCompiledCopy() async throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(for: "Tell a short story.", in: fixture.project)
        AgentURLProtocol.configure(responses: [
            try chatResponse(tool: "inspect_project", arguments: [:]),
            try chatResponse(tool: "make_rough_cut", arguments: [
                "passage_ids": ["B001", "B002", "B003"],
                "intent": "Tell the supplied interview story clearly.",
                "summary": "Three complete thoughts introduce, develop, and resolve the story.",
                "picture_asset_id": "A001"
            ]),
            try chatResponse(tool: "inspect_draft", arguments: [:]),
            try chatResponse(content: "The draft uses three complete thoughts and is ready for review.")
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AgentURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let result = try await provider.generateAgenticProjectPlan(
            for: request, in: fixture.project, model: "qwen3.5:4b-q4_K_M",
            limits: ProjectEditorialAgentLimits(maximumRequests: 6, maximumToolCalls: 8, contextTokens: 4_096, outputTokens: 512, unloadModelWhenFinished: false)
        )
        #expect(result.metrics.modelRequests == 4)
        #expect(result.metrics.toolCalls == 3)
        #expect(result.plan.orderedBeatIDs == request.beats.map(\.id))
        #expect(result.compiledDraft.clips.count == 6)
        #expect(fixture.project.clips.isEmpty)
        let requests = AgentURLProtocol.capturedRequests()
        #expect(requests.count == 4)
        let first = try #require(try JSONSerialization.jsonObject(with: requests[0]) as? [String: Any])
        #expect(first["tools"] as? [[String: Any]] != nil)
        let second = try #require(try JSONSerialization.jsonObject(with: requests[1]) as? [String: Any])
        let messages = try #require(second["messages"] as? [[String: Any]])
        #expect(messages.contains(where: { $0["role"] as? String == "tool" && $0["tool_name"] as? String == "inspect_project" }))
    }

    private func makeFixture() -> Fixture {
        var project = ProjectDocument(name: "Agent Fixture")
        let interview = MediaAsset(name: "C0046 interview", path: "/private/interview.mov", duration: .init(value: 30, timescale: 1), width: 3_840, height: 2_160, nominalFrameRate: 25)
        let outdoor = MediaAsset(name: "Outdoor cutaway", path: "/private/outdoor.mov", duration: .init(value: 10, timescale: 1), width: 1_920, height: 1_080, nominalFrameRate: 25)
        let computer = MediaAsset(name: "Computer shot", path: "/private/computer.mov", duration: .init(value: 10, timescale: 1), width: 1_920, height: 1_080, nominalFrameRate: 25)
        project.mediaAssets = [interview, outdoor, computer]
        let captions = [
            Caption(trackID: project.captionTrack!.id, startFrame: 10, endFrame: 35, text: "First thought about outdoor work."),
            Caption(trackID: project.captionTrack!.id, startFrame: 50, endFrame: 75, text: "Second thought about outdoor work."),
            Caption(trackID: project.captionTrack!.id, startFrame: 100, endFrame: 125, text: "Third thought about outdoor work.")
        ]
        project.captions = captions
        let outdoorSegment = ProjectEditorialFootageSegment(
            context: .init(id: "outdoor-1", assetID: outdoor.id, sourceName: outdoor.name,
                           semanticDescription: "Sampled outdoor landscape and trees.", availableDurationSeconds: 8,
                           visualLabels: [.init(name: "outdoor", confidence: 0.9), .init(name: "landscape", confidence: 0.8)]),
            sourceStartFrame: 0, durationFrames: 200
        )
        let computerSegment = ProjectEditorialFootageSegment(
            context: .init(id: "computer-1", assetID: computer.id, sourceName: computer.name,
                           semanticDescription: "Sampled computer screen and keyboard.", availableDurationSeconds: 8,
                           visualLabels: [.init(name: "computer", confidence: 0.9), .init(name: "keyboard", confidence: 0.8)]),
            sourceStartFrame: 0, durationFrames: 200
        )
        return Fixture(project: project, outdoorSegment: outdoorSegment, computerSegment: computerSegment)
    }

    private func json(_ value: [String: Any]) throws -> Data { try JSONSerialization.data(withJSONObject: value) }

    private func object(_ string: String) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(string.utf8)) as? [String: Any])
    }

    private func chatResponse(tool: String, arguments: [String: Any]) throws -> Data {
        let response: [String: Any] = [
            "message": ["role": "assistant", "content": "", "tool_calls": [[
                "type": "function", "function": ["index": 0, "name": tool, "arguments": arguments]
            ]]],
            "total_duration": 1_000_000_000, "prompt_eval_count": 100, "eval_count": 20
        ]
        return try JSONSerialization.data(withJSONObject: response)
    }

    private func chatResponse(content: String) throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "message": ["role": "assistant", "content": content],
            "total_duration": 1_000_000_000, "prompt_eval_count": 120, "eval_count": 25
        ])
    }

    private struct Fixture {
        var project: ProjectDocument
        var outdoorSegment: ProjectEditorialFootageSegment
        var computerSegment: ProjectEditorialFootageSegment
        var brollAssetID: UUID { outdoorSegment.context.assetID }
        var brollSegment: ProjectEditorialFootageSegment { outdoorSegment }
    }
}

private final class AgentURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var responses: [Data] = []
    nonisolated(unsafe) private static var requests: [Data] = []

    static func configure(responses: [Data]) {
        lock.lock(); defer { lock.unlock() }
        self.responses = responses; requests = []
    }

    static func capturedRequests() -> [Data] {
        lock.lock(); defer { lock.unlock() }
        return requests
    }

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "127.0.0.1" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            guard let url = request.url, let data = try bodyData() else { throw URLError(.badURL) }
            Self.lock.lock()
            Self.requests.append(data)
            guard !Self.responses.isEmpty else { Self.lock.unlock(); throw URLError(.cannotParseResponse) }
            let payload = Self.responses.removeFirst()
            Self.lock.unlock()
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: payload)
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }

    private func bodyData() throws -> Data? {
        if let data = request.httpBody { return data }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 16_384)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let count = stream.read(buffer, maxLength: 16_384)
            if count < 0 { throw stream.streamError ?? URLError(.cannotDecodeContentData) }
            if count == 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }

    override func stopLoading() {}
}
