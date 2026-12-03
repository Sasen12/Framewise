# Framewise transcript evidence review

**Status: partially verified.** The user supplied transcript corrections for selected passages in the incident, trust-transition, and conclusion excerpts. The overlapping versions still disagree around passage B041. Uncorrected passage text remains automatic and unverified. One limited WER comparison is reported below for the non-overlapping conclusion excerpt; it does not establish a general recognizer accuracy ranking.

## Controlled local comparison

Apple SpeechTranscriber (en-AU) and whisper.cpp small.en received audio from the same source-media intervals in C0046.MP4. No project edits, transcript corrections, model downloads, or cloud calls were made. The first Whisper interval reuses the previously measured exact 280–340 second run; the other Whisper intervals were transcribed once during this comparison. Apple Speech was freshly run on each exact crop.

| Source interval | Content | Apple Speech time | whisper.cpp time |
| --- | --- | ---: | ---: |
| 280–340 s | Incident setup, brake-pad exchange, immediate response | 1.15 s | 1.92 s (existing exact-window run) |
| 333–370 s | Waiting for the customer; trust and service-history transition | 0.69 s | 2.17 s |
| 480–526 s | Product direction and concluding thoughts | 0.78 s | 2.32 s |
| **Total for three excerpts** | 143 seconds of audio | **2.62 s** | **6.41 s** |

Times are measured local inference wall times for these specific runs, not accuracy measures. Apple’s current application-process RSS would omit work in macOS speech services. The previous 60-second whisper.cpp run recorded 955 MB maximum process RSS; memory was not sampled again for the two short Whisper excerpts. These numbers are not directly comparable as total system memory.

## What the recognizers disagree about

The opening incident has substantial wording differences. For example, Apple reports “brake test” and later “breakfast had to be replaced”; whisper.cpp says “brake pads to be replaced” and “brake pads need to be replaced.” They also differ around “I ran/rang her.” The trust-transition excerpt is garbled in both outputs. The ending differs on a central clause and on names: Apple renders “infinitely” and “Charid,” while whisper.cpp renders “Infiniti” and “Charik.” These examples identify review targets; they do **not** establish the speaker’s words.

The existing unverified SRT and cached Qwen2 output were not treated as references. They are additional machine hypotheses, not ground truth. No overall accuracy percentage or general recognizer ranking is claimed.

## Human-corrected excerpt comparison — 4 December 2026

The user supplied `framewise-transcript-corrections.json`. I scored only the non-overlapping conclusion excerpt, source time 480–526 seconds, against its supplied 152-word transcript. The comparison lowercases words, removes apostrophes and punctuation, and otherwise uses exact word tokens with standard Levenshtein substitutions, deletions, and insertions.

| Recognizer | Word errors | WER | Hypothesis words | Measured inference time |
| --- | ---: | ---: | ---: | ---: |
| Apple Speech en-AU | 43 / 152 | 28.3% | 159 | 0.78 s |
| whisper.cpp small.en | 24 / 152 | 15.8% | 154 | 2.32 s |

This is one 46-second excerpt on one machine, not a general accuracy result. The score counts names and spelling exactly; the reference itself contains informal spelling. It is evidence that Whisper is worth evaluating further, not enough evidence to replace Apple Speech as the default. For this excerpt, Whisper took about three times as long. Apple Speech's time is the app-side run and does not include separate macOS speech-service work.

I excluded the incident and transition excerpts from WER. They overlap at 333–340 seconds and the two supplied corrections disagree in that region around passage B041. The correction file has no word-level timing, so there is no defensible way to isolate the disputed seven seconds from either full transcript. **Timestamp accuracy is therefore unmeasured**; the exact excerpt boundaries are known, but no human word-alignment reference was supplied.

The existing exact 60-second whisper.cpp run sampled 955 MB peak process RSS. That is not the same excerpt or a total-system measurement. Apple Speech inference runs partly outside Framewise, so its app-process RSS cannot be compared to the Whisper CLI's RSS; comparable total memory data is unavailable. The 465 MB small.en model is already installed at `/Users/sasen/Models/ggml-small.en.bin`; no model was downloaded. No production cache, timeline, source media, or project was changed by this comparison.

The offline review page in `/Users/sasen/Downloads/Framewise Transcript Review/index.html` now exports schema `framewise-human-transcript-review-v2`, including each excerpt's source start/end seconds and local audio filename. The user's existing v1 corrections file was preserved as received; its IDs map to the same ranges in the adjacent `recognizer-comparison.json` manifest. The export is still a review artifact, not an automatic timed-caption importer.

**Decision:** retain Apple Speech as the shipped path for now because it is already integrated, faster in these measurements, and returns timing information; keep Whisper small.en as a candidate backend because it had lower WER on the one scoreable human-corrected excerpt. A production Whisper option needs a distributable local runtime/model and a verified route to timed captions. Do not infer or silently assign word times from this paragraph-level correction. First gather more non-overlapping human-verified excerpts or obtain word-level alignment review.

