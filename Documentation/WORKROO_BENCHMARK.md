# Workroo autonomous edit benchmark — 30 November 2026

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

- Disposable render: `build/FramewiseWorkrooReviewerReplacementGrouped.mov`
- Project: `build/FramewiseWorkrooReviewerReplacementGrouped.frameproj`
- Contact sheet: `build/FramewiseWorkrooReviewerReplacementGroupedContactSheet.jpg`
- The 143.32-second file is H.264, 3840×2160 at 25 fps, with stereo 48 kHz AAC. FFmpeg decoded all 3,583 video frames and the audio stream without errors.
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
