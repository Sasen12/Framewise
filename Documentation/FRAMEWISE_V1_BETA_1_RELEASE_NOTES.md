# Framewise v1 Beta 1

**Tag:** `v1.0.0-beta.1`
**Status:** Prerelease published; no macOS installer is attached yet.

## What ships

- Native macOS editor with a multitrack timeline, clip transforms, titles, editable captions, audio controls, color adjustments, and QuickTime export with companion SRT.
- Optional local AI Mentor for focused clip guidance and reviewable, undoable edits. Manual editing works without AI setup.

## Requirements

- macOS 14.0 or later.
- Universal app for Apple silicon and Intel Macs.
- 16 GB unified memory is the baseline for 4K work; local model requirements vary. No language or vision model is bundled.

## Install

No installer is attached to this release yet. The local DMG is unsigned and unnotarized, so do not use it or bypass Gatekeeper. Installation steps will be added when a trusted package is available.

## Mentor limits

Mentor uses a compatible local Ollama model when configured. It can answer bounded questions and prepare focused reviewable edits. Full-project documentary construction and full-timeline audio/visual review are not finished product capabilities. Review every proposal before applying it.

## Known limitations

- Autonomous project-wide editing is experimental and has not passed the Workroo documentary quality benchmark.
- Audio protection is an offline sample-peak check, not true-peak metering or automatic limiting.
- This beta does not include proxy media workflows; FCPXML round-tripping and some title/color effect export remain limited.

**Download DMG:** Not available yet. The unsigned DMG is intentionally withheld pending Developer ID signing, notarization, and clean-install verification.
