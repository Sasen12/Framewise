# Graph Report - /Users/sasen/Documents/ChatGPT/Ai Assisted Video Editor  (2026-11-30)

## Corpus Check
- 47 files · ~116,816 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 1493 nodes · 4529 edges · 80 communities (51 shown, 29 thin omitted)
- Extraction: 88% EXTRACTED · 12% INFERRED · 0% AMBIGUOUS · INFERRED: 547 edges (avg confidence: 0.8)
- Token usage: not metered (the collaboration tool did not provide usage counts; numeric extraction placeholders are 0)

## Community Hubs (Navigation)
- [[_COMMUNITY_Narrative Plan Data|Narrative Plan Data]]
- [[_COMMUNITY_Video Audio Composition|Video Audio Composition]]
- [[_COMMUNITY_Model Setup and Discovery|Model Setup and Discovery]]
- [[_COMMUNITY_On-Device Transcription|On-Device Transcription]]
- [[_COMMUNITY_Project Library and Setup|Project Library and Setup]]
- [[_COMMUNITY_Transcript and Filler Parsing|Transcript and Filler Parsing]]
- [[_COMMUNITY_Narrative Beat Selection|Narrative Beat Selection]]
- [[_COMMUNITY_Timeline Editing Commands|Timeline Editing Commands]]
- [[_COMMUNITY_Plan Encoding Fields|Plan Encoding Fields]]
- [[_COMMUNITY_Editor Store and Inspector|Editor Store and Inspector]]
- [[_COMMUNITY_Media Browser Relinking|Media Browser Relinking]]
- [[_COMMUNITY_Timeline Viewer Gestures|Timeline Viewer Gestures]]
- [[_COMMUNITY_Conversational Assistant|Conversational Assistant]]
- [[_COMMUNITY_Timeline Project Models|Timeline Project Models]]
- [[_COMMUNITY_Core Image Rendering|Core Image Rendering]]
- [[_COMMUNITY_Ollama Planner|Ollama Planner]]
- [[_COMMUNITY_Timeline Validation|Timeline Validation]]
- [[_COMMUNITY_Creative Planning API|Creative Planning API]]
- [[_COMMUNITY_AppKit View Support|AppKit View Support]]
- [[_COMMUNITY_Transcript Filler Review|Transcript Filler Review]]
- [[_COMMUNITY_FCPXML Export|FCPXML Export]]
- [[_COMMUNITY_Plan Compilation|Plan Compilation]]
- [[_COMMUNITY_Project Load and Save|Project Load and Save]]
- [[_COMMUNITY_SRT Caption Handling|SRT Caption Handling]]
- [[_COMMUNITY_Deterministic Edit Engine|Deterministic Edit Engine]]
- [[_COMMUNITY_Loudness Processing|Loudness Processing]]
- [[_COMMUNITY_Media Import and Preparation|Media Import and Preparation]]
- [[_COMMUNITY_UUID|UUID]]
- [[_COMMUNITY_Program Seek and Trim|Program Seek and Trim]]
- [[_COMMUNITY_Controlled Workroo Retest|Controlled Workroo Retest]]
- [[_COMMUNITY_Workroo Benchmark Results|Workroo Benchmark Results]]
- [[_COMMUNITY_Platform and Model Setup|Platform and Model Setup]]
- [[_COMMUNITY_Plan Context Builder|Plan Context Builder]]
- [[_COMMUNITY_Project-Wide Editing Architecture|Project-Wide Editing Architecture]]
- [[_COMMUNITY_Silence Detection Configuration|Silence Detection Configuration]]
- [[_COMMUNITY_Timeline Filmstrip|Timeline Filmstrip]]
- [[_COMMUNITY_Editorial Plan Validation|Editorial Plan Validation]]
- [[_COMMUNITY_Ollama Provider Tests|Ollama Provider Tests]]
- [[_COMMUNITY_Timeline Filmstrip|Timeline Filmstrip]]
- [[_COMMUNITY_Panel Visibility State|Panel Visibility State]]
- [[_COMMUNITY_Inspector Tabs|Inspector Tabs]]
- [[_COMMUNITY_Timeline Test Fixtures|Timeline Test Fixtures]]
- [[_COMMUNITY_Visual Suggestion Cache Errors|Visual Suggestion Cache Errors]]
- [[_COMMUNITY_Core Regression Tests|Core Regression Tests]]
- [[_COMMUNITY_Workspace Commands|Workspace Commands]]
- [[_COMMUNITY_Audio Waveform Analysis|Audio Waveform Analysis]]
- [[_COMMUNITY_Project Recovery Store|Project Recovery Store]]
- [[_COMMUNITY_Audio Meter Inspector|Audio Meter Inspector]]
- [[_COMMUNITY_Vision Model Research|Vision Model Research]]
- [[_COMMUNITY_Timeline Silence Regions|Timeline Silence Regions]]
- [[_COMMUNITY_Editorial Preparation Errors|Editorial Preparation Errors]]
- [[_COMMUNITY_Core Editor Architecture|Core Editor Architecture]]
- [[_COMMUNITY_Visual Evidence Review|Visual Evidence Review]]
- [[_COMMUNITY_Timeline Ruler Regression Tests|Timeline Ruler Regression Tests]]
- [[_COMMUNITY_Professional Timeline UI|Professional Timeline UI]]
- [[_COMMUNITY_Manual Multitrack Editing|Manual Multitrack Editing]]
- [[_COMMUNITY_Deterministic Edit Plan|Deterministic Edit Plan]]
- [[_COMMUNITY_Color Type|Color Type]]
- [[_COMMUNITY_Date and Time|Date and Time]]
- [[_COMMUNITY_Editorial Quality Criteria|Editorial Quality Criteria]]
- [[_COMMUNITY_Never Return Type|Never Return Type]]
- [[_COMMUNITY_Native App Build Target|Native App Build Target]]
- [[_COMMUNITY_Project-Wide Ollama Editing|Project-Wide Ollama Editing]]
- [[_COMMUNITY_Swift Float Type|Swift Float Type]]
- [[_COMMUNITY_Workspace Scalar Geometry|Workspace Scalar Geometry]]
- [[_COMMUNITY_Workspace Rectangle Geometry|Workspace Rectangle Geometry]]
- [[_COMMUNITY_Workspace Color Model|Workspace Color Model]]
- [[_COMMUNITY_Swift Decoder Type|Swift Decoder Type]]
- [[_COMMUNITY_Swift Encoder Type|Swift Encoder Type]]
- [[_COMMUNITY_HTTP Response Type|HTTP Response Type]]
- [[_COMMUNITY_Swift Range Type|Swift Range Type]]
- [[_COMMUNITY_Generic Swift Type T|Generic Swift Type T]]
- [[_COMMUNITY_URL Response Type|URL Response Type]]
- [[_COMMUNITY_Timeline Color Value|Timeline Color Value]]
- [[_COMMUNITY_Timeline Media URL|Timeline Media URL]]
- [[_COMMUNITY_Async Task Type|Async Task Type]]
- [[_COMMUNITY_Timeline Test URL|Timeline Test URL]]
- [[_COMMUNITY_Native Professional Workspace|Native Professional Workspace]]
- [[_COMMUNITY_Reversible AI Assistant|Reversible AI Assistant]]
- [[_COMMUNITY_Unsigned Integer Type|Unsigned Integer Type]]

