# Workroo autonomous edit benchmark — 1 December 2026

## Matched post-review correction benchmark — 1 December 2026

One run used the production dispatcher, `gemma4:12b-it-qat`, 12,288 context, 14-request/20-tool ceilings, the same Workroo brief, 12 sources, 366 cached transcript cues, 81 passages and 33 visual windows. No model was downloaded or media retranscribed. Gemma made 9 requests and 8 tool calls with 0 invalid calls and 0 repeated-call rejections. Model time was 177.09 seconds, agent time 201.28 seconds, render time 33.28 seconds and import-to-export time 234.94 seconds. The one-second sampler recorded peak Ollama runner RSS 8,283.6 MiB, benchmark process RSS 366.6 MiB, and minimum system-free estimate 11% (226 samples; not OS high-water marks).

The model selected eight passages, automatically considered supporting footage, placed one C0041 workstation cutaway and called `inspect_draft` followed by `review_decision`. It retained the existing selection: no second inspection was needed and B035 was not inserted. The compiled 91.12-second draft contains 17 clips and 53 captions, against a requested 120–180 seconds. The prior run was 83.40 seconds with one cutaway, 9 model requests, 8 tool calls and one invalid call. The new run avoided that invalid tool call but did not repair the incomplete opening.

The exported opening, cutaway and ending frames were visually inspected. The opening still starts “So replacing the brake pad…” without its preceding context; the workstation cutaway is contextually relevant; the good-mechanic ending resolves the trust theme. The transcript contains garbled wording and abrupt transitions, including the service-history passage B046; captions reflect that unverified transcript. No ground-truth caption accuracy or listening/mix assessment is claimed. The result remains an editorial failure despite a successful export. FFmpeg decoded the entire video without errors and the source was reported unchanged.

The component replay independently proved that an explicit `extend B035 before B036` decision changes the real cached Workroo draft and requires reinspection. This full run instead shows the remaining limitation is the model's decision to retain the flawed opening, rather than loss of an accepted edit during compilation. It does not prove all editorial concerns were considered, and the current interface allows only one correction decision. Artifacts: `build/FramewiseWorkrooReviewCorrectionGemma12BRun.log`, `...Metrics.json`, `...Memory1s.jsonl`, `...InputManifest.json`, `.frameproj`, `.mov`, `.srt`, and `build/FramewiseWorkrooReviewCorrection{Open,Cutaway,End}.jpg`.

## Production orchestration integration — matched Gemma run — 1 December 2026

This run used the same user-facing generation dispatcher now called by `InspectorPanel` and the benchmark harness. It selected the tool-agent route for `gemma4:12b-it-qat`; the structured planner remains the fallback for models without reported tool support. Inputs and inference settings matched the preceding Gemma run: same Workroo brief and 12 sources, cached media evidence (12/12 transcript caches, 366 cues, 81 passages, 33 visual windows), 12,288-token context, 14-request/20-tool ceilings and bounded output. No models were downloaded, footage was not reanalysed, and the source project/media were not changed.

| Measure | Previous matched run | Production orchestration run |
| --- | ---: | ---: |
| Model requests / editing-tool calls | 8 / 7 | 9 / 8 |
| Invalid / repeated tool calls | 2 / 0 | 1 / 0 |
| Model time / agent planning / render | 100.99 / 105.37 / 24.07 s | 213.19 / 232.60 / 30.81 s |
| Raw import-to-export | 129.87 s | 263.83 s |
| Selected passages / compiled duration | 6 / 65.68 s | 7 / 83.40 s |
| Cutaways / burned-in captions | 0 / 37 | 1 / 48 |
| Peak sampled Ollama runner RSS / minimum sampled free memory | 8,619.2 MiB / 11% | 8,144.1 MiB / 7% |
| Export | 3840×2160 H.264/25 fps, AAC stereo/48 kHz; 190.9 MiB | 3840×2160 H.264/25 fps, AAC stereo/48 kHz; 242,116,484 bytes |
| Full decode | Passed | Passed |

The automatic post-cut footage shortlist was delivered to Gemma without a search request. It included the candidate selected as S021/C0041 over B042; the choice passed production relevance validation, was compiled on V2 over the paired interview audio, and is visible in the exported frame. The actual cutaway shows a person using a workstation/browser and supports the surrounding discussion about building trust and a service solution. This closes the former discovery → candidate delivery → model selection → validation → compile → render gap for a real customer-facing edit path. The shortlist does not force irrelevant B-roll into the timeline.

### Rendered quality and remaining failure

The selected passages form a recognizable arc from a brake-pad customer conflict, through trust and customer-progress features, to the mechanic/trust conclusion. However, the edit is still not customer-ready: it runs 83.40 seconds against the 120–180-second request, opens on the incomplete “So replacing the brake pad, as soon as I…” even though adjacent setup B035 and alternatives were supplied, and includes fragmented/mistranscribed speech. The ending resolves thematically and the last caption includes “well, right?” No human-reviewed transcript is available, so caption accuracy cannot be scored against ground truth. The successful full decode proves file integrity, not editorial quality or audio mix quality.

The run trace locates the remaining orchestration failure after draft inspection. Gemma called `inspect_draft`, then recognized in its response that runtime was short and proposed B035 plus other passages in prose. It did not call the available `revise_rough_cut`; instead, it called `search_passages` after transcript exploration was closed. Framewise returned the invalid-call explanation, and the model never converted its proposed correction into an editing action. The incomplete opening therefore survived because the model did not act on the actionable review, not because context retrieval, candidate validation, compilation or rendering lost it. The ending was not flagged as incomplete. The mechanical stage guard prevents finalization without project inspection and a post-edit draft inspection, but review awareness alone has not yet produced reliable follow-through.

This is a measurable infrastructure improvement over the previous run: one relevant cutaway survives the same app/benchmark route and is rendered, the runtime is 17.72 seconds longer, and one fewer invalid tool call occurred. It is **not** an editorial pass: duration compliance still fails, the opening is incomplete, and ASR wording is weak. Model/planning time approximately doubled. The new automatic search itself is deterministic and adds no model call; increased model time comes from the agent's extra response/review cycle and transcript searches. Do not increase request/tool budgets or repeat the full benchmark yet. Next independently test a constrained post-review correction decision so the model's choice is expressed as an available edit action, while retaining its authority to keep or change passages.

### Memory and artifacts

The one-second sampler recorded 254 samples, peak Ollama runner RSS **8,144.1 MiB**, and minimum sampled system-free estimate **7%**. The benchmark-process RSS field read zero because the sampler's executable-name filter did not match the compiled benchmark process. Application-process peak RSS is therefore **not measured**; neither sample is an OS-recorded unified-memory high-water mark.

Artifacts: `build/FramewiseWorkrooOrchestrationGemma12BRun.log`, `...Metrics.json`, `...Memory1s.jsonl`, `...InputManifest.json`, `.frameproj`, `.mov`, `.srt`, `...Contact.jpg`, `...Open.jpg`, `...Cutaway.jpg`, and `...End.jpg`. The actual opening, cutaway and ending frames were visually inspected; the full 83.4-second file decoded with FFmpeg. The full test log is `build/FramewiseProductionOrchestrationRegression.log` (167 tests in six suites); focused agent tests are `build/FramewiseOrchestrationFocusedTests.log` (17 tests).

## Matched Gemma run after narrative ownership correction — 1 December 2026

The run reused the same Gemma 12B QAT model, 12,288-token context, 14 request and 20 tool-call ceilings, Workroo interview/assets, cached 366 transcript cues, 81 passages, 33 visual windows, and creative brief. The normalized input matched the previous run after accounting for randomly generated segment IDs and the new `conclusionOrFarewell` classification. Transcript cache reuse was 12/12; no retranscription occurred.

| Measure | Result |
| --- | ---: |
| Model requests / tool calls / invalid / repeated | 8 / 7 / 2 / 0 |
| Model time / planning / render / total | 100.99 s / 105.37 s / 24.07 s / 129.87 s |
| Selected passages / runtime | 6 / 65.68 s |
| Cutaways / captions | 0 / 37 |
| Peak sampled runner RSS / minimum sampled free memory | 8,619.2 MiB / 11% |
| Export | 3840×2160 H.264 25 fps, stereo AAC 48 kHz; 190.9 MiB |
| Full decode | Passed with zero errors |

The agent selected a clearer cause-to-resolution arc: B036 brake-pad conflict, B042 trust motivation, B008 progress updates, B010 service photos, B015 improved customer interaction, and B056 trust/good mechanic conclusion. Compared with the earlier 150-second cut, it did not add the farewell or interviewer prompt as filler; the ending is complete and thematically appropriate. The shorter runtime and preserved model sequence materially improve narrative direction.

The rendered edit is still not customer-ready. It opens mid-thought (“So replacing…”), B036 contains badly garbled ASR, and B042/B010/B015 also read awkwardly or fragmentarily. Captions reproduce those source transcripts; 37 cues are burned in, but accuracy against human-reviewed speech remains unverified. The selected cut has no B-roll, so it stays on the interview two-shot throughout and misses the brief's visual variety. There is no title. The conclusion lands on the good-mechanic idea and resolves cleanly. No measured InVideo comparison or numeric audience-quality score is claimed.

The first matched invocation correctly generated and inspected a 65.68-second reviewable draft, but the benchmark harness then attempted to compile its plan through the strict duration path and stopped before export. The harness now exports the already-validated compiled draft returned by the same agent session. The recorded export used that fix; there was no additional model-planning pass beyond the matched run. Files: `build/FramewiseWorkrooPostNarrativeValidatedGemma12BRun.log`, `...Metrics.json`, `...Memory1s.jsonl`, `.frameproj`, `.mov`, `.srt`, `...Contact.jpg`, and `...End.jpg`.

**Next evidence-led priorities:** improve ASR or allow human correction before planning; preserve sentence-aware complete-thought boundaries and avoid launching on incomplete transcript cuts; improve visual evidence and ensure the agent considers B-roll when appropriate. Do not force cutaways or lengthen the timeline. The bounded agent already uses a coherent outline with a single rough-cut decision here; no extra review stage is justified by this run. Test other genres and silent footage separately before generalizing this result.

## Controlled production-pipeline media evidence diagnostic — 1 December 2026

This was a short component diagnostic, not a full documentary benchmark. It held the Gemma4 12B QAT model (`gemma4:12b-it-qat`), context (12,288), temperature (0), generation cap (384), four selected passage IDs (B035, B036, B008, B056), footage catalog, creative brief, and Framewise draft/validator/compiler/export path constant. All three evidence conditions used the same broad footage query. Cached transcripts and visual analysis were reused; no new model or transcription was used. The harness invoked the production `search_footage` tool deterministically so the evidence sets were identical, then supplied the real tool response to Gemma for a bounded `add_cutaway` decision. This isolates evidence and execution, but does not measure whether the autonomous full agent chooses to call search.

| Evidence condition | B008 returned footage candidates | Gemma's B008 choice | Outcome |
| --- | --- | --- | --- |
| Existing machine labels | S026 (active workshop, C0043), S002 (wide workshop, C0035), S028 (C0043 sample) | S026; also S002 for B056; attempted S028 over B036 and was rejected | 2 overlays accepted, 1 rejected; compiled and rendered |
| Manually verified descriptions of three sampled stills | S002 (static workshop), S026, S028 | S002 | 1 overlay accepted; compiled and rendered |
| Same verified descriptions plus production adjacent transcript context | Same order as above | S002 | 1 overlay accepted; compiled and rendered |

The manual descriptions improved factual specificity but did not improve the model's shot choice in this broad-query experiment: it selected a static workshop view rather than the available C0037 workstation shot. The richer transcript context did not change that choice. These descriptions were verified from one sampled frame per clip; they establish only what is visible in the still, not the full shot's movement or complete contents.

The trace identified two distinct causes of missing B-roll. In the matched full Gemma benchmark above, the model never called `search_footage`, so zero overlays were caused by tool omission before relevance validation or compilation. In this diagnostic, a broad query shared across four different passages and query-only ranking omitted the computer workstation from its three-item B008 shortlist. A focused `computer live platform` search did return the relevant C0037 candidates. Once a cutaway was added, the production validator, compiler and renderer retained it; the C0043 and C0035 shots appear in the exported control renders. A proposed C0043 cutaway over the exact brake-pad reaction was rejected by the specific-concept factual gate. That gate is a deliberate safeguard and was not relaxed.

