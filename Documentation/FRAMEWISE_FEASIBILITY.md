# Framewise fundamental feasibility experiment

**Date:** 1 December 2026
**Scope:** Diagnostic-only; production editing code was not changed for this experiment.

## Result

The experiment shows that a more capable editorial reasoner can make a materially better high-level cut than the installed Gemma 12B model when both receive the same small evidence packet and the same constrained editing interface. The stronger control added the immediately preceding setup passage and selected a contextually relevant monitor shot; the deterministic compiler, project validator, and renderer preserved that decision.

This does **not** establish that Framewise can yet produce a commercial-quality documentary. Both cuts still open on awkward automatic transcript text. The captions visibly reproduce recognition errors, there is no human-verified transcript, and most of each export remains the same two-person interview. The evidence is therefore consistent with **both** weak local editorial judgement and poor speech evidence. It does not support a model-only explanation or an architecture-only explanation.

The local 12B model produced a technically valid 82.36-second cut and a thematically appropriate ending, but it started on the context-dependent “So replacing…” passage even though B035 was selectable and available as neighboring context. It also proposed no B-roll and chose to retain that opening during review. The in-session GPT-6 control selected B035 before B036, then followed the trust-to-product-benefit arc and placed S008 over the live-platform passage. Its opening was still not clean: B035 begins “Yeah, if you…”.

## Method

- Reused the same Workroo project, 12/12 cached transcript sources, 366 timed cues, cached visual analysis, creative brief, eight selectable transcript passages, two footage candidates, candidate IDs, and tool schemas for both decision makers. No source audio or video was sent outside the Mac. GPT received text evidence only; no paid API call was made.
- The compact editing surface exposed `make_rough_cut`, `add_cutaway`, and `review_decision`. The fixed packet acted as the result of project inspection and footage search, avoiding a long exploratory loop. This tests editorial decisions and execution, not whether a model autonomously discovers when to search.
- Both plans went through `ProjectEditorialPlanCompiler`, `EditEngine.validate`, project save, and `VideoExporter` at 1280×720 / 25 fps. Each draft received one inspection/review decision; no correction loop or retry was run.
- The media descriptions were manually written from one inspected representative still per segment. They describe only those stills, not full moving shots. S008 shows a monitor/browser interface with unreadable text; S021 shows a person using a phone at a desk with a keyboard, calculator, and monitors. Neither inspected still depicts brake repair.
- Speech was **not** manually verified against source audio. The selected captions came from cached Apple Speech. A cached Qwen2 transcript is a second automatic hypothesis, not ground truth: for the incident, it says “brake pads to be replaced” and “as soon as I rang her,” while Apple Speech says “brake test” and “as soon as I ran her.” This disagreement confirms uncertainty; it does not establish which wording is correct.

## Matched decisions and rendered results

| Measure | Gemma 12B local | GPT-6 in-session control |
| --- | --- | --- |
| Model settings | `gemma4:12b-it-qat`; context 12,288; temperature 0; thinking off | In-session reasoning; no separate API/model telemetry |
| Selected order | B036 → B042 → B008 → B010 → B015 → B045 → B056 | B035 → B036 → B042 → B008 → B010 → B045 → B056 |
| Opening | Starts “So replacing the brake pad…” without setup | Adds B035 setup, but it starts “Yeah, if you…” and remains awkward |
| Conclusion | B056; ends on the good-mechanic thought | B056; ends on the same complete good-mechanic thought |
| Cutaways | 0; did not call `add_cutaway` | 1; S008 over B008, browser-on-monitor while describing a live platform |
| Captions | 45, from unverified Apple Speech | 45, from the same unverified Apple Speech |
| Compiled duration | 82.36 s | 85.04 s |
| Export | 1280×720 H.264 / AAC; 72,126,216 bytes | 1280×720 H.264 / AAC; 74,410,179 bytes |
| Full decode | Passed | Passed |

The contact sheets were visually inspected. The Gemma export remains on the interview throughout. The GPT cutaway is a short, contextually relevant browser/monitor shot; its text is illegible, so it supports the idea of digital access but not a factual claim about a particular repair. The GPT cut improves the story order and visual variety, but it is still a rough edit rather than a polished short documentary. No title was added. Neither export received a human listening pass, so spoken accuracy, audio continuity, and mix quality remain unscored. The 85-second diagnostic had no duration target; duration compliance was intentionally not measured.

The GPT control's single review decision was `retain`: within the eight selectable IDs it could not repair the transcript or promote the adjacent B034/B037 context into the sequence without changing the fixed candidate contract. The opening and transcript limitations therefore remain explicit review issues, not claimed fixes.

## Diagnostic traces

### Gemma