## Human verification packet

Open [the offline review worksheet](</Users/sasen/Downloads/Framewise Transcript Review/index.html>). It contains three small playable M4A excerpts, both time-coded hypotheses, and blank fields for a verbatim human transcript. Use [unclear] for a word that cannot be verified; do not repair grammar or infer a word from context. The Export corrections button creates framewise-transcript-corrections.json. The worksheet runs locally and makes no network requests. The clips and form do not alter the Framewise project.

The raw hypotheses and measurement metadata are in recognizer-comparison.json beside the worksheet. The temporary PCM ASR workspace was removed after the compressed excerpts and comparison data were copied to Downloads, keeping the repository build folder small.

## Selectable passage context: production-path trace

No editor code was changed before transcript review. The current production tool exposes a neighboring passage ID and text in adjacentContext. make_rough_cut validates against the full passage-token catalog, not only tokens returned by transcript search, then compiles the complete selected ProjectEditorialBeatContext. Therefore an adjacent full passage can be selected directly by its ID; it is not only descriptive text. The feasibility experiment also confirmed B035 was selectable before B036. The local model nevertheless omitted it, and its ASR wording was uncertain. This is an editorial-selection failure under weak evidence, not proof that the passage ID was unavailable.

## Matched corrected-evidence decision test — 1 December 2026

The user supplied corrections were loaded only into an isolated diagnostic evidence packet under the ignored repository `build/` directory. B035, B036, B042, and B056 used the supplied wording; all source ranges, candidate IDs, remaining automatic passages, brief, visual evidence, and tools stayed fixed. The two excerpt versions overlap from 333–340 seconds and disagree on B041. That line was left unresolved rather than choosing or blending either version. The open Framewise project and production transcript cache were not changed.

Gemma `gemma4:12b-it-qat` used 12,288 context, temperature 0, and the same constrained planning and review schemas as the previous matched test. It selected B035 → B036 → B042 → B010 → B015 → B008 → B056. The previous Gemma plan omitted B035 and began with B036 → B042. The corrected selection now gives the explanation before the incident account and keeps B056 as the ending. Gemma made no cutaway selection. Its single planning request took 36.97 seconds (5,242 prompt tokens, 165 output tokens); one review request took 22.57 seconds (5,946 prompt tokens, 34 output tokens) and chose `retain`. There were two requests, zero retries, and 59.54 seconds total measured model time.

The in-session GPT-6 control received the same corrected evidence and selected B035 → B036 → B042 → B008 → B010 → B045 → B056, retaining the same opening order and conclusion. It selected contextual shot S008 over B008; Gemma selected no cutaway. GPT latency and memory were not measured.

Both plans passed the production `ProjectEditorialPlanCompiler` and `EditEngine.validate` using the cached project: Gemma compiled to 79.24 seconds, 14 clips, and 43 captions; GPT compiled to 85.04 seconds, 15 clips, and 45 captions. S008 survived compilation, so the tested contextual cutaway was not lost or rejected by the compiler. This was a compile-only check: no video export was generated and no visual or audio quality judgment is claimed. Captions remain sourced from the original automatic transcript cache; caption accuracy did not improve in this test.

Gemma planning sampled 7,906.8 MiB peak runner RSS and 79.7 MiB minimum free memory. Review sampled 6,167.6 MiB peak runner RSS and 122.9 MiB minimum free memory. These are process and periodic system samples, not absolute OS high-water marks. After Ollama stopped, memory pressure returned to 10% free system-wide. The result supports running the local model sequentially and stopping it after work on this 16 GB machine.

**Finding:** improved transcript evidence materially changed one local-model decision: Gemma now includes the explanatory B035 passage before the incident. That supports transcript quality as a causal input to opening selection. It does not establish overall editorial success, caption accuracy, or visual quality. The remaining B041 conflict, Gemma's absent cutaway, and the unverified passages are open limitations. A full documentary render is not justified by this small plan-level improvement alone; resolve the overlapping line and decide separately whether one matched full benchmark's likely value justifies its memory and time costs.

## Decision

Transcript quality is a demonstrated constraint: the recognizers disagreed substantially, and user-supplied corrections changed Gemma's opening selection. The corrected evidence is partial; B041 and the remaining automatic passages are unverified. The matched test still shows a model-choice gap for B-roll and provides no rendered-quality result. Weak local editorial reasoning and incomplete transcription evidence both remain factors; the compiler preserved the decisions it was given.

The recommended first product promise is **reliable AI-assisted editing with transcript verification and reviewable, editable drafts**, while autonomous professional editing remains a longer-term goal. The current evidence does not support a promise of autonomous professional documentary editing on 16 GB systems.