### Narrow correction and matched confirmation

`ProjectEditorialAgentDraft.searchFootage` now ranks already-eligible shots using both the model's query and the selected passage text (40% query similarity, 60% passage similarity); lexical ranking also weights passage matches. Search remains one bounded call with the existing relevance gate and three-result cap. This makes retrieval specific to each passage without letting the deterministic engine decide subjective relevance.

With the correction, the same broad B008 query returned S008 (C0037 screen/browser sample) in the top three using the existing machine labels. With the manually reviewed descriptions, it returned S006 (mechanic at keyboard and two monitors) first, followed by S002 and S008. A single matched Gemma placement request then selected S008 over B008 with a contextual rationale. The production validator accepted it; the deterministic compiler produced one V2 overlay above the 51.32-second interview cut; `VideoExporter` rendered the result in 20.03 seconds (149,622,135 bytes). The B008 output frame was inspected at `build/FramewiseEvidencePostRerank_B008.png`; it shows a monitor/browser view under the current burned-in dialogue caption. This proves one suitable candidate survives retrieval, model selection, validation, compilation and export. It does not prove the complete AI workflow will autonomously search or that this short cut is editorially successful.

### Opening passage trace

The production `search_passages` response included both B036 and its immediately preceding setup B035; B035 is 0.04 seconds before B036 and was available to the agent. The full benchmark chose B036, so this was not a retrieval omission. The prior opening heuristic failed to flag the connective-gerund start “So replacing...”. It now marks that pattern as a possible incomplete thought, without making it invalid or rewriting speech. When such a passage has an adjacent source passage with at most a 2.25-second pause, the production search result now carries that passage ID and up to 300 characters of its transcript as bounded `adjacentContext`. The controlled continuation condition included that production context, but did not change the B008 cutaway decision; it exists to inform narrative planning, not footage matching.

### Measurements and limits

| Measure | Original three-condition diagnostic | Post-correction confirmation |
| --- | ---: | ---: |
| Gemma placement calls | 5 (3 machine, 1 verified, 1 verified + context) | 1 |
| Placement inference time | 27.33 s summed | 8.11 s |
| Accepted / rejected cutaway tool requests | 4 / 1 | 1 / 0 |
| Rendered review cut | 51.32 s in each condition | 51.32 s |
| Export render time / file size | 24.24 / 18.85 / 18.94 s; about 149.4–149.6 MB | 20.03 s; 149,622,135 bytes |
| Framewise draft validation / export decode | Passed / rendered frames visually inspected | Passed / relevant B008 frame visually inspected |

The full agent's earlier zero-B-roll result is therefore an agent tool-use omission. The controlled comparison also found a retrieval/ranking limitation when the tool is used; the passage-aware correction improves candidate discovery, and manual visual descriptions improve the available ranking further. Transcript segmentation also hid context from planners, but the transcript itself remains visibly garbled. There is no human-verified audio transcript or matched ground truth, so ASR accuracy cannot yet be scored and no primary-cause claim about transcription is made. The strongest confirmed remaining weakness is the autonomous agent's inconsistent tool use and narrative choice, alongside weak transcript wording. No full documentary benchmark was run as part of this diagnostic.

Artifacts: `build/FramewiseWorkrooMediaEvidenceProbe.log`, `build/FramewiseWorkrooMediaEvidencePostRerankProbe.log`, `build/FramewiseWorkrooMediaEvidencePostRerankModelProbe.log`, `build/FramewiseEvidencePostRerank_B008.png`, and the three before plus one after `.mov`/`.frameproj` review renders. Focused tests passed 94 cases in the agent and planning suites (`build/FramewiseMediaIntelligenceFocusedTests.log`).

## Matched full Gemma benchmark after media-intelligence correction — 1 December 2026

After the independent retrieval, placement, context and render checks passed, one full run reused the prior `gemma4:12b-it-qat`, 12,288-token context, 14-request / 20-tool ceilings, same Workroo creative brief, 12 source assets and cached transcript/visual evidence. Preparation reused 12/12 transcript caches (366 timed cues), 81 passages and 33 visual windows; no media was retranscribed or reanalysed. The new manifest matches the previous matched run except for newly generated footage-segment IDs and `possibleIncompleteOpening` changing from false to true for B036 and B068; all other manifest values match.

| Measure | Result |
| --- | ---: |
| Model requests / editing-tool calls / invalid / repeated | 10 / 9 / 3 / 0 |
| Model / planning / render / raw-import-to-export | 148.80 s / 154.05 s / 25.92 s / 180.45 s |
| Selected passages / compiled duration | 6 / 71.48 s |
| Cutaways / titles / burned-in captions | 0 / 0 / 39 |
| Peak sampled Ollama runner RSS / benchmark-process RSS | 8,316.5 MiB / 250.3 MiB |
| Minimum sampled system-free memory | 11% |
| Export | 3840×2160 H.264 at 25 fps, stereo AAC 48 kHz; 207,908,426 bytes |
| Full FFmpeg decode | Passed |

The selected order was B036 (brake-pad reaction), B042 (motivation to build trust), B008 (live progress updates), B010 (photos), B045 (service history), and B056 (trust/good mechanic conclusion). This preserves a recognizable broad arc and a thematically appropriate ending, but the actual export remains a **creative failure**. It is only 71.48 seconds against a 120–180-second request, begins with the context-dependent “So replacing...” opening despite B035 being available immediately before it and the new warning/context metadata, and includes a fragmented B045 passage. Captions are burned in from the automatic transcript; no human-verified speech reference is available, so accuracy cannot be scored. The visual cut stays on the same interview two-shot throughout. There is no B-roll or title.

The agent made three transcript searches, accepted one six-passage rough cut, then spent its remaining tool activity on two searches after transcript exploration was exhausted, a nine-passage rough-cut retry rejected by the retry limit, and `inspect_draft`. It never called `search_footage` or `add_cutaway`. That precisely locates the full-run B-roll omission before footage retrieval, relevance validation, timeline compilation, or rendering. The separate controlled placement run shows the passage-aware search can return C0037 and the existing validator/compiler/exporter can preserve a relevant cutaway when requested. Thus the production retrieval and render path is now demonstrated independently; autonomous tool choice remains unreliable.

The project JSON contains six paired V1/A1 dialogue sections ending at frame 1,787 of 25 fps (71.48 seconds), with no timeline gaps. The H.264/AAC export completed and decoded fully. This verifies clip/audio structure; no listening or mix-quality review was performed. Memory figures are once-per-second process/system samples, not OS-recorded unified-memory high-water marks.

The rendered contact sheet and opening/final frames were inspected at `build/FramewiseWorkrooMediaIntelligenceGemma12BContact.jpg`, `...Open.jpg`, and `...Final.jpg`. Other artifacts: `build/FramewiseWorkrooMediaIntelligenceGemma12BRun.log`, `...Metrics.json`, `...Memory1s.jsonl`, `...InputManifest.json`, `.frameproj`, and `.mov`. No second full benchmark is justified until the tool-selection and narrative-use failures are isolated.

## Deterministic candidate-sufficiency intervention — 1 December 2026

Before spending another Gemma request, the agent was exercised against each of the three exact failed selections from the A10f568 run. The new `inspect_project` candidate pool contained 17 complete, non-overlapping passages totaling 146.60 seconds before any creative cut decision, above the 120-second minimum. All three previous selections (72.16, 90.84, and 113.00 seconds) compiled through the same runtime optimizer to 150-second drafts, with the requested opening B036 first and conclusion B056 last. No warning, model request, retry, retranscription, project write, or render was needed for this isolated check.

The diagnostic reused the same brief, 12 source assets, 366 transcript cues, 81 passages, and 33 visual segments. All 12 transcript caches hit; visual analysis was cached. After normalizing generated footage UUIDs, the input manifest was exactly equal to `FramewiseA10f568InputManifest.json`. Probe log and manifest: `build/FramewiseRuntimePoolWorkrooDiagnostic.log` and `build/FramewiseRuntimePoolDiagnosticInputManifest.json`.

Focused arm64 tests initially passed 91 tests across the agent and planning suites; the complete arm64 suite then passed 160 tests across six suites (`build/FramewiseDeterministicPoolFocused.log`, `build/FramewiseRuntimePoolFullRegression.log`). The matched Gemma render is now complete and reviewed below. The latest narrow sequencing follow-up passed 92 focused tests in the agent and planning suites (`build/DerivedDataRuntimeSequencingFocused/Logs/Test/`), but has not been model-benchmarked. These tests verify technical behavior, not editorial quality.

## Matched Gemma run after runtime sufficiency correction — 1 December 2026

One matched run used the installed `gemma4:12b-it-qat`, the exact cached brief and evidence, 12,288-token context, 14 model requests / 20 tool-call ceilings, and the same disposable compile/save/export pipeline. The normalized manifest matched the prior input; 12/12 transcript caches hit (366 cues), no retranscription occurred, and the model received no raw frames or paths. The runtime pool held 17 non-overlapping passages totaling 146.60 seconds before selection. Gemma selected six creative passages and Framewise expanded that to a 150-second draft without another search or a runtime retry.

| Measure | Result |
| --- | ---: |
| Model requests / tool calls / invalid or repeated calls | 8 / 7 / 0 |
| Model time / planning / render / full run | 134.82 s / 145.99 s / 53.95 s / 200.31 s |
| Timeline / selected dialogue passages / captions | 150.00 s / 17 / 84 |
| Cutaways / title | 1 / 0 |
| Peak sampled Ollama runner RSS / minimum sampled free memory | 8,328.5 MiB / 11% |
| Export | 3840×2160 H.264 25 fps, stereo AAC 48 kHz; 416 MiB |
| Full FFmpeg decode | Passed with zero logged errors |

The duration failure is fixed, but this is an **editorial failure**. B036 starts the edit as requested but begins mid-thought with garbled automatic transcription (“So replacing the brake pad, as soon as I ran her…”). B056, the trust/good-mechanic passage, remains last. The deterministic expansion placed its additions after the model's five chosen middle passages; the result inserted an interview farewell and an interviewer prompt into the middle of the story. The ending is in the correct position, but the story has major continuity breaks.

The sole cutaway is C0043 over B008 for 3.2 seconds. The sampled rendered frame shows the same interview-room setup, not a workshop or vehicle cutaway, despite its broad vehicle/car labels; relevance therefore fails visual review. The export contains 84 timed/burned-in captions, but ASR accuracy has no human-verified transcript baseline. Linked interview audio was structurally retained under the overlay; the export was not listened to for mix or continuity. No title was generated. No numerical editorial score or fresh InVideo comparison is claimed.

Artifacts and measurements: `build/FramewiseWorkrooRuntimePoolGemma12B.frameproj`, `.mov`, `.srt`, `FramewiseWorkrooRuntimePoolGemma12BContact.jpg`, `FramewiseWorkrooRuntimePoolGemma12BBroll.jpg`, `FramewiseWorkrooRuntimePoolGemma12BDecode.log`, `FramewiseWorkrooRuntimePoolGemma12BRun.log`, `FramewiseWorkrooRuntimePoolGemma12BMetrics.json`, and `FramewiseWorkrooRuntimePoolGemma12BMemory1s.jsonl`. Runner memory is a one-second process sample, not an OS unified-memory high-water mark. Ollama unloaded after the run; sampled free memory returned to 78%.

After inspecting the render, the narrow follow-up groups automatic duration alternatives beside the closest model-selected beat, orders them by source time within each group, and excludes greeting/farewell passages from middle filler. Before this change, fill passages were appended after the model's selected middle spine in retrieval order. The additional passages therefore had no narrative role or adjacency to the beat they supported, which introduced topic jumps and placed an interview farewell and interviewer prompt in the story body. The follow-up is covered by 92 focused agent/planning tests but has not been benchmarked with Gemma. Do not treat it as a verified editorial fix.

## A10f568 matched agent replay — 1 December 2026

