# Graph Report - /Users/sasen/Documents/ChatGPT/Ai Assisted Video Editor  (2026-11-30)

## Corpus Check
- 1 files · ~63,466 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 922 nodes · 2803 edges · 39 communities (35 shown, 4 thin omitted)
- Extraction: 86% EXTRACTED · 14% INFERRED · 0% AMBIGUOUS · INFERRED: 403 edges (avg confidence: 0.8)
- Token cost: 0 input · 0 output

## Community Hubs (Navigation)
- [[_COMMUNITY_Project and Workroo Workflow|Project and Workroo Workflow]]
- [[_COMMUNITY_Audio Video Composition|Audio Video Composition]]
- [[_COMMUNITY_Frame Timing Interchange|Frame Timing Interchange]]
- [[_COMMUNITY_Editor Command Store|Editor Command Store]]
- [[_COMMUNITY_On Device Transcription|On Device Transcription]]
- [[_COMMUNITY_Transcript Filler Matching|Transcript Filler Matching]]
- [[_COMMUNITY_Creative Context and AI|Creative Context and AI]]
- [[_COMMUNITY_Core Image Renderer|Core Image Renderer]]
- [[_COMMUNITY_Workspace Viewer|Workspace Viewer]]
- [[_COMMUNITY_Timeline Editing Operations|Timeline Editing Operations]]
- [[_COMMUNITY_Local AI Provider|Local AI Provider]]
- [[_COMMUNITY_Assistant Interface|Assistant Interface]]
- [[_COMMUNITY_Edit Plan Compiler|Edit Plan Compiler]]
- [[_COMMUNITY_Recovery and Export Actions|Recovery and Export Actions]]
- [[_COMMUNITY_Audio Loudness Analysis|Audio Loudness Analysis]]
- [[_COMMUNITY_Silence and Filler Review|Silence and Filler Review]]
- [[_COMMUNITY_Silence Detection|Silence Detection]]
- [[_COMMUNITY_Native Control Representables|Native Control Representables]]
- [[_COMMUNITY_Creative Edit Data|Creative Edit Data]]
- [[_COMMUNITY_Clip Fades and Trims|Clip Fades and Trims]]
- [[_COMMUNITY_App Media View Models|App Media View Models]]
- [[_COMMUNITY_Caption Context Models|Caption Context Models]]
- [[_COMMUNITY_Ollama Provider Tests|Ollama Provider Tests]]
- [[_COMMUNITY_Workspace Actions|Workspace Actions]]
- [[_COMMUNITY_Workspace Panel Selection|Workspace Panel Selection]]
- [[_COMMUNITY_Waveform Services|Waveform Services]]
- [[_COMMUNITY_Creative Planning API|Creative Planning API]]
- [[_COMMUNITY_Native App Menus|Native App Menus]]
- [[_COMMUNITY_Timeline Ruler|Timeline Ruler]]
- [[_COMMUNITY_Audio Meters and Inspector|Audio Meters and Inspector]]
- [[_COMMUNITY_Project Recovery|Project Recovery]]
- [[_COMMUNITY_Project Repository Errors|Project Repository Errors]]
- [[_COMMUNITY_Native Player Bridge|Native Player Bridge]]
- [[_COMMUNITY_Core Regression Suite|Core Regression Suite]]
- [[_COMMUNITY_Media Import and Relink|Media Import and Relink]]
- [[_COMMUNITY_Waveform Analysis Tests|Waveform Analysis Tests]]
- [[_COMMUNITY_Native macOS App|Native macOS App]]
- [[_COMMUNITY_Color Compositor|Color Compositor]]

## God Nodes (most connected - your core abstractions)
1. `EditorStore` - 176 edges
2. `ProjectDocument` - 124 edges
3. `Double` - 108 edges
4. `TimelineClip` - 68 edges
5. `MediaAsset` - 54 edges
6. `TimelineTests` - 48 edges
7. `Caption` - 39 edges
8. `RationalTime` - 32 edges
9. `FrameRate` - 32 edges
10. `TimelineError` - 31 edges