The rough-cut tool selected B036 first and omitted B035. The review call returned `review_decision: retain` despite B035 being an available selectable ID and its transcript being supplied beside B036. The review had one call and no retry. Its draft-inspection packet marked B036 `possibleIncompleteOpening: false`, a limitation of the cached FramewiseCore build used by this isolated runner; the raw passage text still visibly begins with a dependent “So replacing…”. The model also described the mechanic feeling like a “thief” in its plan summary, drawing on neighboring B037 context that it did not actually select into the timeline. That is a mismatch between its summary and its edit.

No cutaway was proposed, so retrieval, relevance validation, compilation, and rendering did not cause Gemma’s zero-B-roll result. The matched control selected S008, and the unchanged validator/compiler/renderer accepted and displayed it. This isolates the omission to the local model’s editorial choice in this packet.

### GPT-6 control

The plan selected the cause, reaction, motivation, customer-visibility features, service history, and conclusion in a more useful sequence. It avoided adding B015, a repetitive and awkwardly transcribed outcome passage. It placed S008 only over the live-platform section and used a rationale within the production validator’s 180-character limit. One initial control attempt was rejected because its rationale exceeded that limit; shortening the rationale required no model request, and the corrected plan compiled. The production relevance gate was kept intact.

The control’s opening still fails a strict “strong opening” test because the best supplied opening passage starts mid-thought. The compiler cannot repair that transcript and did not insert extra words.

## Timing and memory

| Measurement | Result |
| --- | ---: |
| Gemma request count | 2: 1 rough-cut request, 1 review request |
| Gemma retries | 0 |
| Gemma review call | 19.25 s; 5,412 prompt tokens; 34 generated tokens |
| Gemma planning call | Plan and choices were saved, but timing/token telemetry was lost when the first diagnostic wrapper stopped at a compiler precondition before writing metrics. It was not repeated. |
| Gemma compile/export | 27.19 s for the saved plan after fixing the sandbox’s `primaryAssetID` precondition; export duration 82.36 s |
| Gemma peak sampled Ollama runner RSS | 8,464.5 MiB during the recorded review request; the failed first wrapper did not preserve its own sampler, so this may understate the total run peak |
| Minimum sampled free memory during the recorded review | 123.0 MiB; 0.5-second `vm_stat` samples on a 16 GB Mac |
| Memory after `ollama stop` | 69% system free, versus 47% before model loading |
| GPT compile/export | 26.62 s; no separate model/API time or memory telemetry is available for in-session reasoning |

The 12B model ran locally, but at 12,288 context it left almost no sampled free pages. This is evidence of technical compatibility, not comfortable 16 GB headroom for concurrent editing and media analysis. The runner was stopped after measurement and is unloaded.

## What the experiment establishes

1. **Editorial judgement matters.** Gemma omitted available opening context, retained the opening on review, and chose no cutaway. The stronger in-session control made better selections with the same brief and tools.
2. **The speech evidence is also inadequate.** Apple Speech’s error-prone wording is visible in the export, and another cached recognizer disagrees. Without a human reference, no caption-accuracy score or definitive transcript correction is justified. Both models are constrained by this input.
3. **The deterministic execution path is not the primary failure in this experiment.** It preserved both ordered plans, linked dialogue, captions, and the one valid contextual overlay. The local model simply did not request that overlay.
4. **The test is a limited ceiling check, not a full production-agent benchmark.** Candidate inspection and footage discovery were precomputed into one bounded packet; only the editing/review decisions were model-driven. It cannot measure autonomous search, varied genres, movement inside cutaway clips, audio quality, or the best possible edit from all Workroo footage.
5. **Commercial readiness and 16 GB autonomous quality remain unproven.** A stronger reasoner improved the edit but did not make it audience-ready; the 12B model also consumed most available memory in this measured configuration.

## Recommendation

Do not add another orchestration layer based on this result. First secure a short, human-verified transcript for the opening and two story transitions, then expose complete adjacent passages as selectable—not context-only—IDs. Repeat only a small matched decision test on that evidence before spending on another model or doing a full documentary run. Keep the deterministic compiler and source protection. For the 16 GB tier, do not promise fully autonomous professional edits with the current Gemma 12B configuration; retain review and transcript correction in the workflow. Higher-memory support is plausible, but this experiment does not show that more RAM alone guarantees better editorial quality.

No new models were downloaded. Graphify was not refreshed. The full regression suite was not run because this diagnostic made no production change; the Swift sandbox compiled, Python runner passed syntax compilation, and both rendered files fully decoded.

## Artifacts

- Diagnostic source, evidence, plans, review decisions, and contact sheets: `Diagnostics/FramewiseFeasibility/`
- Reused source project: `build/FramewiseWorkrooReviewCorrectionGemma12B.frameproj`
- Rendered outputs (kept in ignored `build/`, not added to Git): `build/FramewiseFeasibility_gemma4-12b-it-qat.mov` and `build/FramewiseFeasibility_GPT-6-Luna-diagnostic-control.mov`
- Rendered project snapshots and inspection JSON are adjacent `.frameproj` and `.draft.json` files under `build/`.