The full arm64 regression suite passed 157 tests across six suites and built `Framewise.app` and `FramewiseCore.framework` (`build/FramewiseA10f568FullRegression.log`). The benchmark harness was recompiled against that build. A fresh preflight reused all 12 transcript caches (366 cues); after normalizing generated segment IDs, its manifest exactly matched `FramewiseWorkrooBrollRelevanceInputManifest.json`: same brief, 81 passages, 33 visual windows, 12 assets, and target.

The matched `gemma4:12b-it-qat` run used 12,288 context and the same 14-request/20-tool limits. It made three rough-cut attempts with 6, 8, and 10 passages; all failed because their selected pool could not reach the 120-second minimum. It then exhausted transcript search before requesting another cut. Planning took 167.01 seconds; process elapsed was 168.25 seconds. No draft, B-roll search, export, or editorial review was produced. Therefore B-roll relevance and render quality are unscored; this is not evidence for or against the contextual gate.

The 161 one-second samples recorded 8,288.1 MiB peak Ollama runner RSS and 7% minimum sampled system-free memory. These are sampled values, not an OS unified-memory high-water mark. The run ended and the model should be unloaded before further work. Logs/manifests: `build/FramewiseWorkrooA10f568MatchedRun.log`, `...MatchedMemory1s.jsonl`, `FramewiseA10f568InputManifest.json`, `FramewiseA10f568Preflight.log`.

**Root bottleneck:** the new cumulative-duration signal did not make the model include enough of the revealed candidate pool in its ordered selection. Three thematic searches returned more material, but Gemma repeatedly selected only 6–10 passages; by the time it attempted a broader pool, search was exhausted. This isolates a candidate-pool/selection-contract problem, not a timing calculation bug: the deterministic optimizer correctly refused to shorten or split complete passages. Next, inspect the actual per-search cumulative-duration feedback and implement a deterministic, bounded pool handoff that lets the model rank the discovered passages while the optimizer chooses a feasible subset, preserving protected story endpoints. Test that contract with fixtures and a no-inference compiler replay before another full model benchmark. Do not increase model or retry budgets.


## Experimental agentic tool-call path — 1 December 2026

The bounded project-editing agent was tested with the same Qwen3.5 4B, brief, cached 81 passages, 33 visual candidates, and deterministic compiler as the static planner; generated opaque segment IDs differed, and the agent used 12,288 context tokens versus 9,216 for the static run. The model found the brake-pad incident, trust-development, and good-mechanic ending, but its first candidate covered only about 33.6 seconds of the 120–180 second request. A second candidate was still too short. The model then issued three malformed passage-search calls and repeated rejected calls until the 20-tool-call budget stopped it.

The failed run used 9 model requests and 20 tool calls in 46.04 seconds. Eight repeated calls were rejected; six other tool results were rejected (two too-short cuts, one search-budget overrun, and three malformed arguments). Sampled Ollama RSS peaked at 4,804.6 MiB; sampled system free memory bottomed at 29%. It made no valid draft or render, so it has no editorial-quality, B-roll, caption, audio, runtime, or export result. Input, model, timing, and recovery details are in [AGENTIC_EDITING_EXPERIMENT.md](AGENTIC_EDITING_EXPERIMENT.md). This is a failed architecture experiment, not an editorial pass.

## Matched agentic Gemma4 12B comparison — 1 December 2026

The same installed `gemma4:12b-it-qat` was run through the experimental tool loop with the static Gemma4 brief, assets, 81 transcript passages, 33 visual segments, 12,288-token context, deterministic compiler, and renderer. The manifest matched the saved static input exactly after normalizing only generated IDs. All 12 transcript and visual-analysis caches were reused; there were 366 timed cues, zero retranscriptions, and no source frames or paths sent to the model.

The first pass hit the 12-request limit after compiling and inspecting a valid rough cut, so it had no export. Raising only the request cap to 13 let the exact same run finish. It used 13 model requests and 12 tool calls; three tool results were invalid (two cuts too short for the requested runtime and one transcript search after exploration was complete), with no duplicate-call rejections. A third cut attempt selected 10 passages and compiled to 129.80 seconds. Planning took 179.63 seconds; total import-through-export time was 228.30 seconds, including a 47.99-second render.

| Measure | Agentic Gemma4 | Static Gemma4 |
| --- | ---: | ---: |
| Model requests / editing tools | 13 / 12 | 6 / not applicable |
| Planning / full run | 179.63 s / 228.30 s | 247.40 s / 303.54 s |
| Timeline / dialogue passages | 129.80 s / 10 | 148.92 s / 30 |
| Cutaways / title / captions | 0 / 0 / 70 | 6 / 1 / 89 |
| Peak runner RSS / minimum sampled free memory | 8,902.3 MiB / 9% | 8.11 GiB / 10% |
| Render | 3840×2160 H.264 25 fps, stereo AAC 48 kHz; 376,663,554 bytes | 3840×2160 H.264 25 fps, stereo AAC 48 kHz; 432 MB |
| Full FFmpeg decode | Passed | Passed |

The agentic edit opens on the requested brake-pad/customer-reaction passage and includes the “good mechanic” line. It still fails editorially: the opening is mid-thought and ASR-garbled, it places two passages after the apparent conclusion, and it ends on an incoherent line about “men” and “women” saving vehicles. Its 70 burned-in captions inherit unverified ASR errors. The model searched for `workshop tools machinery` and got zero candidates because the deterministic search compares exact words: it does not connect “machinery” to “machine” or “workshop” to “garage,” even though those labels exist. Consequently the rendered timeline has no B-roll and no title. This is a retrieval defect before the existing B-roll grounding gate, not evidence that the footage catalog contained no workshop shots.

The H.264/AAC export fully decodes, and the output contact sheet shows a consistent two-person interview shot with no cutaways. This indicates a narrow narrative-anchor improvement over the static Gemma render, not an acceptable documentary. It uses more than twice the model requests, reaches the lower portion of the requested runtime, and remains 15.92 seconds shorter than the 145.72-second InVideo reference. The output is not an audience-quality pass, and the sampled 9% memory low is not comfortable headroom evidence for the 16 GB baseline. See [AGENTIC_EDITING_EXPERIMENT.md](AGENTIC_EDITING_EXPERIMENT.md) for detailed measurements, the failed 12-request attempt, sample limitations, and artifact paths.

## Qwen3.5 4B phone/computer grounding follow-up — 1 December 2026

This follow-up reran the current Qwen3.5 4B planner after separating specific phone, computer, and tablet grounding concepts. It reused the 12-file cached transcript (366 cues, 81 passages), the same 33 sparse visual candidates, brief, deterministic compiler, validators, and export path. The first outline prompt SHA remained `6c8b83be9b02d72f9210be19757b403bffaf6ec0943b2d299d28b79681fb5b44`. The requested context changed from 9,216 tokens in the earlier 4B run to 12,288 here, so this is not a clean A/B test of the grounding change. No images were sent and no footage was retranscribed.

| Measure | Result |
| --- | ---: |
| `/api/chat` requests | 6 |
| Targeted correction calls | 1 narrative; no finishing correction |
| Sum of measured chat durations | 86.22 s |
| Model planning stage | 86.44 s |
| Preparation | 12/12 transcript-cache hits; 0.03 s |
| Selected interview passages / compiled clips | 21 / 46 |
| Rendered cutaways | 4 |
| Timeline / rendered duration | 150.00 s / 150.00 s |
| Raw import through finished export | 141.17 s, including a 54.33 s render |
| Sampled runner RSS peak / lowest sampled system-free estimate | 4.92 GiB / 22% |
| Export | 3840×2160 H.264 25 fps; stereo AAC 48 kHz; 435,451,581 bytes |
| Full FFmpeg decode | Passed |

Memory is based on 141 one-second samples, not an OS-recorded high-water mark. The output is technically valid and meets the requested runtime, but **fails editorial review**. The first selected beat is the generic line “There's basically the examples of that people are quite interested in know what's going on in their car,” not the requested brake-pad misunderstanding. The final beat is the opening question “So yes, just tell about tell about your business,” not a natural conclusion. Captions inherit clear automatic-transcript errors, including “better forbid of understanding.”

Four overlays reached the render, so compilation and export did not drop them. Frame review found generic vehicle, garage, and wheel/tire pictures: the wheel shot under “she said not to touch the vehicle” does not establish the brake-pad incident, and the garage shot does not depict remote business management. The earlier specific phone-versus-computer mismatch was not repeated in this selected overlay set. A regression now verifies that a computer-only segment is excluded for phone-specific dialogue while phone and computer dialogue still accept their matching device evidence. This narrows one false-grounding path; it did not improve the story enough to pass.

The final saved clip sequence follows the plan's selected narrative order; the compiler did not reorder the first beat. The opening mismatch is present in the planner's own selection, not caused by deterministic compilation. This run also fails to establish whether the remaining quality limit is primarily model reasoning, automatic transcript quality, or weak sparse visual evidence. The previous GPT reasoning control was narratively better but still began mid-thought; Qwen2 7B and Gemma4 12B also failed the brief. The current evidence supports both a model-reasoning limit and unresolved input-quality problems, not another prompt-only fix.

Artifacts: `build/FramewiseWorkrooQwen35_4BPhoneGroundingVerified.frameproj`, `.mov`, `.srt`, `...Run.log`, `...Requests.jsonl`, `...Memory1s.jsonl`, `...InputManifest.json`, and the inspected `...Opening.png`, `...Broll1.png`–`...Broll4.png`, and `...Ending.png`.

## Matched Qwen3.5 4B planner run — 1 December 2026

This used the installed `qwen3.5:4b-q4_K_M` as the text planner through the same deterministic project planner/compiler/export harness. It held the brief, cached transcript, 81 complete passages, 33 visual candidates, sparse Apple Vision labels, segment IDs, and validators constant. The initial outline request has the same SHA-256 (`6c8b83be9b02d72f9210be19757b403bffaf6ec0943b2d299d28b79681fb5b44`) as both matched Qwen2 7B and Gemma4 12B runs. The model supports vision, but no images were sent. All 366 timed transcript cues came from 12/12 local cache hits; no source was retranscribed.

| Measure | Result |
| --- | ---: |
| `/api/chat` planning/review requests | 6 |
| Targeted corrections | 2: one narrative, one finishing |
| Sum of measured chat-call durations | 97.02 s |
| Model-planning stage | 97.28 s |
| Compiled timeline | 141.08 s; 30 interview passages, 4 V2 cutaways |
| Import to finished export | 150.07 s (2:30.07) |
| Export render | 52.24 s |
| Sampled `llama-server` RSS peak / minimum sampled system-free estimate | 4.53 GiB / 15% |
| Export | 3840×2160 H.264, 25 fps, stereo AAC 48 kHz; 409 MB |
| Complete FFmpeg decode | Passed |

This was substantially quicker and left more sampled memory headroom than the Qwen2 7B and Gemma4 12B comparison; it also reduces the prior 17-chat benchmark to six planning/review calls. That is a performance result, not an editorial pass.

**Rendered editorial result: failure.** The opening is a generic trust/transparency setup instead of the requested brake-pad misunderstanding. The independent reviewer correctly flagged the opening as off-brief, but its targeted correction put the generic “No worries” reply first; the final reviewer then called that closing line contextless. The story still jumps between themes and ends without the requested trust/good-mechanic resolution. The export contact sheet shows damaged captions, including “pregnancy” and “you’re assassinated. Thanks for all harm work.”

Four cutaways are present in the rendered timeline, confirming that the compiler/render path preserved them. Exact overlay frames were inspected: the first shows a person by a computer, not holding the phone described by the model; a broad garage view is used for both interest in cars and remote work; and a rear car view is used for “valet photos” without showing any photographs. These are mixed or weak matches, not reliable evidence of the stated actions. This repeats the shared planner/visual-grounding failure at lower memory cost.

Against the InVideo reference, Framewise has the correct target duration and visible overlays but still misses the incident-led opening, trustworthy captions, shot-to-dialogue relevance, and narrative close. The 4B model is a useful speed and memory candidate for further assisted-edit testing, but the current evidence does not justify presenting it as a reliable one-brief documentary editor on 16 GB hardware.

