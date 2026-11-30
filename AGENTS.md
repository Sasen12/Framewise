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

## Native macOS UI rebuild
- Continue from the original master specification and `Documentation/ARCHITECTURE.md`.
- Preserve the editing engine, project compatibility, existing editing behavior, and regression coverage while changing the frontend.
- Apply all three installed design references throughout major UI work: `/Users/sasen/.agents/skills/macos-app-design/SKILL.md`, `/Users/sasen/.agents/skills/swiftui-pro/SKILL.md`, and `.agents/skills/ui-ux-pro-max/SKILL.md`.
- Prefer native macOS workspace, toolbar, menu, keyboard, resizing, typography, and Inspector conventions over web or mobile patterns.
- Compare actual running Framewise screens against documented professional editor references and actual Workroo footage; record findings and decisions in `UI_RESEARCH.md`.
- Keep controls functional, preserve the local-first backend, and update `guide.md` at meaningful checkpoints.

## Project-wide local AI editing
- The current workspace composition and visual direction are accepted. Finish only the already-started proportion, Inspector, and file-opening refinements; freeze major UI redesign while the local editing engine advances.
- Build toward a single-brief project workflow that analyses all footage, transcripts, audio, existing timeline content, and the brief, then creates an editable multitrack documentary timeline.
- Keep planning staged and bounded for smaller local models. The final edit plan must be structured, validated against current project IDs/ranges, deterministic when compiled, reviewable, reversible, and applied as one undoable project edit.
- Use local processing only. Select models with the Mac's 16 GB unified-memory budget in mind; do not load the 9.8 GB model by default or hold multiple large models at once.
- Use the actual Workroo documentary as the primary benchmark. Evaluate story coherence, pacing, transcript/caption alignment, B-roll relevance, audio continuity, and export quality; successful command execution alone is not an editorial pass.
- Preserve the editing engine's established preview/export parity, project compatibility, recovery behavior, and regression suite while extending it.
- Keep source media, sampled frames, and audio on-device. Send the local model bounded text and locally derived visual labels, never source paths or raw frames.
- Treat Vision's sparse frame classifications as weak evidence. Do not claim a cutaway is editorially relevant until sampled footage and timeline placement are visually reviewed.
- If a model omits optional presentation values, use bounded deterministic defaults only for non-editorial formatting such as title duration; reject invalid IDs, unsupported edits, source ranges, and stale project state.
- A schema-valid plan is not a finished edit. Review the actual Workroo timeline and render for narrative, pacing, caption accuracy, picture/sound continuity, B-roll match, and export quality.
