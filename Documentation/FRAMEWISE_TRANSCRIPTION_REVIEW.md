# Framewise transcript evidence review

**Status: waiting for human verification.** No ground-truth transcript exists for these excerpts. Neither recognizer is scored as correct.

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

The existing unverified SRT and cached Qwen2 output were not treated as references. They are additional machine hypotheses, not ground truth. No WER, accuracy percentage, or recognizer ranking is claimed.

## Human verification packet

Open [the offline review worksheet](</Users/sasen/Downloads/Framewise Transcript Review/index.html>). It contains three small playable M4A excerpts, both time-coded hypotheses, and blank fields for a verbatim human transcript. Use [unclear] for a word that cannot be verified; do not repair grammar or infer a word from context. The Export corrections button creates framewise-transcript-corrections.json. The worksheet runs locally and makes no network requests. The clips and form do not alter the Framewise project.

The raw hypotheses and measurement metadata are in recognizer-comparison.json beside the worksheet. The temporary PCM ASR workspace was removed after the compressed excerpts and comparison data were copied to Downloads, keeping the repository build folder small.

## Selectable passage context: production-path trace

No editor code was changed before transcript review. The current production tool exposes a neighboring passage ID and text in adjacentContext. make_rough_cut validates against the full passage-token catalog, not only tokens returned by transcript search, then compiles the complete selected ProjectEditorialBeatContext. Therefore an adjacent full passage can be selected directly by its ID; it is not only descriptive text. The feasibility experiment also confirmed B035 was selectable before B036. The local model nevertheless omitted it, and its ASR wording was uncertain. This is an editorial-selection failure under weak evidence, not proof that the passage ID was unavailable.

After you provide corrections, first apply them only to the relevant cached transcript evidence while preserving audio-derived timing and exact source wording. Then repeat a small matched Gemma-vs-GPT decision test with identical corrected evidence, passage IDs, visual evidence, brief, tool definitions, and decision budget. Review whether the corrected beginning, transitions, ending, and possible cutaways are selected and survive the existing compiler. Do not run a full documentary export unless that small test shows a meaningful improvement.

## Decision

Transcript quality is a real, demonstrated constraint: the two systems disagree substantially at story-critical points, and both renderings visibly contain uncertain language. Which recognizer is more accurate remains unknown pending human verification. The matched feasibility experiment independently showed better high-level choices from the stronger GPT control than Gemma, even though neither cut was commercially acceptable. Therefore weak local editorial reasoning and unverified transcription both remain factors; model intelligence alone is not the complete explanation.

The recommended first product promise is **reliable AI-assisted editing with transcript verification and reviewable, editable drafts**, while autonomous professional editing remains a longer-term goal. The current evidence does not support a promise of autonomous professional documentary editing on 16 GB systems.