## God Nodes (most connected - your core abstractions)
1. `EditorStore` - 180 edges
2. `OllamaCreativePlanProvider` - 81 edges
3. `ProjectDocument` - 76 edges
4. `TimelineClip` - 60 edges
5. `ProjectEditorialPlanningTests` - 60 edges
6. `RationalTime` - 55 edges
7. `MediaAsset` - 54 edges
8. `TimelineTests` - 49 edges
9. `Double` - 41 edges
10. `ProjectEditorialRequest` - 38 edges

## Surprising Connections (you probably didn't know these)
- `Manual Multitrack Editor` --semantically_similar_to--> `Conventional Multitrack Timeline`  [INFERRED] [semantically similar]
  README.md → UI_RESEARCH.md
- `16 GB Sequential Inference Strategy` --semantically_similar_to--> `Local Model Memory Budget`  [INFERRED] [semantically similar]
  Documentation/LOCAL_VISION_MODEL_RESEARCH.md → AGENTS.md
- `PlanFixture` --references--> `ProjectDocument`  [EXTRACTED]
  Tests/FramewiseCoreTests/CreativePlanningTests.swift → Sources/FramewiseCore/TimelineModels.swift
- `FixedCreativePlanProvider` --implements--> `CreativePlanProvider`  [EXTRACTED]
  Tests/FramewiseCoreTests/CreativePlanningTests.swift → Sources/FramewiseCore/CreativePlanning.swift