Artifacts: `build/FramewiseWorkrooQwen35_4BPlanner.frameproj`, `build/FramewiseWorkrooQwen35_4BPlanner.mov`, `build/FramewiseWorkrooQwen35_4BPlannerContactSheet.png`, `build/FramewiseWorkrooQwen35_4BPlannerBrollReview.png`, `build/FramewiseWorkrooQwen35_4BPlannerRun.log`, `build/FramewiseWorkrooQwen35_4BPlannerRequests.jsonl`, and `build/FramewiseWorkrooQwen35_4BPlannerMemory1s.jsonl`.

## VLM-enriched Gemma4 planning diagnostic — 1 December 2026

This was a one-variable input-quality experiment after the matched planner run. It kept the Gemma4 12B QAT planner, brief, cached transcript, 81 sentence-aware passages, candidate IDs, deterministic compiler, validators and render path. Only the 33 sparse visual labels were replaced with structured descriptions generated by the installed Qwen3.5 4B VLM from three locally sampled frames per segment. The planner remained text-only; no raw frame, audio, or source path was sent to it. The transcript cache supplied all 12 source files, so this run did not retranscribe footage.

| Measure | Result |
| --- | ---: |
| Qwen3.5 visual-description requests | 33 |
| VLM description stage | 186.66 s (178.88 s summed request time) |
| Gemma4 planner requests | 5 `/api/chat` |
| Gemma4 planner time | 261.62 s |
| Total planner + VLM chat requests | 38 |
| Import to completed export | 505.30 s (8:25.30) |
| Render time | 56.43 s |
| Timeline / selected transcript passages | 150.00 s / 20 |
| V2 cutaways / linked timeline clips | 8 / 48 |
| Sampled peak Ollama RSS / lowest sampled system-free estimate | 5.98 GiB / 3% |
| Export | 3840×2160 H.264, 25 fps, stereo AAC 48 kHz; 415 MiB |
| Full FFmpeg decode | Passed |

The 408 one-second memory samples are in `build/FramewiseWorkrooGemma4VLMDescriptionsMemory1s.jsonl`. This is sampled RSS and a sampled system estimate, not a kernel-recorded unified-memory high-water mark. Qwen was unloaded before Gemma loaded, but the combined run still left very little observed system headroom on the 16 GB machine. The timing includes full raw import/export orchestration; the VLM and planner request sums do not account for every part of that wall time.

**Rendered editorial result: failure.** The cut begins with a generic transparency passage rather than the requested incident, jumps between customer visibility and remote-work topics, and ends on the remote-work option instead of the requested trust/good-mechanic conclusion. The final reviewer again described these problems, yet the candidate still compiled and exported. Captions retain unverified ASR corruption, including “a better forbid of understanding.”

The descriptions did not provide dependable visual grounding. One described S019 as a person holding a phone while working on a tire; the rendered sample shows a person near a wheel with no phone visible. Other descriptions asserted camera motion from mostly static samples and added specific details that the frames do not establish. Model-provided confidence values were not calibrated evidence. The eight V2 clips were present in the project and render, so the compiler did not drop them; the problem was selection and unsupported visual interpretation.

**Conclusion:** richer generated text alone did not improve the narrative or make cutaways trustworthy. It cost 33 additional visual calls and raised combined runtime to 8:25 while consuming nearly all measured memory headroom. Do not use this VLM output as verified footage truth or recommend Gemma4 12B as the default 16 GB planner on the strength of this run. The next diagnostic should test whether a single existing vision-capable planner can select from a small, bounded set of actual sampled frames, and separately enforce a targeted repair when the final reviewer identifies a missing required opening or ending. Measure calls, time, memory, and the rendered result before changing the broader architecture.

Artifacts: `build/FramewiseWorkrooGemma4VLMDescriptions.frameproj`, `build/FramewiseWorkrooGemma4VLMDescriptions.mov`, `build/FramewiseWorkrooGemma4VLMDescriptionsBrollReview.png`, `build/FramewiseWorkrooGemma4VLMDescriptionsTimelineReview.png`, `build/FramewiseWorkrooGemma4VLMDescriptionsRun.log`, `build/FramewiseWorkrooGemma4VLMDescriptionsMemory1s.jsonl`, and `build/FramewiseWorkrooQwen35AllSegmentDescriptions.json`.

## Controlled matched Qwen2 / Gemma4 planner benchmark — 1 December 2026

This comparison used the same production planner/compiler/export path after rebuilding the current FramewiseCore. Both runs independently imported the same 12 Workroo sources, reused all 366 cached Apple SpeechAnalyzer cues (12/12 cache hits; zero retranscriptions), and built 81 transcript passages plus the same 33 sampled visual windows. The creative brief, durations, metadata, sparse visual labels, transcript wording, constraints, and model-facing B001 / S001–S033 candidate IDs were held constant. The raw diagnostic JSON contains fresh per-import asset UUIDs; after replacing only those 33 private UUIDs with stable S001–S033 labels, the manifests were byte-equivalent in content and had normalized SHA-256 15eb4a7cf3ff482198d17c2ef9fd9703426cea7b56ddebb07c19962788c5aa19. The first narrative request and schema hashes were also identical. Later requests naturally differ because each model is given its own prior answer for review/correction. Neither planner received frames, audio, or source paths. Both used strict model-ID validation and the deterministic timeline compiler; no plan or user project was edited by hand.

| Measure | Existing Qwen2 7B | New Gemma4 12B QAT |
| --- | ---: | ---: |
| /api/chat inference requests | 6 | 6 |
| Targeted narrative corrections | 1 | 2 |
| Planner time | 140.75 s | 247.40 s |
| Preparation / cache | 0.02 s / 12 hits | 0.02 s / 12 hits |
| Render time | 54.77 s | 55.49 s |
| Raw import to completed export | 195.85 s | 303.54 s |
| Selected interview passages / linked V1+A1 clips | 22 / 22 pairs | 30 / 30 pairs |
| Timeline duration | 150.00 s | 148.92 s |
| V2 cutaways / opening title / burned-in captions | 6 / 0 / 85 | 6 / 1 / 89 |
| Sampled Ollama runner RSS peak | 5.01 GiB | 8.11 GiB |
| Lowest sampled system free-memory estimate | 19% | 10% |
| Export | 3840×2160 H.264 25 fps; stereo AAC 48 kHz; 435 MB | 3840×2160 H.264 25 fps; stereo AAC 48 kHz; 432 MB |
| Complete FFmpeg decode | Passed, 8.52 s | Passed, 8.52 s |

Memory is a one-second sample of the Ollama runner and macOS free-memory estimate, not an OS high-water mark. Gemma4 fit the 16 GB Mac baseline, but used 3.10 GiB more sampled runner RSS and left only 10% sampled free memory. It took 108 seconds longer end-to-end, needed one more targeted correction, and did not produce an acceptable documentary. The older 17-call benchmark is reduced to six actual chat requests for each current planner, but neither model passed the editorial acceptance criteria.

**Rendered editorial review:** the Qwen2 export starts on a lifted red pickup while the interview says “I want you to come and have a look … even she said not to touch the vehicle.” That is an unrelated vehicle and creates the exact specific-incident implication the brief prohibited. The opening omits the earlier brake-pad/reaction passage; the ending instead uses an unrelated early-workflow passage. It has no opening title. Gemma4 adds a clean “The Future of Local Workshops” title, but starts with a fragmented “And at the same time … chased the one who has started …” statement, omits the requested incident setup, and does not end on the good-mechanic theme. Its own final review explicitly flags the missing opening, non-sequential fragments, and weak closing, yet the pipeline still compiles and exports the plan. This shows the current post-plan review is advisory rather than an acceptance gate.

Both six-cutaway exports contain the same red pickup / wheel shot under the “don't touch the vehicle” passage, falsely suggesting it depicts that customer or repair. Both also put a desktop-computer shot under dialogue about using a phone; other overlays offer general workshop context but do not consistently match their spoken lines. All six placements were present in V2 and visible in export, so this is a model-evidence/semantic-grounding problem, not B-roll being lost in compilation. Interview V1 and A1 each cover the complete timeline with no clip-placement gaps in both projects. Burned-in captions are visible, but they inherit obvious source ASR errors (for example, “And you're assassinated. Thanks for all harm work.” in the Qwen2 selection). Caption accuracy cannot be scored without a human-verified transcript; no word-error score is claimed.

Both durations meet the 120–180 s request. The previous InVideo reference runs 145.72 s, opens on repair footage with a title, and has broader, more polished cutaway and caption treatment. Gemma4 is closer in runtime and title treatment, but neither Framewise export matches the InVideo narrative opening, relevance, or finish. This is a visual/editorial review, not a blinded audience score.

### Separate Qwen3.5 4B visual-detail probe

On the same S002 / C0035.MP4 sequence of three 512 px frames, Qwen3.5 4B returned a valid production-schema description in one /api/chat call: 10.07 s, 634 prompt / 174 generated tokens, 2,048 context, and a 384-token ceiling. Sampled runner RSS peaked at 3.30 GiB; sampled free memory reached 21%. It correctly identified a workshop, van, cars and equipment, but also asserted a high-confidence rightward pan even though the three sampled frames are nearly static and show only a small positional shift. This is promising as a low-cost source of richer object/scene descriptions, not evidence of reliable action or camera-motion interpretation. It was not fed into either planner run, so it cannot explain their matching B-roll errors.

**Result and next experiment:** parameter count alone did not fix story construction; Gemma4 chose more passages and added a title but took longer, used substantially more memory, needed more corrections, and missed the central brief requirement. The shared cached transcript contains a potentially usable but garbled incident passage, and both plans ignored the safest actual opening candidate. Sparse generic labels also failed to distinguish a general wheel/vehicle shot from footage of the specific incident. Do not download another model or rewrite the planner prompt now. The next controlled run should keep one planner, transcript, candidate IDs, brief, and compiler fixed while changing only the segment descriptions to locally verified VLM observations. A second pass should treat an explicit final-review finding of “missing required opening” as a rejection/targeted repair before export; measure its cost and whether it actually fixes the render. Validate the critical incident sentence against source audio before claiming accurate captions.

Artifacts: build/FramewiseWorkrooMatchedQwen2.{frameproj,mov,srt} and build/FramewiseWorkrooMatchedGemma4.{frameproj,mov,srt}; matching *Run.log, *Requests.jsonl, *Memory1s.jsonl, and *InputManifest.json; *Contact.png and *Broll1.png–*Broll6.png visual review sheets; complete decode logs *Decode.log; and build/FramewiseQwen35VLMVisualDetailRun.log plus its request/memory samples. The source media and original project remained unchanged.

## Quality-preset passage budget correction — 1 December 2026

The project's 1,024-cue context limit is followed by a separate model/preset `maximumBeats` limit (36 passages for Fast, 96 for Balanced, 180 for Maximum Quality). Previously, passages beyond that second limit were sampled out silently, and a brief-matched opening or ending could be removed before anchor validation saw it. The current Workroo Balanced diagnostic has 92 passages, so it is below the 96-passage budget; this was not the cause of the existing failed benchmark.

The provider now retains one reliable explicit opening match and the supported closing passage window before sampling other passages. It adds a plan warning with the retained and omitted counts whenever the preset leaves complete passages outside the model context. Their source captions remain untouched. `fastPlanningBudgetReportsOmissionsAndPreservesBriefAnchors` exercises a 100-passage transcript under the 36-passage Fast budget: both middle opening and final closing anchors remain available, the provider sees them as required anchors, and the returned plan reports 36 evaluated / 64 omitted. The complete arm64 suite passed 142 tests across five suites. This is a synthetic regression test, not another Workroo edit or measured editorial improvement; it makes no model call and downloaded no models.

## Whole-passage transcript context correction — 1 December 2026

The previous context builder applied its 320-cue limit to individual subtitle cues before grouping them into editorial passages. That could remove cues from the middle of a passage the model was then allowed to select; the deterministic compiler could restore those same cues from the project, so the model's transcript evidence and the exported captions diverged. The earlier B038 log showed the incomplete model-facing wording “as soon as I need to be replaced” while the project had additional cues in that source range. This is a confirmed shared-pipeline defect, alongside the separately corrected source-gap compiler defect. It does not explain the invalid Qwen2 outline retry by itself and is not evidence that the model's editorial decisions improved.