## Surprising Connections (you probably didn't know these)
- `Project-Wide Local AI Editing` --references--> `CreativePlanRequest`  [EXTRACTED]
  guide.md → Sources/FramewiseCore/CreativePlanning.swift
- `Project AI Acceptance Criteria` --references--> `OllamaCreativePlanProvider`  [EXTRACTED]
  AGENTS.md → Sources/FramewiseCore/CreativePlanning.swift
- `End-to-End Workroo Workflow Verification` --references--> `VideoExporter`  [EXTRACTED]
  guide.md → Sources/FramewiseCore/MediaServices.swift
- `Project JSON as Source of Truth` --references--> `ProjectDocument`  [EXTRACTED]
  Documentation/ARCHITECTURE.md → Sources/FramewiseCore/TimelineModels.swift
- `EditEngine` --implements--> `Deterministic Multitrack Edits`  [EXTRACTED]
  Sources/FramewiseCore/TimelineModels.swift → Documentation/ARCHITECTURE.md

## Import Cycles
- None detected.

## Communities (39 total, 4 thin omitted)

### Community 0 - "Project and Workroo Workflow"
Cohesion: 0.05
Nodes (57): Date, Deterministic Multitrack Edits, Project JSON as Source of Truth, Encoder, End-to-End Workroo Workflow Verification, Identifiable, JSONEncoder, ProjectRepository (+49 more)

### Community 1 - "Audio Video Composition"
Cohesion: 0.05
Nodes (53): AudioBufferList, AudioStreamBasicDescription, AVAudioMix, AVMutableComposition, AVMutableCompositionTrack, AVVideoComposition, CALayer, CGColor (+45 more)

### Community 2 - "Frame Timing Interchange"
Cohesion: 0.08
Nodes (28): CMTime, Int32, FCPXMLExporter, FCPXMLExportError, invalidDestination, invalidXML, missingSequenceDimensions, noVideoClips (+20 more)

### Community 3 - "Editor Command Store"
Cohesion: 0.08
Nodes (9): Never, NSKeyValueObservation, EditorStore, Any, Float, Int, RGBAColor, Set (+1 more)

### Community 4 - "On Device Transcription"
Cohesion: 0.11
Nodes (25): AVAsset, AVAssetExportSession, Locale, Progress, Sendable, ExportSessionBox, OnDeviceSpeechLanguage, OnDeviceSpeechTranscriptionService (+17 more)

### Community 5 - "Transcript Filler Matching"
Cohesion: 0.11
Nodes (13): Character, FillerWordDetector, FillerWordMatch, Bool, Int, Int64, Range, String (+5 more)

### Community 6 - "Creative Context and AI"
Cohesion: 0.13
Nodes (21): Codable, Project-Wide Local AI Editing, Hashable, CreativePlanCaptionContext, CreativePlanClipContext, CreativePlanRequest, Bool, Decoder (+13 more)

### Community 7 - "Core Image Renderer"
Cohesion: 0.11
Nodes (22): AVAsynchronousVideoCompositionRequest, AVVideoCompositing, AVVideoCompositionInstructionProtocol, AVVideoCompositionRenderContext, CIImage, CMPersistentTrackID, CoreImage, CoreVideo (+14 more)

### Community 8 - "Workspace Viewer"
Cohesion: 0.14
Nodes (27): AVKit, AVPlayer, CGPoint, Gesture, PreferenceKey, ClipBlock, formatBytes(), MediaThumbnailCard (+19 more)

### Community 9 - "Timeline Editing Operations"
Cohesion: 0.15
Nodes (3): String, titles, VideoAdjustment

### Community 10 - "Local AI Provider"
Cohesion: 0.10
Nodes (22): Project AI Acceptance Criteria, HTTPURLResponse, NSObject, LocalOnlySessionDelegate, OllamaCreativePlanProvider, OllamaProviderError, emptyResponse, httpStatus (+14 more)