- `FixedCreativePlanProvider` --references--> `LocalAIModel`  [EXTRACTED]
  Tests/FramewiseCoreTests/CreativePlanningTests.swift → Sources/FramewiseCore/CreativePlanning.swift

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Matched GPT and Qwen Workroo Runs** — documentation_workroo_gpt_control, documentation_workroo_qwen3_run, documentation_workroo_qwen2_run [EXTRACTED 1.00]

## Communities (80 total, 29 thin omitted)

### Community 0 - "Narrative Plan Data"
Cohesion: 0.05
Nodes (49): Hashable, LocalAIModelCapabilities, LocalAIPlanningOptions, Sendable, candidateRanks, JSONEncoder, BeatRange, ProjectBrollGrounding (+41 more)

### Community 1 - "Video Audio Composition"
Cohesion: 0.06
Nodes (53): AudioBufferList, AudioStreamBasicDescription, AVAudioMix, AVMutableComposition, AVMutableCompositionTrack, AVVideoComposition, CALayer, CGColor (+45 more)

### Community 2 - "Model Setup and Discovery"
Cohesion: 0.06
Nodes (37): Darwin, Darwin.Mach, MainActor, Self, LocalAISetupController, LocalAISetupError, applicationAlreadyExists, applicationNotFound (+29 more)

### Community 3 - "On-Device Transcription"
Cohesion: 0.06
Nodes (40): AVAsset, AVAssetExportSession, Locale, LocalTranscriptCache, Progress, PreparedEditorialSource, ProjectEditorialMediaPreparer, ProjectEditorialPreparationProgress (+32 more)

### Community 4 - "Project Library and Setup"
Cohesion: 0.07
Nodes (29): App, CryptoKit, Scene, FirstRunSetupView, Bool, String, Void, FramewiseApp (+21 more)

### Community 5 - "Transcript and Filler Parsing"
Cohesion: 0.09
Nodes (21): Character, FillerWordDetector, FillerWordMatch, MeaningfulSpeechDetector, SpeechTranscriptionResult, Bool, Double, Int (+13 more)

### Community 6 - "Narrative Beat Selection"
Cohesion: 0.14
Nodes (16): Decoder, Encoder, LocalAIModelCapabilityProvider, LocalAIPlanningBudget, ProjectEditorialPlanningProvider, beats, OllamaCreativePlanProvider, ProjectEditorialBrollChoice (+8 more)

### Community 7 - "Timeline Editing Commands"
Cohesion: 0.10
Nodes (6): CaptionStyle, Double, ProjectDocument, RGBAColor, String, Void

### Community 8 - "Plan Encoding Fields"
Cohesion: 0.05
Nodes (44): CodingKey, CodingKeys, approximateDurationSeconds, capabilities, captionID, closingBeatIDs, creativeBrief, endSeconds (+36 more)

### Community 9 - "Editor Store and Inspector"
Cohesion: 0.07
Nodes (15): AudioMeterState, FCPXMLExportReport, Float, NSKeyValueObservation, EditorStore, Any, Caption, Int (+7 more)

### Community 10 - "Media Browser Relinking"
Cohesion: 0.18
Nodes (7): MediaAsset, ProjectDocument, RationalTime, Date, Int, TimelineClip, TimelineTests