`ProjectEditorialContextBuilder` now forms complete passages before applying the cue budget. It gives marked passages priority and samples other complete passages across source order; it never removes a cue from inside a passage. The default limit is 1,024 cues, so the current 368-cue project fits in full. When a larger transcript exceeds the limit, the request tracks the number of excluded cues and the resulting plan warns that those complete passages were left out of AI context while the captions remain in the project. Unmarked, short acknowledgements remain separate until their existing cleanup rule runs, preserving the prior behavior that prevents “yeah” from joining a neighboring statement.

The updated diagnostic reused all 12 cached source transcripts (368 cues; zero retranscriptions; preparation 0.03 s), built 92 complete passages and 56 outline-eligible passages, and reused the existing 33 visual windows and 12 assets. Passage B032 (303.68–312.16 s, 8.48 s) now reaches the planner as: “So replacing the brake pads, as soon as I rang her, when I said that the brake pads need to be replaced, she was furious about it, saying that the previous person had replaced it.” A diagnostic compile retained all five original caption cues verbatim and the same full passage span. Evidence is in `build/FramewiseWholePassageContextDiagnostic.log` and `build/FramewiseWorkrooWhisperTranscriptQwen2RangePreservedEvidence.json`. No model was called, no media was retranscribed, and no export was rendered; this verifies context/compile consistency for the passage, not narrative quality or transcript accuracy.

Added `transcriptContextBudgetRetainsAndCompilesCompleteCaptionPassages` and an omitted-context warning assertion. An initial regression run caught a short “Yeah.” being grouped with the preceding complete sentence; the refactor now keeps unmarked micro-acknowledgements as standalone units until cleanup. The full arm64 suite then passed **140 tests across five suites** (`build/FramewiseWholePassageFixRegression.log`); the app and test targets built successfully under `build/DerivedDataWholePassageFix`.

The current Whisper output is still automatic transcription, not a human-verified transcript. This pass isolates and fixes one evidence mismatch; it does not resolve possible ASR errors, weak visual descriptions, B-roll retrieval, or the broader narrative-quality failure. Do not score this diagnostic as another Workroo edit benchmark.

## Caption-gap compiler correction and deterministic replay — 1 December 2026

A code review of the failed Qwen2 replay exposed a shared compiler defect: editorial beats grouped subtitle cues across a short gap, but the compiler assembled only the individual caption intervals. In the earlier Qwen2 export, the opening B038 passage (303.68–312.16 s) became two linked picture/audio clips, 303.68–305.80 s and 307.48–312.16 s, dropping 1.68 seconds of source speech between captions. The subtitle cues themselves were correctly time-coded; the error was using those cue intervals as the editorial source ranges.

`EditEngine.assembleTranscriptSelection(_:orderedCaptionPassages:)` now accepts explicit editorial groups and retains the complete first-cue-to-last-cue source range. Caption timing stays attached to the original cues. The project-plan compiler now measures and compiles these full spans, so the selected interview audio and picture include speech that has no subtitle cue. A regression test verifies the gap, linked source audio/video, exact duration, and unchanged cue timings.

To isolate the compiler change from Qwen variability, the previous successful Qwen2 outline ranking was replayed through the updated deterministic optimizer, compiler, save, and renderer. The replay made **zero model calls** and is not scored as a new editorial benchmark.

| Measure | Deterministic replay result |
| --- | ---: |
| Selected passages / compiled clips | 22 / 44 (22 linked V1/A1 pairs) |
| Output duration | 150.00 s |
| Captions / B-roll overlays | 83 / 0 (finishing decisions intentionally omitted to isolate source-range behavior) |
| Compile/save | below 0.01 s |
| Render / replay wall time after warm-cache preparation | 53.73 s / 53.91 s |
| Inference requests | 0 |
| Export | 3840×2160 H.264 at 25 fps; stereo 48 kHz AAC; full FFmpeg decode passed |

The updated opening is one 8.48-second linked V1/A1 source range from 303.68 to 312.16 s, with the intervening 1.68 seconds retained. This verifies compilation and rendering of the corrected range. The inherited plan still has the previously documented fragmented narrative and unreliable automatic transcript, so this is not an editorial-quality pass and does not improve the model's decisions.

The attempted fresh Qwen2 7B run did **not** produce a valid plan after the code change: its outline and one targeted correction both returned zero ranked candidates under an 11,264-token context. The harness rejected the plan because the selected pool could reach only 18.00 seconds, then stopped before compilation or rendering. Those two `/api/chat` requests took 37.83 s and 43.55 s (81.38 s combined), plus one `/api/show`; all 12 prepared transcript entries were cache hits and no new transcription or model download occurred. The run sampled Qwen2 residency at 5.1 GB in 187 `ollama ps` samples and system free memory at a low of 39% over 218 one-second samples. These are sampled readings, not system-wide peak memory. This failed inference attempt is not a post-fix documentary result; no more prompt retries were made.

### Same-passage transcription check

The supplied SRT, cached Apple SpeechAnalyzer passage, and cached faster-whisper-small.en passage were compared around the opening incident. The SRT uses “I rang her”; Apple rendered it as “I ran her”; Whisper rendered the clause as “as soon as I need to be replaced” and omitted the following “when I said…” clause. This points to a likely Whisper recognition failure in this excerpt, but the supplied SRT also contains malformed punctuation (“It., saying…”) and has not been checked against the source audio. It is not a gold transcript, so no word-error or punctuation-accuracy score is claimed. The passage windows are Apple 303.36–312.12 s and Whisper 303.68–312.16 s; cue aggregation alone does not establish word-level timestamp accuracy.

The existing matched 60-second diagnostic measured Apple SpeechAnalyzer at 1.254 s / 222 timed spans / about 38 MB process RSS and cached faster-whisper-small.en at 8.94 s / 212 words / about 1.17 GiB process RSS. Token disagreement against the same unverified supplied SRT was 22.18% and 23.43%, respectively. On that limited reference Apple was faster and lower-memory and had slightly less disagreement; the brief passage comparison also favors Apple for this clause. These results do not establish which transcript is accurate. A short human-checked transcript excerpt remains necessary before ranking recognizer accuracy.

Artifacts: `build/FramewiseWorkrooWhisperTranscriptQwen2RangePreservedControlPlan.json`, `build/FramewiseWorkrooWhisperTranscriptQwen2RangePreservedControlRun.log`, `build/FramewiseWorkrooWhisperTranscriptQwen2RangePreserved.frameproj`, `.mov`, and `build/FramewiseWorkrooWhisperTranscriptQwen2RangePreservedDecode.log`. The failed inference log and measurements are `build/FramewiseWorkrooWhisperTranscriptQwen2RangePreservedRun.log`, `...Metrics.jsonl`, and `...MeasuredMemory.jsonl`. Source media and the user's project were not changed.

## Unpaired raw Qwen3 follow-up and opening-warning diagnosis — 1 December 2026

This is a follow-up run of the shared pipeline, not a replacement for the matched Codex/Qwen table below. It used the same 12 Workroo source assets and the same 120–180 second brief, but a refreshed catalog of 97 transcript passages (51 outline-eligible), 33 visual windows, and 12 media entries. All 366 Apple SpeechAnalyzer cues were cache hits; no transcription inference or model download occurred. Qwen3 was text-only and received zero images. The model proposed decisions through Framewise's deterministic optimizer/compiler and renderer; the saved project and export are disposable under `build/`.

| Measure | Qwen3 abliterated 8B Q4_K_M |
| --- | ---: |
| Ollama requests | 7 `/api/chat` + 1 `/api/show` |
| Targeted correction count | Not separately measured by this harness |
| Planning/model elapsed | 225.06 s |
| Render elapsed | 57.00 s |
| Raw import to rendered export | 282.33 s (282.68 s process wall time) |
| Process peak RSS / peak footprint | 481 MiB / 2.14 GiB |
| Ollama model residency | 5.8 GB sampled while loaded; separate process, not an OS high-water mark |
| Lowest sampled system free-memory estimate | 18%; sampling only, not peak memory telemetry |
| Swap attributed to harness | 0 |
| Output duration / dialogue beats / compiled clips | 150.00 s / 30 / 93 |
| Interview captions / B-roll overlays | 88 / 1 |

The Qwen model metadata listed a 40,960-token maximum, while this run's configured inference context was 10,240 tokens. The 7 chat calls are fewer than the earlier 17-call run, but targeted retry count was not captured independently and should not be inferred from that total. The harness RSS/footprint excludes the separate Ollama runner. System free-memory readings were sampled during inference, so neither figure is a complete system-wide peak-memory measurement.

**Rendered result:** the 150-second 3840×2160, 25 fps H.264 export with 48 kHz stereo AAC fully decoded with FFmpeg. The first caption begins “This is what has cost $10,000,” not the requested brake-pad misunderstanding and customer reaction. The selected passage was an unrelated cost explanation at source 256.92 seconds. The final section includes the cached transcript text “And you're assassinated. Thanks for all harm work.” The plan's own read-only review flagged both the missing incident opening and garbled passage, but the harness proceeded to compile and render; this reviewer is advisory, not an acceptance gate. We did not listen through the full render or verify caption wording against a human transcript, so speech/audio continuity and caption accuracy are not signed off.

The single 3.2-second V2 overlay spans 56.84–60.04 seconds, using C0035 over “So for that, even she said not to touch the vehicle…”. The inspected frame (`build/FramewiseWorkrooQwen3OpeningGateCutaway.png`) shows a general busy workshop with cars. It is contextually plausible workshop footage, but it does not show the specific customer incident. Contact sheet: `build/FramewiseWorkrooQwen3OpeningGateContactSheet.jpg`.

**Diagnosis:** the compiler/exporter carries accepted B-roll into the rendered picture; this run rules out silent compiler loss. Qwen3's reviewer identified material weaknesses, yet the pipeline did not convert those warnings into a failed benchmark. The opening transcript evidence is itself unsafe: the potentially matching brake-pad passage starts “So replacing…” and is marked incomplete, while another candidate is garbled. The first-opening guard correctly avoids forcing a mid-thought line, but the previous warning check treated high ASR confidence as enough even when the matching passage was incomplete. A follow-up change now uses opening-safe candidates for that warning and has a regression test; that change was not live-rebenchmarked here. Existing transcript disagreement measurements remain cross-engine disagreement, not ground-truth word error rate. Apple Vision supplied broad labels only; Qwen3 received no frames, so the local vision-description fallback has not been demonstrated in a real Workroo edit.

Against the existing 145.72-second InVideo reference, meeting runtime does not make this acceptable: the requested opening is absent, cached speech text is visibly garbled, and cutaway coverage is sparse. No final editorial pass is claimed. Artifacts: `build/FramewiseWorkrooQwen3OpeningGate.frameproj`, `.mov`, `.srt`, `FramewiseWorkrooQwen3OpeningGateRun.log`, and the contact/frame paths above. The source media and user project remain unchanged.

## Isolated local visual-detail diagnostic — 1 December 2026

This experiment held the shot and prompt constant and evaluated only visual description. It used three 512-pixel frames from S002 / C0035.MP4 (a 3.2-second catalog segment) against the exact B044 line, “So for that, even she said not to touch the vehicle, don't do anything, leave it there, I'm gonna come and pick it up.” Existing Apple Vision labels were `machine`, `automobile`, `vehicle`, and `car`. The inspected source frame shows parked cars and equipment inside an automotive workshop, with no visible mechanic or repair action.

The already-installed `gemma3n:e4b` produced a valid semantic description only after a targeted numeric-scale correction. The first structured response returned confidence `90`, and the generic targeted retry returned `95`; both violate the required 0.0–1.0 range and are rejected by Framewise. A narrowly strengthened correction that names the decimal range produced confidence `0.85`, the same general shop/vehicle description, and an empty actions array. This is an uncalibrated self-rating, not evidence of truth.

| Measure | Result |
| --- | ---: |
| Initial warm request | 3.35 s; 1,003 prompt / 118 generated tokens |
| Generic targeted retry | 3.41 s; 1,053 prompt / 114 generated tokens |
| Corrected cold request | 45.12 s total; 3.87 s model load, 37.80 s prompt evaluation, 3.38 s generation |
| Corrected request tokens | 1,092 prompt / 120 generated |
| Corrected-run free memory | 75% before; 41% lowest one-second sample; 74% after model unload |
| Ollama runner sample | 3.8 GB reported in a separate warm `ollama ps` sample; runner RSS/high-water mark was not captured |
| Model downloads | None |