### Community 11 - "Assistant Interface"
Cohesion: 0.14
Nodes (17): Equatable, formatTime(), ColorPaletteRow, CreativeAssistantMessage, CreativeAssistantPanel, CreativeAssistantSession, Role, assistant (+9 more)

### Community 12 - "Edit Plan Compiler"
Cohesion: 0.20
Nodes (16): CreativeEditOperation, CreativeEditPlanCompiler, CreativePlanValidationError, clipNotAllowed, emptyPlan, incompatibleClip, invalidIntent, invalidOperation (+8 more)

### Community 13 - "Recovery and Export Actions"
Cohesion: 0.13
Nodes (6): PendingProjectAction, newProject, openProject, Error, URL, SpeechTranscriptionPanel

### Community 14 - "Audio Loudness Analysis"
Cohesion: 0.13
Nodes (16): ClosedRange, Biquad, GateBlock, LoudnessAnalysisError, clipTooShort, invalidRange, noAudibleSignal, noAudioTrack (+8 more)

### Community 15 - "Silence and Filler Review"
Cohesion: 0.20
Nodes (6): FillerWordCutSuggestion, SilenceCutSuggestion, SilenceDetectionTarget, SpeechTranscriptionTarget, Bool, UUID

### Community 16 - "Silence Detection"
Cohesion: 0.15
Nodes (13): AudioToolbox, SilenceDetectionError, invalidRange, invalidSettings, noAudioTrack, sampleReadFailed, SilenceDetectionSettings, SilenceDetector (+5 more)

### Community 17 - "Native Control Representables"
Cohesion: 0.15
Nodes (13): NSCoder, NSCursor, NSEvent, NSPoint, NSView, NSViewRepresentable, NativeResizeHandle, ResizeTrackingView (+5 more)

### Community 18 - "Creative Edit Data"
Cohesion: 0.23
Nodes (8): CreativeEditPlan, LocalAIModel, Int64, ColorAdjustment, CreativePlanningTests, FixedCreativePlanProvider, PlanFixture, UUID

### Community 19 - "Clip Fades and Trims"
Cohesion: 0.14
Nodes (7): ClipFadeTarget, audio, video, ClipTrimEdge, end, start, Int64

### Community 20 - "App Media View Models"
Cohesion: 0.21
Nodes (11): AppKit, AVFoundation, NSImage, Observation, CGImage, Int, String, TimelineFilmstrip (+3 more)

### Community 21 - "Caption Context Models"
Cohesion: 0.12
Nodes (16): CodingKey, CodingKeys, captionID, endSeconds, isImportant, name, sizeBytes, startSeconds (+8 more)

### Community 23 - "Ollama Provider Tests"
Cohesion: 0.21
Nodes (7): invalidRequest, unexpectedEndpoint, MockOllamaURLProtocol, Bool, Data, URLRequest, URLProtocol

### Community 24 - "Workspace Actions"
Cohesion: 0.14
Nodes (10): CaseIterable, EditorWorkspace, ViewerLayoutMode, compare, program, source, InspectorTab, audio (+2 more)

### Community 25 - "Workspace Panel Selection"
Cohesion: 0.17
Nodes (10): Binding, Bool, WorkspaceRightPanel, assistant, hidden, inspector, CGFloat, String (+2 more)

### Community 26 - "Waveform Services"
Cohesion: 0.23
Nodes (10): CoreMedia, Float, Int, String, URL, WaveformRepository, WaveformServiceError, invalidDuration (+2 more)

### Community 27 - "Creative Planning API"
Cohesion: 0.23
Nodes (11): Decodable, ChatMessage, ChatResponse, CreativePlanContextBuilder, CreativePlanProvider, FadeTarget, audio, video (+3 more)

### Community 28 - "Native App Menus"
Cohesion: 0.20
Nodes (5): App, Scene, FramewiseApp, UTType, UniformTypeIdentifiers

### Community 30 - "Audio Meters and Inspector"
Cohesion: 0.27
Nodes (5): Content, AudioMeterView, TimelineRuler, InspectorPanel, View

