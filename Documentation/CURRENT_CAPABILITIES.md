# Framewise current capabilities and gaps

**Reviewed:** 4 December 2026  
**Checkout:** `codex/agentic-editing-experiment` at `6f27158` plus the alpha-readiness work recorded in the current handoff.
**Basis:** source, README, architecture notes, development handoff and benchmark records. This is a source-and-record audit; I did not launch the app or run the full regression suite specifically for this report.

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
- Use Apple SpeechAnalyzer to create timed, editable transcript/caption drafts; import/export SRT; search cues; correct caption text; seek to a cue; and ripple-delete supported filler words when word-level timing is available.
- Use the local Mentor's advice-only Ask mode for general editing guidance. Its bounded verified-help catalog supplies relevant shipped shortcuts, controls and caveats for common questions (including split, ripple cut, cross dissolve, basic color and audio). It explicitly distinguishes Framewise's undoable ripple-cut operation from a general-purpose ripple-trim tool and documents that the audio peak display is not a summed true-peak meter. This is factual grounding for app-specific answers, not proof that every model answer is correct.
- The resizable Mentor panel is available from the persistent workspace dock in Media, Cut, Color, Audio and Deliver, and from the existing Edit right dock. The ⌘⌥3 View command toggles it in every workspace. Its current workspace is included in the local request context, and its Ask starter prompts adapt to the workspace. Model discovery is cached per Mentor session; users can still refresh installed models explicitly.
- The project-aware Mentor receives a bounded, path-free text snapshot when the user's entitlement permits it: project/sequence summary, actual playhead focus and workspace, context mode, selected clip/media/title/caption, nearby timeline clips, captions and titles, stored color/audio/fade settings, audio-track gain/pan/EQ/compressor/mute/solo, imported media names and cached sparse Apple Vision labels. If Program playback is active when the user sends a question, the snapshot also includes per-track peak/RMS dBFS readings captured at that time; they are not a summed master-bus or true-peak measurement. Context truncation is line-bounded and explicitly disclosed.
- In selected-clip Ask scope, the Mentor can additionally inspect up to three small, timestamped frames sampled from that clip's source range. An already-installed vision-capable Ollama chat model can receive the images directly; alternatively, an already-installed separate vision model can provide short text observations before the text model answers. The separate models are run sequentially. Only selected-clip frames are used; project-wide footage is not attached automatically. Samples come from the original source before timeline grading, transitions, titles or overlays, so they cannot establish what the final Program image looks like. The Mentor still does not receive raw audio, live color-scope measurements or a rendered Program frame, and may not claim to hear or review unsampled footage. If no compatible model is available, it falls back to text-only guidance and should disclose the limit.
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

- Full arm64 Debug regression suite passed **204 tests** on 4 December 2026 after selected-clip visual-context changes. Result bundle: `build/DerivedDataSmoothTimelineVerify/Logs/Test/Test-Framewise-2026.12.04_22-50-20-+1100.xcresult`. Focused Mentor and media timeline suites passed. The full result summary reported zero failures and zero runtime warnings. No installed Ollama models were available, so live visual inference was not tested; no model was downloaded. See the latest handoff entry in `guide.md`.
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
