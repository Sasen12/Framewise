# Framewise current capabilities and gaps

**Reviewed:** 5 December 2026
**Checkout:** `codex/agentic-editing-experiment`; selected-frame inspection, paired source/Program comparison, frame-question preflight, deterministic cut-boundary sampling, and bounded audio-settings context are implemented and documented in `guide.md`.
**Basis:** source, README, architecture notes, development handoff and benchmark records, plus 5 December production-path visual checks and focused arm64 Mentor tests. The latest cut- and audio-specific paths are test-verified but have not received live model interactions; none of this establishes broader visual judgement, direct audio understanding or editorial reliability.

## Executive summary

Framewise is a native macOS editor with a substantial manual editing workflow and optional on-device AI. It can import referenced media, assemble and edit a multitrack timeline, preview the edit, save a project and render a movie. Its AI can prepare transcript-backed editing proposals and the user can review and apply them.

The key gap is creative reliability. Framewise can produce a valid export from a natural-language brief, but current local models and evidence do not reliably produce a coherent, correctly transcribed, visually varied, customer-ready video. Treat autonomous editing as experimental. The manual editor is the dependable part of the product today.

## What the app can do now

### Projects and media

- Create, browse, open and save native `.frameproj` projects. The project stores edit instructions and media references; normal editing does not alter original source files.
- Choose a default project folder. The first-run setup can also configure optional local AI, and can be skipped so the user can edit manually.
- Import media with background metadata loading; show missing media and relink it while preserving asset identity and checking that the replacement is long enough for existing edits.
- Recover the most recent unsaved project checkpoint after a restart. Recovery is one latest checkpoint, not a version-history system.
- Reopen supported schema-1 project files. A future project-format schema needs an explicit migration before older projects can be accepted.

### Manual editing and playback

- Work in six distinct screens: Media, Cut, Edit, Color, Audio and Deliver. They are task-specific Framewise workspaces informed by Resolve; they are not a one-to-one reproduction of Resolve.
- Edit a multitrack timeline with clip move and drag/drop, edge trimming, snapping, zooming, ruler scrubbing, split/delete, linked source video/audio, B-roll overlays, titles, captions and named markers.
- Use undoable edits and familiar shortcuts including Space playback, left/right frame stepping, Command-B split and Delete.
- Choose **No Scroll**, **Page Scroll** (default) or **Smooth Scroll** for playback-follow. This is in the Free feature set. The three modes were exercised on a disposable Workroo timeline with 4K source footage. Focused tests passed. Manual horizontal scrolling was not separately verified in that pass.
- Select a caption in the Program preview to select the corresponding caption on the timeline. This interaction was previously exercised in the running app.

### Picture, titles and captions

- Adjust clip scale, position, crop, opacity, exposure, contrast and saturation.
- Apply four color wheels (Lift, Gamma, Gain and Offset) and luminance adjustments. A waveform-style scope and compact shot filmstrip are present in the Color workspace; a live Lift change was verified against the viewer.
- Create and style titles and captions, including font, size, foreground color, optional backplate color/visibility and title position. Captions can be burned into the export and also written as an SRT sidecar.
- Preview and export share the composition/effect pipeline for supported transforms, fades, captions, titles and color adjustments. Color preview/export parity has focused regression coverage.

### Audio

- Show cached waveform peaks, mute or hide tracks, adjust per-clip gain and fades, and apply video/audio crossfades supported by the composition.
- Analyze integrated loudness for mono/stereo source clips and apply a saved normalization gain in preview/export. Detect quiet pauses as review candidates and ripple-cut selected pauses across tracks.
- Use the Audio workspace's vertical mixer, EQ/compressor sections and live playback meters. EQ/compressor and meter parity have focused test coverage.
- The displayed overall readout is the highest individual track peak, not a true post-sum master meter. True-peak limiting is not implemented.

### Local AI and transcription