The detailed local output and three frame samples are under `build/FramewiseWorkrooVisualDetailDiagnostic*`. This one shot confirms that the local model can describe a broad environment while correctly declining to invent an action. It did not identify a specific brake repair or provide a useful ranked alternative, so there is no measured editorial-quality gain to justify adding a VLM request to every project. The cold image-prompt cost and the initial schema failure also matter on 16 GB systems. Keep visual inference optional and cached; evaluate a small matched set of both relevant and negative shots before changing automatic retrieval.

The live schema failure exposed a retry-message gap. The targeted correction now spells out that confidence is a decimal from 0.0 through 1.0, and a regression test verifies that two percentage-valued replies are rejected after one correction. The full arm64 suite passed 135 tests across five suites (`build/FramewiseVisualConfidenceRetryRegression.log`).

## Timestamped local visual evidence extraction check — 1 December 2026

The local vision path previously retained a segment ID and model-authored confidence/description, but discarded the actual source times returned while decoding its three ordered frames. `keyframeSequencesJPEGs` now returns transient frame samples with AVFoundation's actual source timestamp; the analyzer rejects decoded frames that fall outside the selected source segment. The cache stores the segment/model/confidence and the sampled frame times, but never the JPEG bytes. Its analysis revision changed, so older descriptions are not reused without timestamp provenance. The text-planning prompt uses an explicit projection that omits these exact timestamps; timing remains deterministic and is not inferred or returned by the language model.

The check used the existing Workroo project copy of C0035.MP4 and its first 3.2-second segment. The three requested samples decoded at source times 0.360, 1.600, and 2.800 seconds (99,888 JPEG bytes total), all within the selected segment. A preliminary check accidentally used 56.84 seconds—the overlay's timeline position—as a source time in a 31.68-second clip; that run was invalid and discarded. A direct comparison on the correct source range found the existing zero-tolerance decode and a 50 ms tolerance returned the same three frames, so the implementation keeps the existing zero-tolerance behavior.

Regression coverage verifies segment-bound timestamps, cache round-trip, rejection of non-chronological timestamps, legacy decoding without the optional field, and omission of exact timestamps from the planner prompt. The arm64 build-for-testing and complete suite passed 144 tests across five suites (`build/FramewiseTimestampedVisualEvidenceTests.log`). The actual-frame check made no LLM request, changed no project or media, rendered no edit, and downloaded no model. This proves timestamp provenance, not better B-roll relevance or editorial quality; the larger matched visual-retrieval test remains outstanding.

## Matched diagnostic after transcript and review-budget changes — 1 December 2026

This run supersedes the earlier matched tables below for the 50-candidate snapshot. The Codex reasoning control, Qwen2 7B, and Qwen3 abliterated 8B received the same Workroo brief, 50 eligible transcript passages, 33 sampled visual windows, 12 media entries, durations, labels, and structured constraints. The planner received text labels only: no sampled frames, source paths, or audio. Existing Apple SpeechAnalyzer transcripts (366 cached cues) were reused; there were no transcription calls or downloads. Codex generated a structured plan as a diagnostic, then used Framewise's runtime optimizer, strict compiler, save, and export path. This is not a callable or metered GPT-6 Luna endpoint and is not a production cloud dependency.

| Measure | Codex reasoning control | Qwen2 7B Q4_0 | Qwen3 abliterated 8B Q4_K_M |
| --- | ---: | ---: | ---: |
| Chat inference requests (+ `/api/show`) | Not metered | 8 (+1) | 7 (+1) |
| Targeted corrections | Not metered | 4 (2 narrative, 2 B-roll) | 3 (1 narrative, 2 B-roll) |
| Sum of measured chat durations | Not metered | 233.46 s | 185.46 s |
| Raw-import harness to rendered export | 60.83 s | 291.96 s | 241.91 s |
| Render duration | 60.68 s | 57.95 s | 55.90 s |
| Memory measurement | 520 MiB max process RSS; 1.79 GiB peak footprint | 6,700 MiB sampled runner RSS | 7,303 MiB sampled runner RSS |
| Lowest sampled available-memory estimate | Not measured | 1.07 GiB | 1.27 GiB |
| Output duration | 127.16 s | 147.28 s | 150.00 s |
| V1 interview clips / median length / under 1 s | 37 / 3.00 s / 2 | 57 / 1.92 s / 15 | 45 / 2.76 s / 3 |
| V2 cutaways / title / caption cues | 2 / 1 / 72 | 0 / 1 / 96 | 1 / 1 / 88 |

Ollama memory is the highest five-second sampled runner RSS, not an OS high-water mark; the available-memory value is the lowest sampled estimate. The Codex values are from `/usr/bin/time -l` on the harness and are not directly comparable with the separate Ollama process. The chat-duration sum excludes orchestration and rendering. No source media or saved user project was changed.

**Rendered review:** all three outputs satisfy the broad 120–180 second brief duration and render on the same deterministic path. The Codex control is the clearest cut: 37 main interview sections, two video-only overlays, and continuous linked interview audio. It still opens on the continuation “So for that, even she said not to touch the vehicle…”, rather than setting up the brake-pad misunderstanding, so it is not a natural opening. Qwen2 opens on “So we are not claiming on something which is not wrong on the car,” which is off-brief and sounds like a transcript fragment. Qwen3 opens on “Okay, if it's going to be a tired weekend…,” also unrelated to the requested incident. Qwen3 does eventually retain the trust idea in the final captions, but its start is wrong and its independent review did not flag that failure. The Codex control is an improvement in pacing and narrative ordering, not an acceptable finished documentary.

Against the 145.72-second InVideo reference, matching the requested runtime does not close the quality gap. InVideo opens on repair footage with a title and has broader, more polished cutaway and caption treatment. The Codex control is less choppy but still starts mid-thought; the Qwen outputs open on unrelated or weakly transcribed dialogue and use fewer compelling cutaways. Framewise remains behind the reference in narrative presentation and finish. This is a visual/editorial comparison, not a blinded audience score.

Qwen3's one accepted 3.2-second V2 shot is visible at 40.24 seconds: a vehicle in a workshop under “which is not wrong on the car.” It is broadly related to the line, but does not depict or verify the specific brake-pad incident. The timeline export contains one V2 overlay rather than silently losing all B-roll. The Codex plan's two overlays also survived compilation and export. Qwen2's zero overlays came from its proposed matches failing the evidence-grounding checks; there is no evidence of a compiler dropping otherwise-valid cutaways. The final reviewer flagged a garbled passage (“you're assassinated. Thanks for all harm work.”) but failed to catch Qwen3's unrelated opening. Reviewer agreement is therefore not a reliable editorial acceptance signal yet.

**Shared-input evidence:** the matched candidates all inherit the same cached automatic transcript, so their differences isolate planning decisions only partly; they do not establish transcript accuracy. In the existing 60-second ASR comparison, Apple SpeechAnalyzer took 1.254 seconds (222 timed spans; about 38 MB process RSS) and cached faster-whisper small.en took 8.94 seconds (212 words; about 1.17 GiB process RSS). Their token disagreement against the supplied, unverified SRT was 22.18% and 23.43%, respectively. Those are cross-transcript disagreement rates, not word error rates. Whisper's excerpt around the incident reads more coherently, but has not been checked against human-verified speech. Therefore the transcript is a demonstrated risk, while the best recognizer remains unknown.

**Root-cause result:** stronger reasoning noticeably improves selection length, cut frequency, and the number of plausible overlays, so model reasoning is a real limitation. It does not solve the malformed/weak transcript evidence: even the control starts mid-thought. Apple Vision's sparse labels do not establish repair actions, and the language models received no frames. At the same time, successful B-roll compilation and actual rendered overlays clear the shared compiler/export path as the reason all earlier B-roll vanished. The zero-overlay Qwen2 result is attributable to rejected model proposals under weak evidence; the one Qwen3 and two Codex overlays show that valid placements survive. No separately human-verified-transcript or richer-visual-evidence A/B run was completed in this checkpoint, so those component effects remain unresolved.

An earlier Qwen3 attempt used a 256-token narrative-review allowance and twice returned truncated, non-JSON review output. The planner now allocates up to 384 review tokens to that audit while subtracting the difference from the final read-only review; the total Maximum Quality review-token budget remains 1,536. With the same evidence, Qwen3 completed with no malformed output. The passing run used seven chat calls and three targeted corrections. The 130-test arm64 regression suite passed after this budget change (`build/FramewiseRegressionAfterReviewBudget.log`).

**Next diagnostic:** compare a small human-verified transcript excerpt against the cached Apple transcript while holding candidate boundaries and brief constant; separately test B-roll ranking with the same shots described by verified action/setting captions. These tests should precede another model download or architecture rewrite. No additional models were downloaded, and no model download is authorized by this benchmark request.

Artifacts: `build/FramewiseWorkrooCodexControlAnchorAware.frameproj` / `.mov`; `build/FramewiseWorkrooPipelineQwen2AnchorAware.frameproj` / `.mov`; `build/FramewiseWorkrooPipelineQwen3ReviewBudget.frameproj` / `.mov`. Qwen3 contact sheets are under `build/FramewiseWorkrooPipelineQwen3ReviewBudgetReview/`; the inspected cutaway frame is `build/qwen3-review-41.5.png`. Qwen3 calls and memory samples are in `build/FramewiseOllamaMetrics_Qwen3ReviewBudget.jsonl` and `build/FramewiseWorkrooPipelineQwen3ReviewBudgetMemory.jsonl`; its run record is `build/FramewiseWorkrooPipelineQwen3ReviewBudgetRun.log`.

## Controlled stronger-model and shared-pipeline diagnostic — 30 November 2026

### Latest matched retest after B-roll validation changes — 30 November 2026

This is the current result and supersedes the earlier control/Qwen measurements below. The Codex GPT-session control and both installed Ollama models received the same current snapshot: the same brief, 106 transcript passages (57 outline-eligible), 33 visual windows, 12 media entries, available durations, labels, and structured-output constraints. Transcript preparation reused 366 timed cues; no transcription inference was needed. The GPT control plan was sent through the same deterministic runtime optimizer, compiler, project save, and renderer. It was not hand-edited. The GPT plan itself used Codex reasoning and has no callable or metered Luna endpoint; its reasoning calls, duration, and memory are unavailable, so the GPT row is not comparable as an inference-performance measurement.

| Measure | Codex GPT control | Qwen3 abliterated 8B Q4_K_M | Qwen2 7B Q4_0 |
| --- | ---: | ---: | ---: |
| Ollama chat calls (+ `/api/show`) | Not applicable / not metered | 7 (+1) | 7 (+1) |
| Measured chat inference duration | Not available | 261.09 s | 222.95 s |
| Targeted correction/retry calls | Not available | 3 | 3 |
| Deterministic compile/save + render | 44.38 s render | 61.15 s render | 57.66 s render |
| End-to-end harness | 46.48 s | 324.68 s | 283.18 s |
| Peak memory measure | 596 MiB process RSS; 1.44 GiB peak footprint | 6,904 MiB sampled Ollama runner RSS | 6,573 MiB sampled Ollama runner RSS |
| Lowest sampled available/reclaimable estimate | Not measured | 0.77 GiB | 0.92 GiB |
| Compiled runtime | 122.04 s | 150.00 s | 150.00 s |
| Main interview sections / source jumps | 27 / 24 | 58 / 55 | 58 / 53 |
| Median section length / sections under 1 s | 4.24 s / not counted | 2.02 s / 16 | 2.04 s / 13 |
| Visible B-roll / title / captions | 1 / 1 / 68 | 2 / 1 / 101 | 0 / 1 / 101 |

Memory values are not directly comparable: GPT values come from `/usr/bin/time -l` for the harness, while Qwen values are five-second samples of the separate Ollama runner. System available-memory figures are sampled estimates, not OS high-water marks. No model was downloaded.

**What the control isolates:** the stronger Codex-generated narrative plan produced a clearer incident → customer trust → workshop process arc than either local Qwen edit. One grounded workshop/car cutaway and an opening title survived compilation and export. This is evidence that planning intelligence contributes materially. It does not establish that the whole pipeline is fixed: the first caption is still a clipped sentence fragment (“So replacing the brake pad, as soon as I”), and cutaway coverage is sparse. The render is therefore still not commercially acceptable.

