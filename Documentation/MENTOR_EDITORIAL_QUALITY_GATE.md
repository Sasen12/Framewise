# Mentor editorial quality gate

This is a proposed release gate, not evidence that Mentor matches a professional. Compiler and UI tests check mechanical correctness. They do not check whether a cut preserves what the speaker meant.

## Build a frozen holdout

- Use at least 30 previously unseen, licensed projects. Include interviews, tutorials, customer stories, multilingual or accented speech that the installed recognizer supports, noisy recordings, multi-speaker footage, interrupted takes, silent footage and mixed frame rates.
- Include misleading near-matches, absent topics, competing numbers, a correction after a wrong take, conditions or negation that change the claim, and B-roll that looks plausible but shows the wrong action. Keep those examples separate from tuning footage.
- Assign each project a real brief, an explicit runtime range, required facts or beats, and forbidden implications. Keep original audio, transcript and video linked to their source timestamps. No client footage leaves the machine without permission.
- Have a professional editor make one cut per supported brief under the same footage, delivery constraints and time budget. Randomize which draft plays first. Have two qualified editors who did not make the cuts grade the renders independently, without source identities or model information. Resolve disagreements before counting critical failures.

## Score what viewers see and hear

| Criterion | What reviewers check |
| --- | --- |
| Source fidelity | Spoken quotes, quantities, attributions and meaning match the original recording, including corrections and caveats. |
| Brief and structure | The opening stands alone, the important points are present, and the sequence delivers the brief within its runtime. |
| Picture and sound | Cutaways really show the implied action, joins play cleanly, captions match speech, and dialogue stays intelligible. |
| Judgment when evidence is missing | The system declines unsupported briefs with a useful explanation instead of building a misleading cut. |
| Workflow integrity | Preview and export agree; approval, Apply, Undo and original media behave as expected. |

Suggested initial thresholds: **zero critical fidelity or unintended-edit failures**, **all absent-topic cases decline**, and **at least 90% technically releasable after routine polish** on the frozen supported briefs. Report the numerator and denominator for every result. For the professional comparison, record paired wins/ties/losses and the confidence interval; agree on acceptable parity before grading. Repeat on a separate holdout before claiming professional quality. A finite run does not establish universal reliability.

Use the existing review-before-Apply workflow until that gate is passed. Automatic B-roll remains a separate approval and accuracy question.