### Community 31 - "Project Recovery"
Cohesion: 0.38
Nodes (3): FileManager, ProjectRecoveryRepository, URL

### Community 32 - "Project Repository Errors"
Cohesion: 0.22
Nodes (8): Error, LocalizedError, ColorCompositorError, invalidRequest, ProjectRepositoryError, unsupportedSchema, MockOllamaError, String

### Community 33 - "Native Player Bridge"
Cohesion: 0.32
Nodes (5): AVPlayerView, Context, ObjectIdentifier, Coordinator, NativePlayerView

### Community 34 - "Core Regression Suite"
Cohesion: 0.52
Nodes (3): Foundation, FramewiseCore, Testing

### Community 36 - "Waveform Analysis Tests"
Cohesion: 0.40
Nodes (3): T, Data, URL

## Knowledge Gaps
- **84 isolated node(s):** `newProject`, `openProject`, `start`, `end`, `video` (+79 more)
  These have ≤1 connection - possible missing edges or undocumented components.
- **4 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `EditorStore` connect `Editor Command Store` to `Project and Workroo Workflow`, `Audio Video Composition`, `Frame Timing Interchange`, `On Device Transcription`, `Transcript Filler Matching`, `Creative Context and AI`, `Workspace Viewer`, `Timeline Editing Operations`, `Assistant Interface`, `Edit Plan Compiler`, `Recovery and Export Actions`, `Silence and Filler Review`, `Clip Fades and Trims`, `App Media View Models`, `Project Assembly and State`, `Workspace Actions`, `Workspace Panel Selection`, `Native App Menus`, `Audio Meters and Inspector`, `Media Import and Relink`?**
  _High betweenness centrality (0.268) - this node is a cross-community bridge._
- **Why does `Double` connect `Creative Context and AI` to `Project and Workroo Workflow`, `Audio Video Composition`, `Frame Timing Interchange`, `Editor Command Store`, `On Device Transcription`, `Transcript Filler Matching`, `Core Image Renderer`, `Workspace Viewer`, `Timeline Editing Operations`, `Assistant Interface`, `Edit Plan Compiler`, `Audio Loudness Analysis`, `Silence Detection`, `Native Control Representables`, `Creative Edit Data`, `Clip Fades and Trims`, `App Media View Models`, `Timeline Ruler`, `Audio Meters and Inspector`?**
  _High betweenness centrality (0.205) - this node is a cross-community bridge._
- **Why does `ProjectDocument` connect `Project and Workroo Workflow` to `Audio Video Composition`, `Frame Timing Interchange`, `Editor Command Store`, `On Device Transcription`, `Creative Context and AI`, `Timeline Editing Operations`, `Edit Plan Compiler`, `Recovery and Export Actions`, `Silence and Filler Review`, `Creative Edit Data`, `Clip Fades and Trims`, `Project Assembly and State`, `Project Recovery`?**
  _High betweenness centrality (0.140) - this node is a cross-community bridge._
- **Are the 3 inferred relationships involving `EditorStore` (e.g. with `AVPlayer` and `OnDeviceSpeechTranscriptionService`) actually correct?**
  _`EditorStore` has 3 INFERRED edges - model-reasoned connections that need verification._
- **Are the 70 inferred relationships involving `ProjectDocument` (e.g. with `.addCrossDissolveBeforeSelected()` and `.addMediaToTimeline()`) actually correct?**
  _`ProjectDocument` has 70 INFERRED edges - model-reasoned connections that need verification._
- **Are the 3 inferred relationships involving `Double` (e.g. with `.xmlEscape()` and `.parseTimestamp()`) actually correct?**
  _`Double` has 3 INFERRED edges - model-reasoned connections that need verification._
- **Are the 29 inferred relationships involving `TimelineClip` (e.g. with `.relinkMedia()` and `.compilerRejectsExistingClipOutsideSelectedContextWithoutMutatingSource()`) actually correct?**
  _`TimelineClip` has 29 INFERRED edges - model-reasoned connections that need verification._