**What the local comparison shows:** Qwen3 now places two distinct visible workshop cutaways over relevant dialogue; the stricter one-cutaway-per-passage rule prevents overlays from masking each other. Qwen2's proposals still fail evidence grounding, so the compiler correctly emits no cutaways. Qwen3's cut remains very choppy (55 source jumps and 16 sub-second sections), while Qwen2 also has 53 jumps and 13 sub-second sections. Both retain 101 captions from the same cached transcript, including the clipped opening; caption correctness has not been human-scored. Both exports have continuous interview audio coverage and fully decoded, but no listening sign-off is claimed.

**Shared pipeline diagnosis:** the prior all-or-nothing finishing behavior and generic-person false grounding are fixed and covered by regression tests. The new compiler rejects multiple cutaways on one beat, while the planner retries only rejected decisions and retains valid placements, title, and gain. The successful GPT and Qwen3 overlays show the renderer/compiler can carry supported B-roll through export. Qwen2's zero overlays are now attributable to its unsupported candidate matches under available labels, rather than silent loss in the compiler. Inputs remain a separate bottleneck: all three runs inherit the same uncorrected cached ASR, and the visible clipped opening demonstrates that the current transcript quality and segmentation do not guarantee complete spoken statements.

**Comparison against InVideo:** the 145.72-second InVideo reference still opens on repair footage with a title and uses broader, more polished cutaway/reframed coverage and styled captions. The GPT control is closer in narrative arc but less visually covered; Qwen3 has two relevant cutaways but substantially choppier pacing. All Framewise candidates remain behind the reference in overall production quality.

**Next direction:** stop rewriting prompts for the same Qwen models. The evidence points to multiple contributors: model reasoning limits narrative order and visual matching; the shared cached transcript produces a defective opening; sparse automatic labels make conservative B-roll grounding hard; and the prior finishing/grounding defects have now been corrected. The next isolated experiment should measure transcript quality and richer visual evidence separately on a small manually verified sample, without changing the editing architecture. Any new model trial still requires the user's permission before download. Do not claim a commercially useful autonomous edit until the rendered result passes narrative, pacing, caption, B-roll, and audio review.

Current artifacts: `build/FramewiseWorkrooGPTControlBrollFixed.frameproj` and `.mov`; `build/FramewiseWorkrooQwen3BrollFixed.frameproj` and `.mov`; `build/FramewiseWorkrooQwen2BrollFixed.frameproj` and `.mov`. Frame/contact review assets, metrics, memory samples and run logs use the matching `FramewiseWorkroo*BrollFixed` / `FramewiseBrollFixed*` names under `build/`. The current full regression log is `build/FramewiseFullRegressionAfterBrollValidation.log`.

### Matched GPT-session control

The control used the exact same brief, 94 transcript passages (47 outline-eligible), 33 visual windows, 12 media entries, available durations, labels, and structured-output contract as the local planner. It received only bounded text and the same sparse automatic labels; it did not inspect source paths or frames. The plan was sent through the production runtime optimizer, strict compiler, project save, and video exporter without hand-editing the resulting timeline. This was generated by the reasoning capability of this Codex GPT-6 session. A separately callable GPT-6 Luna endpoint was not available, so this is **not** a metered Luna model run.

| Measure | GPT-session control |
| --- | ---: |
| Planning/model inference calls | 0 Ollama calls; assistant reasoning calls and duration are not exposed as a meter |
| Runtime optimization + compile/save | 0.00 s measured for the deterministic compiler/save stage |
| Render | 45.86 s |
| End-to-end control harness | 48.10 s (48.37 s process wall time) |
| Peak process RSS / footprint | 377,881,000 bytes / 1,576,552,000 bytes |
| Selected passages / compiled clips | 21 / 58 |
| Output duration | 124.52 s, inside the 120–180 s brief |
| B-roll overlays / opening titles | 2 / 1 |
| Speech caption cues | 67; 7 contain a word below 0.25 confidence |
| Export | 4K H.264 25 fps with AAC stereo; complete decode was verified for the original control export |

The timeline preserves an overall incident → customer trust → workshop process/system arc and keeps interview audio continuous beneath its two silent overlays. The garage exterior from C0042 covers a general workshop line; a wheel/vehicle view from C0038 covers the car-status passage. The opening still starts with the poor ASR fragment “test, then they will actually read this.” Later passages include fragments and awkward automatic captions. The control is a **technical pass but an editorial failure**, not a commercially acceptable documentary. It improves over the two Qwen cuts by retaining two grounded cutaways and a title, but remains behind the 145.72-second InVideo reference, which opens on repair footage with a title. The Framewise control opens on the interview, and its story and captions still need substantial improvement. No human caption-accuracy percentage is claimed.

The same control plan was recompiled and rendered after the granular finishing change: 21 beats, 58 clips, two overlays, 124.52 seconds, 45.86-second render, and 48.10-second harness time. This confirms that individually accepted cutaways still reach the existing deterministic compiler/export path after the finishing validation change. Process memory is from `/usr/bin/time -l`; it excludes any separate operating-system speech services and cannot be compared directly with the sampled Ollama-runner RSS in the Qwen results.

### B-roll rejection root cause and regression

The earlier local runs recorded 17 Qwen3 cutaway proposals with none accepted, and 24 Qwen2 proposals with two individually grounded S013→B011 proposals but no final overlays. Sparse generic labels and a text-only planner explain many unsupported suggestions, but the final loss was also caused by Framewise's finishing path: a repeated or unrelated proposal could make validation reject the whole finishing response, discarding valid cutaways, title, and gain together. Validation has now been split by decision. Valid placements, title, and gain survive unrelated rejected proposals; only rejected B-roll decisions are eligible for targeted correction, and all retained decisions still pass final strict validation before compilation.

The new regression exposed a second defect in the correction candidate filter: it compared model-facing IDs (`S001`) to internal segment IDs, so an already-preserved valid cutaway remained in the retry candidates and could be proposed a second time. Filtering now maps the segment back to its model token before excluding it. Focused project-planning tests pass 53/53, including mixed valid/invalid finishing, title/gain preservation, duplicate handling, correction schema restriction, and exhausted-retry omission. The validator was not weakened. The same compiler/exporter successfully rendered both control overlays, so neither is the root cause.

### Transcription engine diagnostic and local Whisper availability

`SpeechTranscriptionEngine` now separates editor/preparer code from the Apple recognizer. Its engine-specific cache revision preserves the existing Apple cache key exactly; a future Whisper engine will get a different cache namespace and use the same timed-span/caption boundary. Build-for-testing succeeded after the protocol, dependency injection, and cache-key changes.

On this M5 Mac, Apple SpeechTranscriber is available and its en-AU language asset is already installed. A fresh 60-second C0046.MP4 sample produced 174 time-coded recognition runs and 25 caption cues in 1.94 seconds wall time (30.9× real time). `/usr/bin/time -l` measured 37.1 MB maximum RSS and 13.9 MB peak process footprint. Speech analysis runs in system services, so these process-only values do **not** represent total model or system memory. Against the supplied, explicitly unverified SRT over the same 0–60 s window, the new output had 36 token edits across 182 SRT tokens (19.8% disagreement). That is an agreement comparison between two automatic transcripts, not Word Error Rate against verified speech. Apple supplied punctuation and word-level audio ranges, but there is no human-ground-truth timing or punctuation score yet.

At the later check below, an already-installed `ggml-small.en.bin` (465 MiB) was found at `/Users/sasen/Models/ggml-small.en.bin`; no model or runtime was downloaded. `faster_whisper` and `ctranslate2` are not importable in the active Python environment, so the earlier faster-whisper result remains an existing cached benchmark rather than a fresh rerun. Official references: Apple's [time-indexed SpeechTranscriber preset](https://developer.apple.com/documentation/speech/speechtranscriber/preset), [whisper.cpp](https://github.com/ggml-org/whisper.cpp), [faster-whisper word timestamps](https://github.com/SYSTRAN/faster-whisper), and the [OpenAI Whisper model card](https://github.com/openai/whisper/blob/main/model-card.md).

### Existing whisper.cpp control — 1 December 2026

Using only the already-installed `whisper-cli` and `ggml-small.en.bin`, I transcribed the exact C0046 source window 280–340 seconds as mono 16 kHz PCM. The matching prior Apple and faster-whisper outputs cover this same source window. The SRT comparison below is a token edit-disagreement calculation against the supplied, unverified transcript; it is **not** word error rate or an accuracy score.

| Engine | Output | Wall time | Process memory | SRT token disagreement |
| --- | --- | ---: | ---: | ---: |
| Apple SpeechAnalyzer | 222 timed spans; 33 caption cues | 1.254 s | 37.7 MB max RSS; 14.5 MB peak footprint* | 53/239 (22.2%) |
| faster-whisper small.en (cached prior run) | 212 word-timestamped tokens | 8.941 s | about 1.17 GiB RSS* | 56/239 (23.4%) |
| whisper.cpp small.en, default output | 10 SRT segments | 1.92 s | 955 MB max RSS; 939 MB peak footprint | 55/239 (23.0%) |

All three results were compared to the same 239 SRT word tokens after lowercasing, removing punctuation, and splitting on word boundaries. The same calculation gives Apple-versus-whisper.cpp disagreement of 39/210 (18.6%) and faster-whisper-versus-whisper.cpp disagreement of 8/210 (3.8%). In the brake-pad passage, both Whisper implementations say “I rang her” and “brake pads need to be replaced”; the Apple output says “I ran her” and misrecognizes a later phrase as “breakfast replaced.” The supplied SRT agrees with the Whisper wording, but remains unverified, so this is only a useful human-review target, not evidence that either Whisper result is correct. No human-ground-truth punctuation or timestamp score is available.

Apple produced word-level timed spans directly. Whisper.cpp's normal JSON/SRT output groups speech into long segments. Running its supported `--dtw small.en --owts` mode generated per-word highlight intervals in a `.wts` filter script and split the transcript into 20 segments, but the JSON still did not expose word spans in the same shape as Framewise's caption API. That is a measurable integration gap, not a reason to switch the editor yet. Apple's 37.7 MB process figure also excludes work done by system speech services and cannot be compared as total model memory with whisper.cpp's process footprint.

Artifacts: `build/WorkrooASR280to340.wav`; `build/WorkrooWhisperCppSmallEn280to340.{json,srt,log,time}`; `build/WorkrooWhisperCppSmallEn280to340DTW.{json,wts,log,time}`. The local `whisper-cli` build reported Apple M5 Metal; model loading reported 487 MB resident model data. The `small.en` model and executable were already present before this run.

### Current decisions

- The shared correction filter is fixed and regression-covered; keep invalid edits rejected and retain independent valid decisions.
- The Apple provider contract now permits a future local Whisper adapter without touching the edit engine or project format.
- Actual ASR accuracy remains unknown because the supplied transcript is not verified. The existing whisper.cpp `small.en` runtime is measurable, but its native output shape still needs a safe word-timed adapter before it can be selected by Framewise. Do not report token disagreement as accuracy.
- Do not download or install a model/runtime without the user's explicit permission. The next useful transcription comparison needs one approved, runnable local Whisper configuration and a short human-verified reference transcript.
- Keep the current UI composition frozen. Next pipeline work should improve and measure segment-level visual evidence and candidate ranking, then repeat the same Workroo brief/control and inspect the actual rendered documentary.

## Earlier Qwen-only comparison before B-roll validation fix — 30 November 2026

**Both models failed the editorial acceptance test; both rendered successfully at the requested runtime.** The same deterministic optimizer, transcript segmentation, 12 original media sources, cached transcripts, candidate evidence, visual catalog, and creative brief were used for the Qwen3 8B and Qwen2 7B runs. The logged visual-catalog and anchor evidence has the same SHA-256 (`88a91f4a4759afd3f99837229397aced9cfabbf13a605c5855149db413389fde`). Model-specific context limits differed slightly (11,264 vs. 10,240 requested tokens). No downloads were made.

