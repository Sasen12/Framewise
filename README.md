[![Framewise live beta preview site — actual deployed hero](Documentation/FramewiseBetaHero.png)](https://framewise-beta.netlify.app/)

**Live site:** [framewise-beta.netlify.app](https://framewise-beta.netlify.app/) · **Beta:** [Download Framewise v1 Beta 1 DMG](https://github.com/Sasen12/Framewise/releases/download/v1.0.0-beta.1/Framewise-v1.0.0-beta.1-UNSIGNED-UNNOTARIZED.dmg). This beta is unsigned and not notarized; macOS may warn or block launch.

# Framewise

Framewise is an early native macOS video editor built with SwiftUI, CoreMedia, and AVFoundation. It keeps source media in place and stores editing instructions in a versioned `.frameproj` JSON document.

## Current implemented slice

- Native editor window with media browser, source/program monitors, timeline, inspector, and project commands.
- Reference based import with background AVFoundation metadata loading.
- Missing-media indicators and relinking that preserves asset IDs and rejects too-short replacements.
- Interactive multi-track timeline with drag/drop that preserves the pointer's grab point, leading- and trailing-edge snapping, edge trim, zoom, ruler scrubbing, linked video/audio, and B-roll overlays.
- Named review markers saved with the project, placed and selected on the ruler, renamed in the Inspector, and navigated with previous/next controls. Ripple edits and transcript assemblies keep marker positions aligned.
- Shared AVFoundation preview/export composition with stacked video tracks, independent audio tracks, track mute/hide, clip gain/fades, and a cross dissolve.
- Clip scale, 5% directional position controls, crop, opacity, exposure, contrast, and saturation.
- Editable title and caption fonts, size, text/backplate colors, backplate visibility, and title position; title cards and subtitles burn into export.
- Timeline shortcuts for Space playback, Left/Right frame stepping, Command+B split, and Delete selected clip.
- On-demand audio waveforms for timeline clips, generated from streamed PCM samples and cached as compact peak bins.
- ITU-R gated integrated loudness measurement for mono/stereo clips, with saved normalization gain applied in both preview and export.
- Quiet-pause detection from streamed source audio, with adjustable dBFS/minimum-duration settings, padded review candidates and explicit all-track ripple cuts.
- Live left/right preview peak meters that follow per-clip gain and fades.
- Optional local Ollama editing for either a selected clip or the whole project. Project mode samples a few video frames on-device, builds a two-pass narrative/finishing plan from transcript beats and timeline evidence, then compiles a reviewable cut with linked interview audio, optional video-only B-roll, title and dialogue gain as one undoable edit.
- Whole-project prompts accept ordinary natural language. If imported clips have no transcript, Framewise checks for an installed on-device speech language, asks before preparing it, then resumes the same brief and locally builds the transcript context.
- First-run AI setup detects system memory, recommends a local model with a visible download estimate, starts or installs Ollama only after confirmation, and checks existing Ollama models before downloading anything. Skipping setup leaves the complete manual editing workflow available.
- Project-wide editing uses the same production dispatcher in the app and benchmark: tool-capable local models use a bounded agentic workflow, while other models use the structured planner. The tool workflow can inspect project evidence, build and review a disposable cut, and apply validated corrections. It remains experimental and has not produced a commercially acceptable Workroo documentary; do not treat technical execution as proven editorial quality.
- Integer frame positions with rational source media times, splitting, trimming, deletion, undo, and redo.
- SRT import/export and frame-positioned caption blocks.
- Optional Apple SpeechAnalyzer transcription for the selected timeline clip, with explicit language assets, cancellable two-minute audio chunks, overlapping-boundary de-duplication, editable timed caption drafts, one-step Apply, and draft SRT export.
- Optional local AI Mentor with advice-only Ask mode. A bounded verified-help catalog grounds common Framewise shortcut, timeline, transition, color, audio and transcription answers in shipped behavior and states known limitations; project-aware answers use a bounded path-free snapshot when available.
- Reviewable cuts for specified filler words when on-device transcription supplies an individual word time range; grouped spans are skipped, edits ripple all tracks and update matching subtitle text.
- Transcript search, cue selection and seeking, text correction, and one-step ripple cutting across linked tracks with caption remapping.
- FCPXML 1.10 timeline export with source file references, frame-accurate trims, separate video/audio lanes, supported transforms/fades/gain, and a collision-safe companion SRT.
- Project save/reopen with an explicit schema version and validation.
- Debounced local recovery checkpointing for unsaved edits, with a restore/discard prompt at launch.
- Save, discard, or cancel before New/Open replaces unsaved changes.
- QuickTime movie export using AVFoundation with a companion `.srt` file.

This is an early working editor, not a finished professional product. The Workroo documentary benchmark remains an editorial failure despite valid exports; neither the production planner nor the separate agentic experiment is presented as a reliable one-brief documentary editor. Findings are in [the benchmark report](Documentation/AGENTIC_EDITING_EXPERIMENT.md) and [the Workroo benchmark](Documentation/WORKROO_BENCHMARK.md). For a selected-clip Mentor question, Framewise can pass up to three locally sampled, timestamped source frames to an installed vision-capable Ollama model, or obtain short text observations from an already-installed separate vision model. These are original source frames before timeline grading, titles, transitions or overlays; the Mentor does not receive raw audio or media paths and cannot claim to have reviewed the whole edit or heard dialogue. If no compatible model is installed, it falls back to bounded text advice. The selected-clip visual path and focused gain proposals were live-verified on 5 December 2026 with the already-installed `qwen3.5:4b-q4_K_M` model on disposable footage; no additional model was downloaded. Setup and on-device speech downloads require explicit user confirmation; skipping setup keeps manual editing available. Once installed, planning and transcription run locally. Color correction covers exposure, contrast and saturation; proxy workflows and recovery history remain incomplete. The live playback meter reports the highest adjusted per-track level; a separate offline full-timeline scan measures post-fader stereo sample peaks and warns before export, but it is not a real-time meter or a true-peak measurement. FCPXML title and color filters are not exported, and linked-group identities and source timecode origins are not saved by the current project schema.

## Verification

On 5 December 2026, the full arm64 macOS regression suite passed **235/235 tests**, and the Release build succeeded for both `arm64` and `x86_64` with minimum macOS 14.0. The published Beta 1 DMG is ad-hoc signed, not Developer ID signed or notarized. Its app bundle and Applications shortcut were verified, but macOS `spctl` rejects it as having no usable signature; a clean-profile Gatekeeper launch and full workflow on the packaged app were not verified. The public asset SHA-256 is `471c0225a272fb435519cb798233a7f33f0087427f4650d4616a41b25417f946`.

On 4 December 2026, the full arm64 macOS regression suite passed **204 tests** with zero failures after the selected-clip visual-context changes. Result bundle: `build/DerivedDataSmoothTimelineVerify/Logs/Test/Test-Framewise-2026.12.04_22-50-20-+1100.xcresult`. The visual input path is covered by request-payload and source-range tests; live multimodal inference was not verified because no Ollama models were installed, and none were downloaded.

On 1 December 2026, the full arm64 macOS regression suite passed **155 tests across six suites** with zero failures after the natural-language duration and hardware-aware model-selection changes. Result bundle: `build/DerivedDataNaturalLanguageOnboarding/Logs/Test/Test-Framewise-2026.12.01_12-37-04-+1100.xcresult`. The first-run window and speech-download consent flow compiled but were not opened or exercised interactively; setup made no downloads.

A hands-on transcript workflow check on a disposable 10-second synthetic project marked two cues important, selected them, built a separate 2.2-second cut, saved it to a new `.frameproj`, reopened it, and confirmed the title/captions and linked interview picture/audio in preview. The 640×360 H.264/AAC export decoded fully. The source project SHA-256 stayed `bf565c383c661be990e3a18073b3c4b20a56a47cd24fc674b070850105b1c20e`. This verifies the basic keep/assembly and project-safety path; passage reordering controls still need a direct UI pass.

The local Workroo interview imported by reference (7.92 GB, 3840×2160, 25 fps, 10:44.160). A five-second export with 271 caption cues was decoded and checked at 1.5, 2.48, and 4.5 seconds to verify cue timing and hide behavior. A separate title overlay rendered at 4K; hiding its graphics track removed the title while leaving captions intact. Synthetic multitrack renders also verified B-roll over interview video, continuous interview audio, and track muting. A five-second player harness confirmed the preview video composition runs and the live meter follows a +6 dB clip gain change. Loudness analysis was checked with a generated tone-plus-silence WAV. Color adjustment and styled text were checked in rendered footage, including a five-second 4K Workroo clip with matching title/caption overlays; the clip decoded fully and peaked at 108 MB RSS / 485 MB footprint in this short run.

A read-only 30-second Workroo transcription run returned 83 timed recognition runs, including 81 individually timed words and 3 exact filler-word matches; no transcript text was printed. A 120-second silence scan found no candidate pauses below −27 dBFS and one 0.66-second candidate at −24 dBFS, so noisy interview audio can require a higher threshold and careful candidate review. Neither check changed the source media or project.

A local full-length benchmark export completed in 224 seconds. The 1.87 GB result contains 16,104 4K/25 fps H.264 frames, stereo 48 kHz AAC, the 271 supplied burned-in captions, and a short title. FFmpeg decoded the entire file. Source and rendered audio both measured −13.0 LUFS integrated with 8.3 LU loudness range. Export peak footprint was 1.30 GB (633 MB maximum RSS). This is the single-clip rendering path; it does not verify the Workroo review cut, full-duration dialogue-to-caption sync, complex multitrack effects, or long-session thermal behaviour.

The Apple on-device transcriber processed the full 10:44.160 Workroo interview in 13.6 seconds, producing 345 editable timed caption cues. It used six source-range audio chunks capped at 120 seconds with 1.5 seconds of overlap; the benchmark draft is under ignored `build/WorkrooLocalTranscriptionDraft.srt`. The measured app process reached 40.6 MB maximum RSS; macOS runs speech inference outside the app process, so this is not a total system-memory measurement. No speech model or third-party package was downloaded. Comparing a few points with the supplied 271-cue transcript showed meaningful wording differences, so this is a functional pipeline benchmark, not an accuracy approval or a replacement for reviewing the supplied transcript.

These short renders do not establish full-length export reliability, extended-session memory or thermal performance, or the full Workroo documentary benchmark.

The selected-clip planner tests use a deterministic provider and wire-level HTTP mock, and reject remote Ollama hosts and unsupported edits. Project-wide planner stages use a separate two-pass wire mock. One live Workroo generation is being reviewed; an initial response exposed a primary-source mismatch and a missing title duration, so the timeline source is now authoritative and title duration receives a bounded deterministic default. This is not yet a passed editorial benchmark. The SpeechAnalyzer transcription path was exercised against synthetic spoken audio and the full Workroo interview with an already-installed language asset; language download was not exercised.

## Build and run

Requirements: Xcode 27.2 or a compatible recent Xcode with the macOS SDK. XcodeGen is used to generate the project from `project.yml`.

```sh
xcodegen generate
xcodebuild -project Framewise.xcodeproj -scheme Framewise -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
open build/DerivedData/Build/Products/Debug/Framewise.app
```

Run the core model tests:

```sh
xcodebuild -project Framewise.xcodeproj -scheme Framewise -destination 'platform=macOS' -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO test
```

## Architecture

- `Sources/FramewiseCore` — versioned project and timeline values, edit validation, SRT handling, AVFoundation media inspection and composition export.
- `Sources/FramewiseApp` — SwiftUI/AppKit window, editor state, and panel interactions.
- `Tests/FramewiseCoreTests` — rational timing, split behavior, caption parsing, validation, and persistence tests.

The project document is authoritative. Timeline positions are integer frames at the project frame rate; source media in-points are rational `CMTime` values. Source files are referenced by filesystem path and are never modified by normal editing.

See [ARCHITECTURE.md](Documentation/ARCHITECTURE.md) for timing rules and known limits.
