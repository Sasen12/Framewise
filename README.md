[![Framewise beta preview — product interface](Documentation/FramewiseBetaHero.png)](https://framewise-beta.netlify.app/)

**Preview:** [framewise-beta.netlify.app](https://framewise-beta.netlify.app/) · **Releases:** [GitHub prereleases](https://github.com/Sasen12/Framewise/releases)

# Framewise

Framewise is a local-first video editor for macOS with a multitrack timeline, source and program viewers, captions and titles, color and audio controls, and QuickTime export.

## Beta 2

[Download the Framewise v1 Beta 2 DMG](https://github.com/Sasen12/Framewise/releases/download/v1.0.0-beta.2/Framewise-v1.0.0-beta.2-UNSIGNED-UNNOTARIZED.dmg) · [Release notes](https://github.com/Sasen12/Framewise/releases/tag/v1.0.0-beta.2)

**Install notice:** This beta is not Developer ID signed or notarized. macOS may show a cannot-verify warning.

Beta 2 improves first-run discovery of installed Ollama models, persistent access to user-selected media folders, and reviewable AI Mentor edits. Manual editing remains available without AI.

## Requirements and installation

- macOS 14 or later; 16 GB unified memory is the baseline for 4K editing and local AI use varies by model.
- The app contains arm64 and x86_64 builds. The packaged beta was runtime-tested on Apple silicon; Intel runtime is not yet verified.
- Open the DMG and drag Framewise to Applications. No model is bundled.

Framewise can reuse a compatible model already installed in Ollama. Model downloads are optional and require the user's choice. Media analysis and inference stay on-device. The Mentor gives bounded advice and prepares focused edits for review before Apply; full-timeline audiovisual review and autonomous documentary editing remain experimental.

## Documentation

- [Current capabilities and known limitations](Documentation/CURRENT_CAPABILITIES.md)
- [Architecture and project format](Documentation/ARCHITECTURE.md)
- [Editorial benchmark findings](Documentation/WORKROO_BENCHMARK.md)
- [All GitHub releases](https://github.com/Sasen12/Framewise/releases)