### Community 11 - "Timeline Viewer Gestures"
Cohesion: 0.14
Nodes (31): AudioMeterReading, AVKit, CGPoint, CGRect, Gesture, PreferenceKey, AudioMeterView, ClipBlock (+23 more)

### Community 12 - "Conversational Assistant"
Cohesion: 0.12
Nodes (21): EditorialQualityPreset, Equatable, ColorPaletteRow, CreativeAssistantMessage, CreativeAssistantPanel, CreativeAssistantSession, Role, assistant (+13 more)

### Community 13 - "Timeline Project Models"
Cohesion: 0.14
Nodes (20): Identifiable, Caption, CaptionStyle, ColorAdjustment, Kind, audio, captions, titles (+12 more)

### Community 14 - "Core Image Rendering"
Cohesion: 0.10
Nodes (25): AVAsynchronousVideoCompositionRequest, AVVideoCompositing, AVVideoCompositionInstructionProtocol, AVVideoCompositionRenderContext, CIImage, CMPersistentTrackID, CoreImage, CoreVideo (+17 more)

### Community 15 - "Ollama Planner"
Cohesion: 0.11
Nodes (18): escaping, HTTPURLResponse, OllamaProviderError, emptyResponse, httpStatus, invalidHTTPResponse, invalidPlanResponse, localEndpointRequired (+10 more)

### Community 16 - "Timeline Validation"
Cohesion: 0.09
Nodes (25): ProjectRepository, URL, TimelineError, clipCollision, clipTrackKindMismatch, invalidCaption, invalidCaptionStyle, invalidClipDuration (+17 more)

### Community 17 - "Creative Planning API"
Cohesion: 0.14
Nodes (29): Codable, Decodable, Encodable, ChatMessage, ChatResponse, CreativePlanContextBuilder, CreativePlanProvider, NarrativeAnchorPosition (+21 more)

### Community 18 - "AppKit View Support"
Cohesion: 0.10
Nodes (19): AVPlayer, AVPlayerView, CGFloat, Context, NSCoder, NSCursor, NSEvent, NSPoint (+11 more)

### Community 19 - "Transcript Filler Review"
Cohesion: 0.12
Nodes (14): FillerWordMatch, SilenceRegion, ClipFadeTarget, audio, video, FillerWordCutSuggestion, PendingProjectAction, closeProject (+6 more)

### Community 20 - "FCPXML Export"
Cohesion: 0.15
Nodes (16): FCPXMLExporter, FCPXMLExportError, invalidDestination, invalidXML, missingSequenceDimensions, noVideoClips, overlappingClipsOnTrack, FCPXMLExportReport (+8 more)

### Community 21 - "Plan Compilation"
Cohesion: 0.18
Nodes (19): ColorAdjustment, clips, CreativeEditPlanCompiler, CreativePlanValidationError, clipNotAllowed, emptyPlan, incompatibleClip, invalidIntent (+11 more)

### Community 23 - "SRT Caption Handling"
Cohesion: 0.13
Nodes (12): Int32, SRTError, invalidRange, invalidTimestamp, malformedBlock, SRTParser, Int64, String (+4 more)

### Community 24 - "Deterministic Edit Engine"
Cohesion: 0.21
Nodes (5): EditEngine, Int64, Range, Set, TranscriptAssemblyPassage

### Community 25 - "Loudness Processing"
Cohesion: 0.14
Nodes (17): AudioToolbox, AVFoundation, CoreMedia, GateBlock, LoudnessAnalysisError, clipTooShort, invalidRange, noAudibleSignal (+9 more)

### Community 26 - "Media Import and Preparation"
Cohesion: 0.15
Nodes (6): RationalTime, MediaAsset, Task, TimelineClip, TimelineTrack, SpeechTranscriptionEngine

### Community 27 - "UUID"
Cohesion: 0.14
Nodes (5): ClipTrimEdge, end, start, Int64, UUID

### Community 28 - "Program Seek and Trim"
Cohesion: 0.26
Nodes (7): CreativeEditOperation, CreativeEditPlan, CreativePlanningTests, FixedCreativePlanProvider, PlanFixture, String, UUID

