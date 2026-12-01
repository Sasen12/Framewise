# Framewise Agent Instructions

## Graphify
- Use Graphify when the user explicitly requests it, including `/graphify` or a direct request to update/refresh the project graph.
- If Graphify cannot be invoked in this environment, do not substitute another workflow.

## guide.md handoff (mandatory)
- Keep `guide.md` as the live development handoff and ensure its Goal matches the active work.
- Before finishing or pausing, update `guide.md` with goal, progress, decisions, artifacts/current files, next steps, and blockers.
- Checkpoint at meaningful milestones, not only at the end. Keep each checkpoint concrete and concise.
- Keep the Status line current: ACTIVE, PAUSED, BLOCKED, or DONE.
- The helper is `~/.Codex/scripts/handoff.sh {init|read|write|log|status|stop}`; `write` reads stdin.

## Native macOS UI overhaul
- Continue from the original master specification, the latest product direction, and `Documentation/ARCHITECTURE.md`.
- Redesign the actual project library, setup, editing workspace, Inspector, timeline, assistant and export flows. Preserve the editing engine, project compatibility and working editing behavior.
- Use the installed DaVinci Resolve as the primary hands-on interface reference. Final Cut Pro and Premiere Pro are secondary references researched through official materials because they are not installed.
- Apply all three design references throughout major UI work: `/Users/sasen/.agents/skills/macos-app-design/SKILL.md`, `/Users/sasen/.agents/skills/swiftui-pro/SKILL.md`, and `.agents/skills/ui-ux-pro-max/SKILL.md`.
- Prefer native macOS workspace, toolbar, menu, keyboard, resizing, typography and Inspector conventions. Keep controls real and discoverable; do not show unsupported operations as active controls.
- First overhaul the editing screens and interactions. After that work, create the Framewise app icon/mark for the macOS Dock and a branded project-library banner. Do not put the logo inside the editing workspace.
- Compare actual running Framewise screens against the Resolve tour and documented official references; record concrete decisions in `UI_RESEARCH.md`.
- Preserve local-first processing and user control. Update `guide.md` at meaningful checkpoints and before pausing.

## Local AI editing mentor and copilot
- Framewise is a professional local-first editor with an interactive AI mentor/copilot. The user remains in creative control; autonomous project-wide editing remains an optional long-term capability.
- Keep the editor useful when AI setup is skipped or no model is installed. Reuse the current local AI infrastructure without hardcoding a model provider.
- Treat the latest matched editorial evidence as a limitation report, not a quality claim. Preserve strict project/range validation, deterministic edits, reversible application and source-media protection.
- Preserve preview/export parity, project compatibility, recovery behavior and regression coverage while changing the UI.
- Keep source media, sampled frames and audio on-device. Send local models bounded text and locally derived visual labels, never source paths or raw frames.
- Treat sparse Vision classifications as weak evidence. Do not claim a cutaway is editorially relevant until its placement is visually reviewed.
- Review the actual Workroo timeline and rendered output for story, pacing, captions, sound continuity, B-roll and export quality; technically valid output alone is not an editorial pass.
