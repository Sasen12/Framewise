# Framewise v1 Beta 2

> **Install notice:** This beta is ad-hoc signed, but not Developer ID signed or notarized. macOS may show a cannot-verify warning.

Beta 2 improves first-run setup and focused Mentor editing:

- Framewise now detects compatible Ollama models that are already installed and lets you use one without downloading it again. Skipping AI keeps manual editing available.
- A folder you explicitly select for project media remains authorized after quitting and reopening Framewise, reducing repeated macOS access prompts.
- The Mentor uses one composer for advice and edit requests. Questions remain read-only; supported edits are shown for review and require Apply. Undo restores an applied edit.

## Requirements and installation

- macOS 14 or later; 16 GB unified memory is the baseline for 4K and local AI performance depends on the chosen model.
- The packaged app contains arm64 and x86_64 builds. Runtime verification was performed on Apple silicon; Intel runtime is not verified.
- Open the DMG and drag Framewise to Applications. No AI model is bundled.

The local AI Mentor uses a compatible Ollama model. You can reuse a detected model or choose whether to download one. Manual editing works without AI setup.

## Known limitations

- The app is ad-hoc signed but not Developer ID signed or notarized; macOS may warn or block launch.
- Full-timeline audiovisual review and autonomous documentary editing remain experimental. Review and approve every proposed edit.
- Audio export protection is a sample-peak check, not true-peak metering or automatic limiting.
- Proxy workflows and some FCPXML title/color effects remain limited.

**Download Beta 2 DMG:** [Framewise v1.0.0 Beta 2](https://github.com/Sasen12/Framewise/releases/download/v1.0.0-beta.2/Framewise-v1.0.0-beta.2-UNSIGNED-UNNOTARIZED.dmg). SHA-256: `1872e332c84ef3f50ed2f6472ae0a7b6c048b7911171d7f79d1489c94ae5aeb3`.
