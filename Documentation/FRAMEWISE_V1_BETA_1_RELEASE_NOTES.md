# Framewise v1 Beta 1

**Tag:** `v1.0.0-beta.1`
**Status:** Prerelease published; the Beta 1 DMG is attached.

## What ships

- Native macOS editor with a multitrack timeline, clip transforms, titles, editable captions, audio controls, color adjustments, and QuickTime export with companion SRT.
- Optional local AI Mentor for focused clip guidance and reviewable, undoable edits. Manual editing works without AI setup.

## Requirements

- macOS 14.0 or later.
- Universal app for Apple silicon and Intel Macs.
- 16 GB unified memory is the baseline for 4K work; local model requirements vary. No language or vision model is bundled.

## Install

Open the DMG and drag Framewise to Applications. This beta is unsigned and not notarized; macOS may warn or block launch. No Gatekeeper workaround is provided.

## Mentor limits

Mentor uses a compatible local Ollama model when configured. It can answer bounded questions and prepare focused reviewable edits. Full-project documentary construction and full-timeline audio/visual review are not finished product capabilities. Review every proposal before applying it.

## Known limitations

- Autonomous project-wide editing is experimental and has not passed the Workroo documentary quality benchmark.
- Audio protection is an offline sample-peak check, not true-peak metering or automatic limiting.
- This beta does not include proxy media workflows; FCPXML round-tripping and some title/color effect export remain limited.

**Download DMG:** [Framewise v1.0.0 Beta 1](https://github.com/Sasen12/Framewise/releases/download/v1.0.0-beta.1/Framewise-v1.0.0-beta.1-UNSIGNED-UNNOTARIZED.dmg). SHA-256: `471c0225a272fb435519cb798233a7f33f0087427f4650d4616a41b25417f946`.

This packaged app was verified to contain version 1.0.0, build 1, with a minimum deployment target of macOS 14.0 and both Apple silicon and Intel architectures. The DMG structure was checked, but a clean-profile Gatekeeper launch and full manual-edit workflow on the exact package were not verified; `spctl` rejects this ad-hoc signed build as having no usable signature.
