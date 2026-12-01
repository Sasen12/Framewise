# Agentic editing experiment — 1 December 2026

## Question

Does a local model make a better project-wide edit when it can inspect the project, search evidence, build a rough cut, review it, and make bounded revisions, compared with the existing static staged planner?

This is an internal experiment. It does not replace the production planner, appear in the UI, or change a user's project. Each run begins with the same cached Workroo material and produces edits only on a disposable project copy through `ProjectEditorialPlanCompiler`.

## Experimental tool path

`Sources/FramewiseCore/ProjectEditorialAgent.swift` defines a compact seven-tool editing surface: inspect the project, search complete transcript passages, search footage, build a rough cut, revise it, add a grounded cutaway, and inspect the draft. The model selects passage and cutaway IDs; Framewise owns timing, runtime selection, source ranges, tracks, caption placement, validation, and compilation.

The offered tools narrow as work progresses. Transcript searches return complete passages and hide previously returned IDs. A first draft is required before footage search; the first search is available only after that draft. If deterministic validation says the selected pool is too short or contains an unavailable ID, two additional transcript searches become available. Rough-cut creation is capped at three attempts, revisions at one, and the tool loop at 20 calls / 12 model requests. A final draft inspection is required after its last edit. Three consecutive exact repeated tool requests stop the run. Decoding errors now identify the argument field and expected type without echoing argument contents.

The experimental loop is in `OllamaCreativePlanProvider.generateAgenticProjectPlan` in `Sources/FramewiseCore/CreativePlanning.swift`. The existing staged planner is unchanged. `Scripts/FramewiseWorkrooAgenticBenchmark.swift` is a portable harness that requires source folders through environment variables; `Scripts/measure_local_benchmark.py` samples runner RSS and system memory once per second.

## Matched Workroo run

The agent run used `qwen3.5:4b-q4_K_M`, the same Workroo brief and 120–180 second target as the Qwen3.5 4B planner comparison, all 81 complete transcript passages, the same 33 sparse visual candidates, deterministic compiler, validators, and cached media-analysis results. All 12 source transcripts were cache hits (366 timed cues); no video was re-transcribed and no raw frames were sent to the model. A normalized comparison confirmed identical passage text/durations and identical visual descriptions, labels, durations, and order; generated opaque segment IDs differed. The agent used a 12,288-token context; the static planner comparison used 9,216, so inference configuration was not identical.

| Measure | Agentic Qwen3.5 4B | Static Qwen3.5 4B reference |
| --- | ---: | ---: |
| Model requests | 9 before bounded stop | 6 |
| Editing-tool calls | 20 | Not applicable |
| Repeated exact tool requests rejected | 8 | Not applicable |
| Other rejected tool results | 6 (two too-short cuts, one search-budget overrun, three malformed search arguments) | Targeted planner corrections: 2 |
| Model planning elapsed | 43.62 s to failure | 97.02 s summed chat duration |
| Whole benchmark process | 46.04 s to failure | 150.07 s through completed export |
| Peak sampled Ollama runner RSS | 4,804.6 MiB | 4.53 GiB |
| Minimum sampled system-free estimate | 29% | 15% |
| Compiled timeline / render | None | 150.00 s / 150.00 s |

The agent's first cut attempt selected passages B036, B042, and B056: the requested brake-pad misunderstanding, the mechanic's desire to build trust, and the “good mechanic” conclusion. Those passages add up to about 33.6 seconds, far short of the requested runtime. The compiler correctly rejected the disposable proposal. After the runtime feedback, the model searched twice more, then selected five passages; that pool was still too short. Later search requests had malformed argument values and then repeated the exact same rejected requests. The 20-call guard stopped the run before a valid draft existed.

This run therefore produced **no export and no editorial-quality score**. B-roll placement, captions, audio continuity, render parity, runtime compliance, and narrative quality in a finished cut were not evaluated. The source project and original media were unchanged. The model was unloaded after the failed run. Peak memory figures are one-second process samples, not system high-water measurements.

## Comparison and conclusion

The static Qwen3.5 4B pipeline completed and rendered a 150-second cut in about 150 seconds, but its opening, ending, captions, and visual relevance failed review. The agentic run stopped earlier and did not create a cut. It used more model requests than that six-request static run and made 20 tool calls, so the agentic approach has not demonstrated an efficiency or quality improvement. Its shorter elapsed time only reflects that it failed before rendering.

Against the 145.72-second InVideo reference, there is no new agentic render to compare. The prior Framewise render remains behind InVideo in its incident-led opening, cutaway coverage, caption quality, and overall finish; this failed tool run does not change that assessment.

The experiment confirms that Ollama's multi-turn tool exchange works and that the model can find relevant story anchors. It does not show that this 4B model can reliably turn those anchors into a runtime-valid documentary through iterative tool use. Tool feedback also needs better recovery behavior for malformed arguments and repeated requests. The retry guard, stage-specific tool visibility, targeted runtime-search recovery, argument-path errors, and repeated-call abort have focused unit coverage, but the final reliability changes were not given another live benchmark. The final full arm64 regression suite passed 155 tests across five suites with zero failures; result bundle: `build/DerivedDataSetupDiskPreflight/Logs/Test/Test-Framewise-2026.12.01_12-04-37-+1100.xcresult`. Do not claim an editorial pass or expose the agentic path to customers based on this result.