### Community 29 - "Controlled Workroo Retest"
Cohesion: 0.15
Nodes (18): EditEngine, FramewiseCore, OllamaCreativePlanProvider, ProjectBrollGrounding, Versioned Project Document, ProjectEditorialPlanCompiler, Recovery Checkpoint, ProjectEditorialRuntimeOptimizer (+10 more)

### Community 30 - "Workroo Benchmark Results"
Cohesion: 0.25
Nodes (8): assets, ProjectMediaVisionAnalyzer, Data, Double, Int, Set, String, UUID

### Community 31 - "Platform and Model Setup"
Cohesion: 0.16
Nodes (10): AppKit, CoreGraphics, ImageIO, Observation, Security, UTType, ProjectThumbnailRenderer, SwiftUI (+2 more)

### Community 32 - "Plan Context Builder"
Cohesion: 0.25
Nodes (10): Range, CreativePlanCaptionContext, CreativePlanClipContext, CreativePlanRequest, OllamaPullProgress, Caption, Double, FrameRate (+2 more)

### Community 33 - "Project-Wide Editing Architecture"
Cohesion: 0.14
Nodes (15): Local Model Memory Budget, Workroo Editorial Acceptance, 16 GB Sequential Inference Strategy, Apple Vision Classification Baseline, Gemma 3 Vision 4B, Larger-Memory Optional Model Strategy, Measured Model Support Gate, MLX Swift VLM Support (+7 more)

### Community 34 - "Silence Detection Configuration"
Cohesion: 0.17
Nodes (12): SilenceDetectionError, invalidRange, invalidSettings, noAudioTrack, sampleReadFailed, SilenceDetectionSettings, SilenceDetector, Bool (+4 more)

### Community 35 - "Timeline Filmstrip"
Cohesion: 0.25
Nodes (5): ClosedRange, Biquad, Double, Int, TimelineRulerScale

### Community 36 - "Editorial Plan Validation"
Cohesion: 0.14
Nodes (14): ProjectEditorialPlanError, emptyBrief, invalidBroll, invalidPrimaryAsset, lowConfidenceTranscriptBeats, missingPrimaryAsset, missingTranscript, noDialogueAudio (+6 more)

### Community 37 - "Ollama Provider Tests"
Cohesion: 0.23
Nodes (6): invalidRequest, MockOllamaURLProtocol, Bool, Data, URLRequest, URLProtocol

### Community 38 - "Timeline Filmstrip"
Cohesion: 0.29
Nodes (8): NSImage, CGImage, Int, String, TimelineFilmstrip, TimelineThumbnailFrame, TimelineThumbnailRepository, TimelineThumbnailRequest

### Community 39 - "Panel Visibility State"
Cohesion: 0.17
Nodes (9): Binding, Bool, WorkspaceRightPanel, assistant, hidden, inspector, CGFloat, String (+1 more)

### Community 40 - "Inspector Tabs"
Cohesion: 0.17
Nodes (12): CaseIterable, ViewerLayoutMode, compare, program, source, InspectorTab, audio, clip (+4 more)

### Community 41 - "Timeline Test Fixtures"
Cohesion: 0.21
Nodes (4): CMTime, UInt64, Data, T

### Community 42 - "Visual Suggestion Cache Errors"
Cohesion: 0.18
Nodes (11): Error, LocalizedError, ColorCompositorError, invalidRequest, ProjectRepositoryError, unsupportedSchema, ProjectVisualSuggestionCacheError, invalidSuggestion (+3 more)

### Community 43 - "Core Regression Tests"
Cohesion: 0.30
Nodes (5): Foundation, FramewiseCore, Testing, ModelList, XCTest

### Community 45 - "Audio Waveform Analysis"
Cohesion: 0.27
Nodes (9): Float, Int, String, URL, WaveformRepository, WaveformServiceError, invalidDuration, noAudioTrack (+1 more)

### Community 46 - "Project Recovery Store"
Cohesion: 0.39
Nodes (3): FileManager, ProjectRecoveryRepository, URL

