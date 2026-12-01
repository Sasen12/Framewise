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

Graphify's incremental refresh is complete: 2,022 nodes, 5,542 edges, and 214 labeled communities. Its integrity check found no missing, dangling, collapsed, duplicate, or self-loop edges; prior supported document history was preserved. The graph report and interactive visualization were regenerated. Do not keep retuning this Qwen prompt or run another live attempt in this experiment. The evidence points to a small-model tool reliability/runtime-selection limit; a future model comparison should be requested and controlled before expanding this tool set.