- Use optional local Ollama models for general editing guidance and for selected-clip or project editing proposals. The provider discovers installed models; setup detects system memory, offers model recommendations and download sizes, can reuse compatible installed models, asks before a model download, and can be skipped.
- Once configured, model inference is local. Source media, raw frames and audio are processed on-device; the model receives bounded text and derived visual evidence.
- Choose Fast, Balanced or Maximum Quality planning budgets. The app includes hardware-aware recommendations, but higher-memory configurations have not been benchmarked here.
- On the 16 GB development Mac, `qwen3.5:4b-q4_K_M` (3.3 GB download) is installed. Live testing has confirmed selected-clip Program inspection and one paired source/Program comparison through the production Ask path. Inference ran locally. Earlier spot sampling while loaded showed about 149 MiB of free pages at a 9,216-token context; after stopping Ollama, free pages returned to about 1.8 GiB. These are not peak-memory measurements, and the loaded state leaves limited headroom with the current background workload.
- Use Apple SpeechAnalyzer to create timed, editable transcript/caption drafts; import/export SRT; search cues; correct caption text; seek to a cue; and ripple-delete supported filler words when word-level timing is available.
- Use the local Mentor's advice-only Ask mode for general editing guidance. Its bounded verified-help catalog supplies relevant shipped shortcuts, controls and caveats for common questions (including split, ripple cut, cross dissolve, basic color and audio). It explicitly distinguishes Framewise's undoable ripple-cut operation from a general-purpose ripple-trim tool and documents that the audio peak display is not a summed true-peak meter. This is factual grounding for app-specific answers, not proof that every model answer is correct.
- The resizable Mentor panel is available from the persistent workspace dock in Media, Cut, Color, Audio and Deliver, and from the existing Edit right dock. The ⌘⌥3 View command toggles it in every workspace. Its current workspace is included in the local request context, and its Ask starter prompts adapt to the workspace. Model discovery is cached per Mentor session; users can still refresh installed models explicitly.
- The project-aware Mentor receives a bounded, path-free text snapshot when the user's entitlement permits it: project/sequence summary, actual playhead focus and workspace, context mode, selected clip/media/title/caption, nearby timeline clips, captions and titles, stored color/audio/fade settings, audio-track gain/pan/EQ/compressor/mute/solo, imported media names and cached sparse Apple Vision labels. If Program playback is active when the user sends a question, the snapshot also includes per-track peak/RMS dBFS readings captured at that time; they are not a summed master-bus or true-peak measurement. Context truncation is line-bounded and explicitly disclosed.
- In selected-clip Ask scope, the Mentor samples up to three small, timestamped frames from the selected clip's visible timeline range using Framewise's preview/export compositor. With a vision-capable selected Ollama chat model, these are attached rendered Program images, including supported grading, transforms, visible video layers, titles and captions. If the selected chat model is text-only, an already-installed separate vision model may inspect those frames first; models load sequentially and only derived text observations reach the chat model. Project-wide footage is not attached automatically, raw audio is never attached, and stills do not prove continuous motion. Render failure, unsupported vision or insufficient context falls back to text-only advice with a limitation disclosed. A regression test confirms rendered frame pixels include the tested grade, transform, title and caption. A live Qwen 3.5 answer described the visible interview scene; a separate live test confirmed that an unselected visual question now remains in the input and does not trigger inference. Exact caption transcription and general visual judgement remain unverified.
- When new frame images accompany an Ask request, the provider omits prior assistant replies from that request while retaining user questions. This prevents a previous source-only description from being reused as if it described current Program frames. The current request labels each frame's origin and source or timeline time.
- For explicit source-versus-Program questions, the Mentor can attach one matched source still and one rendered Program still from the selected video clip. Framewise adds a bounded 64-bin luma summary (mean, p05/p95 levels, near-black/near-white shares and signed Program-minus-source deltas). If no video clip is selected, a deterministic preflight keeps the question and asks for a selection rather than spending an inference call without images. This is not a reliable grade verdict: the live Qwen answer correctly reported a brighter Program with a positive mean-luma delta, but then volunteered an unrequested recommendation to reduce brightness to an unspecified target.
- Cut and transition questions now use a deterministic nearby-edit finder for hard cuts, visible picture-layer changes, overlapping video fades/dissolves and clip fades. The production path asks the shared preview/export compositor for up to three exact Program frames around that edit and supplies its type/duration, nearby clip labels, up to five caption cues (marked as fallible automatic text), saved audio settings, and playback peak/RMS snapshots only if captured while playing. No raw audio is attached, the meter values are not cut-specific, and stills do not prove continuous motion. The focused 24-test arm64 run passed; this cut-specific path has not yet had a live model interaction.
- The existing per-track playback peak/RMS snapshot is point-in-time data, not a summed master/true-peak analysis. Framewise has not established a cut-specific loudness, clipping or continuity measurement, and no claim of direct audio understanding is supported. Clickable reversible previews of Mentor recommendations also remain unimplemented.
- Audio-focused Ask requests now receive a compact snapshot of saved integrated LUFS/normalization, nearby clip and track gain, pan, EQ, compression, fades, mute/solo, and playback-only per-track peak/RMS readings. LUFS is tied to the range used during the last Analyze & Normalize action; that range is not saved separately, so it may be stale after trimming. The context distinguishes those stored source measurements from point-in-time preview meters and export true peak, and says that no raw audio or continuous listening, frequency or waveform-quiet analysis is attached. Audio-only edit-boundary questions do not require visual-frame preflight. This path was covered by the focused 26-test Mentor suite but has not been tested with a live model response; the Mentor still cannot hear or directly assess audio quality.
- Ask context now respects the selected scope: Project can use the bounded project summary; Clip includes only the selected passage, linked picture/sound, directly overlapping captions/titles, source labels and up to six nearby picture clips for continuity. With no timeline clip selected, Clip scope does not fall back to the full project catalogue. The active playhead stays separate from the selected clip range.
- Mentor project context and recent conversation history are now capped according to the chosen model's effective context budget, keeping the current evidence from being crowded out by older chat on smaller local models.
- The production project-edit route supports a bounded tool-agent path for compatible models and a structured-planner fallback. It can gather transcript/footage evidence, generate a reviewable plan, consider supporting footage and apply a validated plan as an undoable project edit. The README now describes the shared production/benchmark dispatcher accurately; both routes remain editorially experimental.