| Measure | Qwen3 abliterated 8B Q4_K_M | Qwen2 7B Q4_0 |
| --- | ---: | ---: |
| End-to-end raw import to rendered export | 356.08 s (5:56) | 264.90 s (4:25) |
| Planning wall time | 293.38 s | 203.34 s |
| Sum of measured chat-call durations | 293.156 s | 203.129 s |
| Render time | 60.59 s | 59.39 s |
| HTTP requests / chat calls | 9 / 8 | 8 / 7 |
| Targeted retry or correction calls | 4 | 3 |
| Input / generated tokens across chat calls | 61,053 / 2,762 | 46,009 / 2,742 |
| Selected dialogue beats | 40 | 42 |
| Compiled runtime | 150.00 s | 150.00 s |
| Interview cuts / source-time jumps | 53 / 49 | 55 / 51 |
| Linked interview picture/audio pairs | 54 | 56 |
| B-roll clips / title clips | 0 / 0 | 0 / 0 |
| Caption cues | 96 | 98 |
| Sampled peak Ollama runner RSS | 6,469 MiB (6.32 GiB) | 5,239 MiB (5.12 GiB) |
| Minimum sampled reclaimable-memory estimate | 0.87 GiB | 0.88 GiB |

### Editorial review

- **Narrative coherence and pacing: fail.** Both openings begin at the brake-pad passage, but the first caption is the false start “test, then they will actually read this.” Both timelines then jump widely through the interview source instead of building the brief's causal sequence. For example, Qwen3's first source selections jump from 300.92 s to 399.44 s, 417.80 s, back to 399.84 s, then 351.20 s, 102.68 s, and 282.44 s. Qwen2 jumps from 300.92 s to 578.36 s, 399.44 s, and 84.92 s. The deterministic selector met the runtime, but selected 13 (Qwen3) and 15 (Qwen2) picture sections shorter than one second; median section lengths were 1.98 s and 2.04 s.
- **Complete speech and captions: fail.** Both exports retain poor cached ASR phrases, including “pregnancy” and “And you're assassinated.” These are transcript evidence passed into the model, not generated dialogue. Both models choose them instead of rejecting them as implausible in context. The first “test…” fragment also damages the opening.
- **B-roll relevance and visual grounding: fail.** The two rendered timelines contain interview footage only, despite the supplied catalog's 33 distinct workshop/vehicle windows. Qwen2 repeatedly proposed cutaways with unsupported scene details (for example, a workshop sign and customer reading a digital service report) even though it received no images and the sampled labels did not establish those details. No such cutaways reached the final project. Qwen3 also proposed cutaways that did not survive its correction/validation path.
- **Factual claims: mixed.** Neither rendered cut adds model-written narration. Both retain transcript text whose recognition is visibly unreliable. The unrendered B-roll rationales contain unsupported visual claims; Framewise did not put those descriptions into the edit.
- **Opening and ending: partial.** Both start with the requested brake-pad incident and both end on the “good mechanic” statement, but the false-start caption and disordered middle prevent a natural documentary opening and progression. Neither adds the optional title.
- **Audio: timeline coverage passes, editorial continuity fails.** The A1 interview audio is linked and covers the timeline without holes, but 49/51 source-time jumps are hard edits without audio crossfades. Full media decode passed; no listening-based sign-off is claimed.
- **Technical export: pass.** Both are 150.00-second H.264 3840×2160/25 fps videos with 48 kHz stereo AAC. FFmpeg fully decoded the Qwen2 export; the Qwen3 export was also fully decoded during its render check. The source media remained unchanged.

### Decision and model research

Qwen2 used about 30% less chat time and a lower sampled runner RSS than the current Qwen3 model, but its rendered edit was not editorially stronger. Its final self-review called the flow logical even though the visible sequence contradicted that assessment. **Do not keep rewriting prompts for these two models.** The 16 GB machine's reclaimable-memory estimate fell below 0.9 GiB during both runs; this is a sampled estimate, not an OS unified-memory high-water mark, but it leaves little practical headroom. These results do not establish acceptable 16 GB memory behavior under concurrent editing.

Current model-card and Ollama-registry research identifies two more relevant candidates, neither installed here:

- [Qwen3.5 4B on Ollama](https://ollama.com/library/qwen3.5) lists a 3.3–4.0 GB package, text/image input, and 256K context. [Qwen's official model card](https://huggingface.co/Qwen/Qwen3.5-4B) describes a 4B multimodal model with hybrid linear/full-attention layers. This is the headroom-first candidate; official model benchmarks are not evidence of documentary editing quality.
- [Gemma 4 E4B on Ollama](https://ollama.com/library/gemma4/tags) lists QAT at 6.1 GB and Q4_K_M at 6.6 GB with 128K context. Google's [Gemma 4 release notes](https://blog.google/innovation-and-ai/technology/developers-tools/gemma-4/) describe native structured JSON/function-calling and improved reasoning/instruction following. This is the stronger structured-planning candidate, but its memory behavior must be measured at the app's actual context size.
- [Gemma 4 12B QAT on Ollama](https://ollama.com/library/gemma4/tags) lists 7.2 GB and 256K context; Google says the 12B release targets laptops with 16 GB unified memory in its [model announcement](https://blog.google/innovation-and-ai/technology/developers-tools/introducing-gemma-4-12B/). This could test the upper end of the 16 GB baseline but may leave less working headroom.

No candidate should be downloaded without the user's permission. Next, request approval for one specific model and run it with this same cached Workroo evidence and brief. If it also fails, record the model limitation rather than changing the planner again. Keep the previous InVideo comparison as historical reference: its 145.72-second 25 fps timeline opened on repair footage with a title and cutaways, while both latest Framewise versions are 150 seconds of interview-only material.

### Current artifacts

- Qwen3 project/export: `build/FramewiseWorkrooDeterministicEditorial.frameproj`, `build/FramewiseWorkrooDeterministicEditorial.mov`; contact sheet `build/FramewiseWorkrooDeterministicEditorialContactSheet.jpg`.
- Qwen2 project/export: `build/FramewiseWorkrooQwen2_7B.frameproj`, `build/FramewiseWorkrooQwen2_7B.mov`; contact sheet `build/FramewiseWorkrooQwen2_7BContactSheet.jpg`.
- Logs and measurements: `build/FramewiseWorkrooDeterministicEditorialRun.log`, `build/FramewiseOllamaBenchmarkMetrics_DeterministicEditorial.jsonl`, `build/FramewiseWorkrooDeterministicEditorialMemory.jsonl`; and `build/FramewiseWorkrooQwen2_7BRun.log`, `build/FramewiseOllamaMetrics_Qwen2_7B.jsonl`, `build/FramewiseWorkrooQwen2_7BMemory.jsonl`.
- The deterministic optimizer and sentence/source-safe segmentation changes still pass the last full regression run: 121 tests in five suites (`build/FramewiseDeterministicRankTests.log`). No source project or media was edited by either benchmark.

## Result

**Editorial failure; technical render pass.** The raw-media planning path produced and rendered a 143.32-second 4K timeline inside the requested 120–180-second range. The independent narrative review still reported material risks, and direct inspection of the rendered cut showed an incoherent passage order, incomplete thoughts, an introduction in the middle, and no B-roll or title. This is a rejected candidate, not an accepted edit.

## Input and preparation

- The harness imported 12 original Workroo media files into a disposable raw project. It supplied no preassembled timeline or manual transcript.
- Automatic preparation reused 12 local transcript-cache entries: 366 timed cues, zero new transcriptions, one duplicate interview proxy excluded, 147 candidate transcript beats, and 33 visual windows.
- Because every transcript was a cache hit, this run measures warm-cache preparation only. It does not measure cold transcription time.
- The text planner was the installed `huihui_ai/qwen3-abliterated:8b` in Ollama. The planner reported `vision false`; no image frames were sent to the language model.

## Measured time and inference

| Measure | Result |
| --- | ---: |
| Requested runtime | 120–180 s |
| Compiled timeline runtime | 143.32 s |
| Planning wall time from raw import start | 384.7 s (6:24.7) |
| Planner-reported elapsed time | 382.49 s |
| Sum of Ollama chat request durations | 381.90 s |
| Export render time | 56.71 s |
| End-to-end wall time including export | 441.41 s (7:21.4) |
| Ollama requests | 17 total: 16 `/api/chat` plus one `/api/show` |
| Prompt / generated tokens | 99,695 / 3,158 |
| Targeted retry or correction calls | 4 |

The 16 chat calls were: one outline, nine runtime-extension requests, one independent narrative audit, one reviewer-directed replacement, three finishing attempts, and one final editorial review. The nine extension requests contained one repeated-ID response followed by a valid correction. The finishing stage used two targeted retries; its final response still repeated a segment ID, so the deterministic validator rejected all optional cutaways. The reviewer-directed replacement replaced four flagged passages once. No invalid selection was applied.

## Memory

The five-second sampler collected 105 usable observations. The Ollama runner reached a sampled peak RSS of 6,583 MiB (6.43 GiB). The estimated available system memory reached a low of 1.37 GiB; on the 16 GB development machine that is approximately 14.63 GiB estimated in use. These are sampled process/system estimates, not an OS-recorded unified-memory high-water mark.

## Render verification

- The disposable 143.32-second render was reviewed and fully decoded when produced; its 416 MB movie file was removed on 1 December 2026 to recover disk space.
- Project: `build/FramewiseWorkrooReviewerReplacementGrouped.frameproj`
- Contact sheet: `build/FramewiseWorkrooReviewerReplacementGroupedContactSheet.jpg`
- The saved render was H.264, 3840×2160 at 25 fps, with stereo 48 kHz AAC. FFmpeg decoded all 3,583 video frames and the audio stream without errors before cleanup; project, contact sheet, and review measurements remain.
- The compiled project contains 42 linked V1/A1 interview sections, 84 caption cues, zero B-roll placements, and no title. Audio clips cover the selected timeline continuously. Measured output loudness was −17.04 dBFS RMS and −0.49 dBFS peak; this does not substitute for listening to cut seams.
- Source media and the source project were not modified. The candidate was saved only under `build/`.

## Editorial findings

- The cut opens with “So replacing the brake pad, as soon as I ran her…” and moves directly to trust and transparency before later returning to the incident context. The narrative reviewer independently flagged that the incident did not open clearly and that its transition into the trust story was weak.
- The middle contains fragments such as “a person who doesn’t” and “when you actually used the”, followed by a greeting around 56 seconds. Later it drifts into unrelated comments about the industry and platform direction before returning to the trust conclusion.
- The captions include visibly garbled phrases, including “a better forbid of understanding”. They are inherited from automatic transcription and have not been fully checked against the source audio.
- The contact sheet shows the same interview two-shot throughout. There is no cutaway, title, or transition treatment in the rendered candidate.
- The final reviewer still noted a weak opening, unclear story progression, and the unexplained word “infinite”. Its review did not certify narrative quality.

## Reference comparison

The existing InVideo project `https://invideo.io/@sasen-342523/workroo-documentary/tree/main/seq-6.1` was inspected read-only at revision 85. Its timeline is 3,643 frames at 25 fps (145.72 s). The captured reference opens on a vehicle-repair shot with the title “THE FUTURE OF LOCAL WORKSHOPS”, then uses reframed interview shots, styled captions, and brief dip-to-black transitions. Its B-roll lane contains additional mostly hidden clips. Framewise is visibly behind the reference: it has no opening title or visible B-roll and leaves the story and transcript defects above.

## Artifacts

- Raw benchmark harness: `build/WorkrooRawBriefPlanReviewerReplacementGrouped.swift`
- Run log: `build/FramewiseWorkrooReviewerReplacementGroupedRun.log`
- Request metrics: `build/FramewiseOllamaBenchmarkMetrics_ReviewerReplacementGrouped.jsonl`
- Five-second memory samples: `build/FramewiseWorkrooReviewerReplacementGroupedMemory.jsonl`
- Contact sheet: `build/FramewiseWorkrooReviewerReplacementGroupedContactSheet.jpg`

## Next implementation checkpoint

Do not treat the valid render as product acceptance. Replace arbitrary caption-beat selection and repeated runtime expansion with deterministic sentence-aware passage segmentation and a bounded runtime optimizer over model-ranked candidates. Preserve narrative order, protect a supported hook and ending, and keep introductions at the opening. Then rerun focused tests and the same raw Workroo harness for a directly comparable result. Do not download models without user approval.
