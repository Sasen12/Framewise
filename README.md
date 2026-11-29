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
- Optional local Ollama creative plans for the selected clip: reviewable, schema-checked color/gain/fade/title actions applied as one undoable edit.
- Integer frame positions with rational source media times, splitting, trimming, deletion, undo, and redo.
- SRT import/export and frame-positioned caption blocks.
- Optional Apple SpeechAnalyzer transcription for the selected timeline clip, with explicit language assets, cancellable two-minute audio chunks, overlapping-boundary de-duplication, editable timed caption drafts, one-step Apply, and draft SRT export.
- Reviewable cuts for specified filler words when on-device transcription supplies an individual word time range; grouped spans are skipped, edits ripple all tracks and update matching subtitle text.
- Transcript search, cue selection and seeking, text correction, and one-step ripple cutting across linked tracks with caption remapping.
- FCPXML 1.10 timeline export with source file references, frame-accurate trims, separate video/audio lanes, supported transforms/fades/gain, and a collision-safe companion SRT.
- Project save/reopen with an explicit schema version and validation.
- Debounced local recovery checkpointing for unsaved edits, with a restore/discard prompt at launch.
- Save, discard, or cancel before New/Open replaces unsaved changes.
- QuickTime movie export using AVFoundation with a companion `.srt` file.

This is an early working editor, not a finished professional product. Color correction currently covers exposure, contrast and saturation; proxy workflows, recovery history and broader keyboard editing remain incomplete. Quiet-pause detection and specified filler-word cuts are implemented, but both inspector workflows still need a direct hands-on pass. Transcript cues can be marked important, selected into a separate project, and rearranged by whole non-overlapping passages. Timeline markers are implemented and covered by model/export tests, but their new ruler and Inspector controls still need a direct UI pass. FCPXML title and color filters are not exported; linked-group identities and source timecode origins are not saved by the current project schema. Markers at or beyond the final exported clip frame are omitted with a warning. Export warnings explain these limits. A prior representative document passed Apple’s FCPXML 1.10 DTD, but the new marker-bearing output has not yet been revalidated or imported into DaVinci Resolve or Final Cut Pro. Local transcription uses Apple's SpeechAnalyzer on macOS 26 or later; speech assets are managed by macOS and downloaded only after the user chooses Install. The Ollama assistant is limited to a selected clip and its linked audio/caption context. One live Qwen2 7B request used an editor-marked quote to generate a title plan that passed the deterministic compiler; it ran against a synthetic in-memory project and the model was unloaded afterwards. Broader model quality, longer prompts, and sustained memory/thermal behavior remain unmeasured. Framewise does not download models. The meter reports the highest adjusted per-track level while clips play; it is not a summed master-bus or true-peak meter. Hands-on review of transcript passage reordering, quiet-pause and filler-word controls, marker controls, and selected-clip shortcut interactions remains open.

## Verification

On 29 November 2026, the app built on an Apple Silicon MacBook Pro running macOS 27.0.1 with Xcode 27.2. The latest direct test run reports 63 passing tests, with no failures. This includes recovery, project compatibility, transitions, title and color models, waveform, loudness, quiet-pause threshold/duration/padding and AVAssetReader range analysis, exact timed filler-word matching and punctuation cleanup, inward frame mapping, partial-caption ripple timing, constrained creative-plan compilation, important-caption persistence and prioritization, transcription timing, transcript ripple/assembly/reorder edits, FCPXML lane/timing and marker export, marker persistence/validation/ripple/assembly behavior, and timeline drop/snap geometry.

A hands-on transcript workflow check on a disposable 10-second synthetic project marked two cues important, selected them, built a separate 2.2-second cut, saved it to a new `.frameproj`, reopened it, and confirmed the title/captions and linked interview picture/audio in preview. The 640×360 H.264/AAC export decoded fully. The source project SHA-256 stayed `bf565c383c661be990e3a18073b3c4b20a56a47cd24fc674b070850105b1c20e`. This verifies the basic keep/assembly and project-safety path; passage reordering controls still need a direct UI pass.

The local Workroo interview imported by reference (7.92 GB, 3840×2160, 25 fps, 10:44.160). A five-second export with 271 caption cues was decoded and checked at 1.5, 2.48, and 4.5 seconds to verify cue timing and hide behavior. A separate title overlay rendered at 4K; hiding its graphics track removed the title while leaving captions intact. Synthetic multitrack renders also verified B-roll over interview video, continuous interview audio, and track muting. A five-second player harness confirmed the preview video composition runs and the live meter follows a +6 dB clip gain change. Loudness analysis was checked with a generated tone-plus-silence WAV. Color adjustment and styled text were checked in rendered footage, including a five-second 4K Workroo clip with matching title/caption overlays; the clip decoded fully and peaked at 108 MB RSS / 485 MB footprint in this short run.

A read-only 30-second Workroo transcription run returned 83 timed recognition runs, including 81 individually timed words and 3 exact filler-word matches; no transcript text was printed. A 120-second silence scan found no candidate pauses below −27 dBFS and one 0.66-second candidate at −24 dBFS, so noisy interview audio can require a higher threshold and careful candidate review. Neither check changed the source media or project.

A local full-length benchmark export completed in 224 seconds. The 1.87 GB result contains 16,104 4K/25 fps H.264 frames, stereo 48 kHz AAC, the 271 supplied burned-in captions, and a short title. FFmpeg decoded the entire file. Source and rendered audio both measured −13.0 LUFS integrated with 8.3 LU loudness range. Export peak footprint was 1.30 GB (633 MB maximum RSS). This is the single-clip rendering path; it does not verify the Workroo review cut, full-duration dialogue-to-caption sync, complex multitrack effects, or long-session thermal behaviour.

The Apple on-device transcriber processed the full 10:44.160 Workroo interview in 13.6 seconds, producing 345 editable timed caption cues. It used six source-range audio chunks capped at 120 seconds with 1.5 seconds of overlap; the benchmark draft is under ignored `build/WorkrooLocalTranscriptionDraft.srt`. The measured app process reached 40.6 MB maximum RSS; macOS runs speech inference outside the app process, so this is not a total system-memory measurement. No speech model or third-party package was downloaded. Comparing a few points with the supplied 271-cue transcript showed meaningful wording differences, so this is a functional pipeline benchmark, not an accuracy approval or a replacement for reviewing the supplied transcript.

These short renders do not establish full-length export reliability, extended-session memory or thermal performance, or the full Workroo documentary benchmark.

The local planner tests use a deterministic provider and wire-level HTTP mock, and reject remote Ollama hosts and edit operations outside the supported contract. A live Qwen2 7B request was also generated, reviewed and compiled against a synthetic project. The SpeechAnalyzer transcription path was exercised against synthetic spoken audio and the full Workroo interview with an already-installed language asset; language download was not exercised.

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
