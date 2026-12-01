# Framewise feasibility sandbox

This folder contains the bounded editorial diagnostic requested in the fundamental-feasibility brief. It does not alter or replace the production editor.

## Contents

- `FramewiseFeasibilitySandbox.swift` prepares the fixed evidence packet and routes a selected-ID plan through Framewise's existing compiler, project validator, save format, and preview exporter.
- `RunLocalModel.py` makes one Gemma rough-cut request and one review request with no retry. Its two function schemas use the same field names and limits as the in-session control plan.
- `evidence.json` contains the shared brief, eight selectable passages, adjacent context, and two short footage candidates. Speech is cached Apple Speech output and has not been checked against human ground truth. The visual notes cover one frame per candidate only.
- `gemma4_plan.json`, `gemma4_draft.json`, and `gemma4_review_decision.json` preserve the local model's decision and compiled result.
- `gpt6_control_plan.json`, `gpt6_control_draft.json`, and `gpt6_control_review.json` preserve the in-session control decisions; the two contact sheets show the actual exported frames.

## Rebuild evidence and sandbox

From the project root:

```sh
swiftc -parse-as-library \
  -F 'build/DerivedDataRuntimeFillerCorrection/Build/Products/Debug' \
  -framework FramewiseCore \
  Sources/FramewiseApp/ProjectEditorialMediaPreparer.swift \
  Diagnostics/FramewiseFeasibility/FramewiseFeasibilitySandbox.swift \
  -o build/FramewiseFeasibilitySandbox

DYLD_FRAMEWORK_PATH='build/DerivedDataRuntimeFillerCorrection/Build/Products/Debug' \
  build/FramewiseFeasibilitySandbox \
  build/FramewiseWorkrooReviewCorrectionGemma12B.frameproj
```

This reuses the transcript cache. It reported 12 cache hits, zero new transcription jobs, 366 timed cues, eight selected passages, and two footage segments.

## Run local Gemma

The installed model is `gemma4:12b-it-qat`. This makes two local chat requests, with 12,288 context, temperature 0, thinking off, and no retries:

```sh
python3 Diagnostics/FramewiseFeasibility/RunLocalModel.py
```

Use `--review-only` only when a plan and its compiled `.draft.json` already exist. The first diagnostic run hit an invalid `primaryAssetID` precondition after saving its plan. The precondition was fixed in the sandbox (not production); that saved plan was compiled and rendered without regenerating it. The review call was then run once. The plan-stage timing was lost before metrics were persisted; see `Documentation/FRAMEWISE_FEASIBILITY.md`.

## Render the control plan

```sh
DYLD_FRAMEWORK_PATH='build/DerivedDataRuntimeFillerCorrection/Build/Products/Debug' \
  build/FramewiseFeasibilitySandbox --render \
  Diagnostics/FramewiseFeasibility/gpt6_control_plan.json \
  build/FramewiseWorkrooReviewCorrectionGemma12B.frameproj
```

Exports and saved projects are written to the ignored `build/` folder. Do not commit the large `.mov` outputs. No raw footage or source audio is included in this folder.