### Community 47 - "Audio Meter Inspector"
Cohesion: 0.25
Nodes (4): Content, InspectorPanel, MediaAsset, TimelineClip

### Community 48 - "Vision Model Research"
Cohesion: 0.33
Nodes (6): Local Visual Models for Framewise, Apple Vision Framework Documentation, MLX Swift Supported-Model Registry, MLX Swift MLXVLM README, Qwen3-VL Technical Report, SmolVLM Paper

### Community 49 - "Timeline Silence Regions"
Cohesion: 0.40
Nodes (4): SilenceRegion, Int64, Range, UUID

### Community 50 - "Editorial Preparation Errors"
Cohesion: 0.40
Nodes (5): ProjectEditorialPreparationError, languageNotInstalled, noAvailableSpeechLanguage, noRecognizedSpeech, noVideoSources

### Community 51 - "Core Editor Architecture"
Cohesion: 0.67
Nodes (3): Multitrack Timeline Editing, Shared Preview and Export Composition, On-device Speech Transcription

### Community 52 - "Visual Evidence Review"
Cohesion: 0.67
Nodes (3): Deterministic AVFoundation Frame Sampler, Provenance-Bearing Unverified Visual Suggestion, Advisory Visual Review and Deterministic Gate

## Knowledge Gaps
- **164 isolated node(s):** `UTType`, `CoreImage`, `CoreVideo`, `invalidRequest`, `invalidDestination` (+159 more)
  These have ≤1 connection - possible missing edges or undocumented components.
- **29 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `EditorStore` connect `Editor Store and Inspector` to `Plan Context Builder`, `Narrative Plan Data`, `On-Device Transcription`, `Project Library and Setup`, `Timeline Editing Commands`, `Panel Visibility State`, `Timeline Viewer Gestures`, `Workspace Commands`, `Conversational Assistant`, `Audio Meter Inspector`, `Transcript Filler Review`, `Project Load and Save`, `Media Import and Preparation`, `UUID`?**
  _High betweenness centrality (0.148) - this node is a cross-community bridge._
- **Why does `Foundation` connect `Core Regression Tests` to `Narrative Plan Data`, `Video Audio Composition`, `Model Setup and Discovery`, `On-Device Transcription`, `Project Library and Setup`, `Timeline Filmstrip`, `Transcript and Filler Parsing`, `Visual Suggestion Cache Errors`, `Timeline Project Models`, `Core Image Rendering`, `Project Recovery Store`, `Creative Planning API`, `FCPXML Export`, `SRT Caption Handling`, `Loudness Processing`, `Platform and Model Setup`?**
  _High betweenness centrality (0.053) - this node is a cross-community bridge._
- **Why does `FrameRate` connect `SRT Caption Handling` to `Narrative Plan Data`, `Video Audio Composition`, `Transcript and Filler Parsing`, `Media Browser Relinking`, `Timeline Project Models`, `Core Image Rendering`, `Timeline Silence Regions`, `Creative Planning API`, `Deterministic Edit Engine`, `Workroo Benchmark Results`?**
  _High betweenness centrality (0.049) - this node is a cross-community bridge._
- **Are the 28 inferred relationships involving `OllamaCreativePlanProvider` (e.g. with `CreativeAssistantPanel` and `LocalAISetupController`) actually correct?**
  _`OllamaCreativePlanProvider` has 28 INFERRED edges - model-reasoned connections that need verification._
- **Are the 32 inferred relationships involving `ProjectDocument` (e.g. with `.colorAdjustmentRejectsValuesOutsideEditorRanges()` and `.crossDissolveOverlapsLinkedPictureAndAudioWithoutChangingSequenceEnd()`) actually correct?**
  _`ProjectDocument` has 32 INFERRED edges - model-reasoned connections that need verification._
- **What connects `UTType`, `CoreImage`, `CoreVideo` to the rest of the system?**
  _172 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Narrative Plan Data` be split into smaller, more focused modules?**
  _Cohesion score 0.05474613686534217 - nodes in this community are weakly interconnected._