## Artifacts and next step

The failed attempt's logs and normalized input manifests are in ignored `build/` files named `FramewiseWorkrooAgenticQwen35_4B_Recovery*`; no `.frameproj` or `.mov` was produced. The earlier bounded-search attempt is retained under `FramewiseWorkrooAgenticQwen35_4B_Gated*`.

Graphify's incremental refresh is complete: 2,022 nodes, 5,542 edges, and 214 labeled communities. Its integrity check found no missing, dangling, collapsed, duplicate, or self-loop edges; prior supported document history was preserved. The graph report and interactive visualization were regenerated. The instruction not to retune or rerun Qwen was followed. A later matched Gemma4 model/architecture experiment is recorded below; it leaves the agentic workflow experimental.

## Matched Gemma4 agentic comparison — 1 December 2026

### Input match and execution

The installed `gemma4:12b-it-qat` ran through the same experimental tool loop using the static Gemma4 benchmark's creative brief, 12 assets, 81 complete transcript passages, 33 sparse visual segments, deterministic compiler, validators, and renderer. It used the same 12,288-token context. The benchmark re-imported C0046 and the project media assets, reused all 12 transcript caches (366 timed cues), and reused cached Vision labels. Preparation took 0.02 seconds and visual-catalog reconstruction 0.01 seconds. After replacing generated asset/beat/segment IDs with stable row positions, the agent manifest matched `FramewiseWorkrooMatchedGemma4InputManifest.json` exactly. The model received descriptions and labels, not raw footage, frames, source paths, or audio.

The first request-limit-matched pass used 12 model requests and 12 tools. It rejected two rough cuts as too short (maximum available 81.12 and 99.80 seconds against a 120-second minimum), built a 129.80-second draft on its third attempt, and inspected it. The request limit expired before the model returned a final response, so that pass did not save or render a project. The benchmark harness now accepts `FRAMEWISE_BENCHMARK_MAX_REQUESTS` (default 12, bounded to 16) to measure a narrowly adjusted request budget without changing the tool cap.

A rerun increased only that cap to 13; the 20-tool cap, context, model, cached evidence, brief, and editor remained fixed. It completed with 13 model requests, 12 tool calls, three invalid tool results, zero repeated-call rejections, and 44,809 prompt / 1,038 generated tokens. Two tool results were rejected rough-cut attempts; one was an extra passage search after exploration was complete. The final plan selected 10 passages in the model's order. Planning took 179.63 seconds; raw import through completed export took 228.30 seconds, including a 47.99-second render.

| Measure | Agentic Gemma4 12B | Static Gemma4 12B reference |
| --- | ---: | ---: |
| Model requests | 13 | 6 |
| Editing-tool calls | 12 | Not applicable |
| Invalid tool results / repeated-call rejects | 3 / 0 | 2 targeted corrections |
| Model-planning time | 179.63 s | 247.40 s |
| Rendered timeline | 129.80 s / 10 passages | 148.92 s / 30 passages |
| Cutaways / opening title / captions | 0 / 0 / 70 | 6 / 1 / 89 |
| Import to completed export | 228.30 s | 303.54 s |
| Peak sampled Ollama runner RSS | 8,902.3 MiB | 8.11 GiB |
| Minimum sampled system-free estimate | 9% | 10% |
| Export | 3840×2160 H.264 25 fps; stereo AAC 48 kHz; 376,663,554 bytes | 3840×2160 H.264 25 fps; stereo AAC 48 kHz; 432 MB |
| Full FFmpeg decode | Passed | Passed |

All memory values are one-second process/system samples, not an operating-system unified-memory high-water mark. The 12-request pass peaked at 9,035.3 MiB runner RSS and 10% sampled free memory; it produced no export. The 13-request completion peaked at 8,902.3 MiB and also reached 9% sampled free memory. Both completed after the model unloaded. Do not treat these values as evidence of comfortable 16 GB headroom.

### Rendered editorial result

This is an editorial failure, not an acceptance pass. It improved on the static Gemma cut in one narrow, visible way: it selected B036, the requested brake-pad/customer-reaction passage, first and included B056's good-mechanic statement. However, B036 starts mid-thought and contains unverified, garbled automatic transcription (“as soon as I ran her”); B042 immediately starts “The whole, so that's the whole reason…”. The last two passages come after the good-mechanic statement, including a long, incoherent B026 passage (“some men would be more saving vehicles”), so the cut does not finish naturally. It ends on that passage rather than the requested conclusion. Captions are burned in and decode, but inherit material ASR errors; no human-verified transcript or caption-accuracy score exists.