### Transcript evidence

- A human-corrected comparison was possible only for the user's non-overlapping conclusion excerpt (480–526 seconds, 152 words): Apple Speech en-AU scored 43 word edits (28.3%) in 0.78 seconds; the already-installed whisper.cpp small.en scored 24 (15.8%) in 2.32 seconds. This single excerpt supports further Whisper evaluation, not a general accuracy claim. The overlapping incident/transition excerpts disagree near B041 and were excluded. Human word timestamps are unavailable, so timestamp accuracy was not measured.
- Apple Speech remains the production path because it is integrated, was faster on these runs and returns timing. Whisper is not integrated; no model was downloaded. The offline review page exports source-range metadata in v2, but it is not an in-app transcript correction importer and does not update the caption or mentor pipeline. The original correction JSON was preserved.

### Export and interchange

- Render a QuickTime movie at the project's frame rate, with title/caption burn-in and an SRT sidecar. Export shows progress and can continue while rendering.
- Export supported timeline structures to FCPXML 1.10.
- A complete 4K single-clip render and a full decode were measured previously. That is not proof that every long, complex multitrack project will export correctly or efficiently.

## What is present but not yet dependable or complete

| Area | Current boundary |
|---|---|
| AI editorial quality | It can make a draft, but it does not reliably meet the brief's story, runtime, opening, pacing or coverage requirements. A human must review it. |
| Workroo benchmark | Latest matched Gemma 12B production run: 9 model requests, 8 editing-tool calls; 177.09 s model time, 201.28 s agent time, 33.28 s render, 234.94 s import-to-export. It rendered a 91.12 s draft against a 120–180 s request, with one cutaway and 53 caption cues. The opening still began mid-thought (“So replacing the brake pad…”), captions retained garbled transcript wording, and the result was recorded as an editorial failure despite decoding successfully. |
| Model memory | In that run, the sampled Ollama runner peaked at 8,283.6 MiB and the sampled minimum system-free estimate was 11%; these are process/sampler readings, not OS unified-memory high-water marks. This is technically runnable on the tested 16 GB Mac but leaves little comfortable headroom. 24/32/64 GB support is not measured compatibility yet. |
| Speech accuracy | Apple SpeechAnalyzer produces editable timestamps, not verified ground truth. The Workroo transcript contains errors and incomplete thoughts. There is no established accuracy score from a human-verified reference in the benchmark. Never treat the generated transcript as guaranteed correct. |
| Visual selection | Framewise samples video frames and uses labels/derived evidence; this does not guarantee that every suitable shot is found or that every selected shot is appropriate. B-roll survives the pipeline, but coverage and relevance vary. |
| Genre generalization | The architecture is intended to support interviews, tutorials, travel, ads, events, gaming and silent footage, but the benchmark record is concentrated on Workroo interview footage. Broad genre quality has not been demonstrated. |
| Color | The Color workspace has actual grading wheels and a waveform scope, but not a full Resolve-class grading suite: curves, LUT workflow, RGB parade, vectorscope, histogram, HDR/wide-color and raw-camera controls are not established. |
| Audio | EQ/compression and track controls exist, but Framewise is not a full Fairlight-style console. The master display is not post-sum; true peak, bus routing and mastering-grade limiting are absent. |
| Deliver | The current export UI is chiefly a Highest Quality QuickTime workflow. It does not expose a broad codec/resolution/delivery-preset matrix or a mature render queue. |
| Free/Pro | A capability policy exists, and some AI paths consult it. Public Beta currently unlocks implemented features. There is no completed paid licensing, checkout, payment, or production entitlement refresh, and some proposed Pro feature gates are not connected to every surface. |
| Release polish | This is a development checkout, not evidence of a signed/notarized customer release. The custom Dock logo and launch banner were deferred while the in-app workspace is prioritized. |

## Intended direction that is not achieved yet

The long-term product goal is that a user can import ordinary footage, describe a video in informal language, and receive a coherent, editable, professionally structured result locally. That requires Framewise to understand the footage and complete speech, create a narrative, find and position appropriate visual coverage, pace transitions, style captions/titles, balance sound, review the cut, and make targeted corrections while preserving deterministic and reversible edits.

Today, Framewise has pieces of that pipeline, but it cannot promise that complete experience. In particular it cannot yet promise:

- A customer-ready autonomous documentary or a requested runtime without padding or fragmented speech.
- Trustworthy captions without listening or human transcript review.
- Reliable, richly grounded footage search across arbitrary projects and genres.
- Professional color/audio finishing comparable to Resolve.
- Predictable performance for every model, context size and machine-memory tier.
- A paid Free/Pro product with finished licensing and full feature gating.

## Verification snapshot

- Full arm64 Debug regression suite passed **212/212** on 5 December 2026 after selected-frame visual inspection and the generalized no-selection preflight. The run reported zero failures, skips or test-runtime warnings. Result bundle: `build/DerivedDataSmoothTimelineVerify/Logs/Test/Test-Framewise-2026.12.05_00-50-34-+1100.xcresult`. The latest live Qwen test used the production Mentor on a disposable Workroo review copy: with V1 `C0046.MP4` selected, it received three rendered Program frames and described the visible office interview and two seated men. A paired source/Program request previously cited source mean luma 36.1%, Program 43.7%, and a +7.7 percentage-point delta, then made a subjective brightness recommendation that should not be treated as ground truth. With no clip selected, the rebuilt app kept the visual question in the input and showed its preflight without starting inference. The project remained unchanged. Model inference was local; peak memory for this latest run was not measured.
- The sole previously reported test failure was a stale fixture, not a production planner or runtime failure. Replacing caption B002 with an unfinished phrase caused the sentence-aware context builder to join the following caption into that same passage; the scripted tool response still selected B003, which no longer existed. The fixture now puts a realistic pause before the next complete cue, preserving the incomplete-opening review case while keeping the subsequent passage independently selectable. Production code was not changed.
- Production and benchmark project editing share `generateProjectPlanForEditing`: model tool capability selects the bounded agent workflow; models without tool support use the structured planner fallback. The README now describes this accurately. Both production routes remain experimentally unreliable for editorial quality.
- Latest verified implementation milestone is recorded at the top of `guide.md`; the current suite and handoff files include the grounded Mentor and transcript-evidence updates.
- Latest timeline-scroll focused tests: `TimelineScrollBehaviorTests` and `EntitlementTests` passed, and live Page/Smooth/No Scroll checks were performed on a disposable 4K Workroo timeline.
- The best measured story-control result in the benchmark archive was still not accepted as commercially ready; see [WORKROO_BENCHMARK.md](WORKROO_BENCHMARK.md). System and product boundaries are described in [ARCHITECTURE.md](ARCHITECTURE.md), while the current development sequence is in [guide.md](../guide.md).

## Recommended next work

1. Finish hands-on manual editing verification on disposable project copies: horizontal timeline scrolling, import/relink, save/reopen/recovery, audio/video sync, undo, captions/titles and export.
2. Build a source-range-validated in-app human transcript correction loop; confirm reviewed words and timestamps reach both captions and the project-aware mentor without silently changing original speech.
3. Gather more non-overlapping human-verified transcript passages and word-level timing before deciding whether Whisper should replace or supplement Apple Speech.
4. Test common Mentor answers using existing local models; check exact app facts and caveats, then expand its reference catalog based on verified functionality rather than model guesses.
5. Improve Pro context only with measurements the app actually captures; add interactive teaching when it can navigate and highlight a real control and remain advice-only until approval.
6. Measure 4K playback-follow responsiveness and dropped frames on a real timeline; Smooth Scroll is capped at 10 UI updates/sec and no dropped-frame benchmark has been recorded.
7. Keep the editor useful without AI; only expand automation or paid-plan claims after quality, hardware and licensing gates are met.