The first agentic run searched once for `workshop tools machinery` and received zero results despite the catalog containing sampled `garage` and `machine` labels. The search implementation used exact token overlap (`machinery` did not match `machine`, `workshop` did not match `garage`), so the model never got a candidate to place. The draft therefore has no B-roll, even though general workshop shots could support broad workshop dialogue. This was a retrieval defect, separate from `ProjectBrollGrounding`.

### Search-fix replay and relevance-gate diagnosis

The next matched replay changed only experimental footage search to recognize a small vocabulary family for workshop/garage and tools/machines; it kept the existing grounding gate, model (`gemma4:12b-it-qat`), 12,288-token context, 14-request cap, brief, transcript passages, visual catalog, and deterministic compiler. The normalized input manifest remained identical to the prior static Gemma input, with 12/12 transcript caches reused.

The query now surfaced S026, a sampled vehicle/car shot. The model tried to place it over B008 (a customer progress message and live platform) and B049 (service recommendations and records). Both proposals were rejected by the unchanged gate, the draft was inspected, and the run hit the same 14-request limit before it could return a finished plan. Planning took 163.87 seconds; no project, render, or quality score was produced. The one-second sampler recorded 8,845.5 MiB peak Ollama runner RSS and 4% minimum estimated system-free memory. This replay verifies that retrieval now finds a candidate, but it does not show whether a broader relevance policy improves the edit.

The failure identifies a policy limitation as well as model judgment: the current specific-topic gate treats generic software/platform language as requiring a matching software label, although a vehicle-service scene can support that business context without claiming to show the software or the specific customer interaction. Keep exact support for concrete claims such as brake-pad replacement, phone use, and other specific visible events. Add a separate contextual/illustrative category for broader settings and abstract story beats; return those categories to the model and retain compiler-side checks so the model cannot relabel a specific unsupported claim as context. Use Apple sentence embeddings only for local semantic retrieval/ranking if they improve candidate ordering; they are not factual proof and must not replace the concrete-claim guard.

The compiled project has 20 linked V1/A1 clips, 70 burned-in caption cues, no title card, no overlays, and a 129.80-second timeline. The rendered contact sheet at `build/FramewiseWorkrooAgenticGemma4MatchedContact.png` shows consistent two-person interview coverage but no visual changeaway. The H.264 3840×2160/25 fps video and stereo AAC/48 kHz audio fully decode. The source media and original projects remain unchanged; the `.frameproj`, `.srt`, and benchmark logs/manifests are disposable outputs.

Against the static Gemma run, the agentic run took 75.24 seconds less end-to-end and 67.77 seconds less planning time, but used 13 requests versus 6, selected one-third as many passages, and left the render 15.92 seconds shorter than the 145.72-second InVideo reference. It improved the requested story anchors but failed on sentence/context quality, transcript accuracy, ending discipline, and cutaway retrieval. There is no blinded audience score. This result is not sufficient to promote agentic editing to customers or replace the static planner.

### Next evidence-based step

Broaden the gate in one bounded change: classify direct, contextual, and illustrative relevance; make the agent request footage for selected passage IDs; rank eligible footage with lightweight on-device sentence embeddings; and keep factual-claim/source-range/primary-track checks in the compiler. Add cross-industry tests and negative specific-claim tests, then run one matched replay with the same Gemma model and 14-request cap. Do not raise the cap or add model stages. The editing path remains experimental until a rendered result passes narrative, transcript, B-roll, runtime, and export review.

Artifacts: `build/FramewiseWorkrooAgenticGemma4Matched.frameproj`, `.mov`, `.srt`, `Contact.png`, `Metrics.json`, `Run.log`, `Memory1s.jsonl`, and `InputManifest.json`; the input-mismatch preflight and 12-request run are retained with `InputPathError` and `12RequestLimit` filenames. The `.mov` is retained for this review and can be regenerated from the saved disposable project.


## A10f568 replay after candidate-pool feedback — 1 December 2026

The exact normalized manifest matched the previous cached Workroo evidence (81 passages, 33 visual segments, 12 assets; 12/12 transcript caches). Gemma4 12B, 12,288-token context, 14 model requests and 20 tool calls were unchanged. It made three rejected rough cuts containing 6, 8 and 10 passages; each selected pool was too short for the 120-second minimum. After three thematic searches, transcript exploration was exhausted and the run ended without a draft. Planning: 167.01 seconds; process elapsed: 168.25 seconds; 161 one-second samples; peak runner RSS 8,288.1 MiB; minimum sampled free memory 7%. No B-roll search, render or editorial score exists.

This isolates the current issue to candidate pool selection and feedback usage: the agent does not reliably include enough relevant passages from its explored pool. The optimizer's rejection is correct because it cannot synthesize missing narrative content or cut inside protected complete passages. Before another model run, inspect exact cumulative-duration feedback in the recorded tool responses, then test a bounded handoff where the model ranks discovered candidates and deterministic selection picks a feasible ordered subset without replacing opening/ending creative intent. Keep model and budgets fixed. Full suite: 157 tests in six suites passed.
