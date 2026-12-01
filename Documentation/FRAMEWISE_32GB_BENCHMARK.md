# Portable Framewise local-model benchmark — 32 GB Mac

**Purpose:** run a small, reproducible editorial decision comparison on a 32 GB Apple Silicon Mac after the human transcript corrections are available. This is a procedure, not a claim that 32 GB compatibility or improved editorial quality has already been verified.

## Current hardware evidence

The only measured configuration in this intervention is the 16 GB development Mac. The matched Gemma 12B run used a 12,288-token context; sampled Ollama runner RSS peaked at 8,464.5 MiB and sampled free memory fell to 123 MiB. This demonstrates that the configuration can run, but has uncomfortable headroom. It does not establish sustained performance during concurrent editing.

The existing hardware policy in Sources/FramewiseCore/LocalAIConfiguration.swift is based on physical and currently available memory, model-reported context, quality preset, and a conservative model-size estimate. Its catalog is not empirical compatibility data:

| Physical memory | Current catalog recommendation behavior | Balanced-context preset ceiling before live-memory/model caps | Verification |
| --- | --- | ---: | --- |
| 16 GB | 4B Qwen/Gemma candidates | 16,384 tokens | Gemma 12B was measured at 12,288; minimum sampled free memory was 123 MiB |
| 24 GB | Still only the 4B candidates: 9B/12B catalog entries currently declare 32 GB minimum | 24,576 tokens | Untested |
| 32 GB | 9B and 12B entries become eligible | 32,768 tokens | Untested |
| 64 GB | 20B–27B entries can fit the catalog's 35% package-size estimate | 32,768 tokens | Untested |

Fast uses a 4,096-token preset. Maximum Quality can request a larger hardware-derived context, capped at 131,072 and then reduced by the selected model and currently available memory. Actual context is not a promise that a model will fit or perform well. The 24 GB catalog gap is a configuration limitation to evaluate later; it should not be fixed by assuming the 12B model is safe. Download package size is only a lower-bound estimate of runtime memory.

No 24 GB, 32 GB, or 64 GB machine has been tested. A larger memory pool can permit a larger model or more context, but this project has no evidence yet that it improves creative judgement. Model architecture, quantization, prompt adherence, transcript quality, and footage evidence still matter.

## Controlled 32 GB procedure

### Before the run

1. Use the same source project and cached evidence as the 16 GB diagnostic. Do not re-import or re-analyse unchanged footage.
2. Apply only human-verified transcript corrections. Preserve the speaker’s exact words and source ranges; keep uncertain words marked rather than inferred.
3. Record the Framewise commit, macOS version, chip, physical memory, available-memory state, model tag/digest/quantization, and whether the model was already installed. Do not download anything without explicit approval.
4. Save a copy of the evidence packet and record its SHA-256. Keep the brief, corrected transcript passages, passage IDs, adjacent context, visual descriptions, footage IDs, tool schemas, output limits, and temperature identical across decision makers.
5. Use a single already-installed local model supported by the 32 GB machine. Run models sequentially, not concurrently. Record the context and quality preset actually sent. If the exact model settings cannot be matched, label the comparison as non-matched.

Suggested preflight commands:

~~~sh
sw_vers
sysctl -n hw.memsize
memory_pressure
ollama list
ollama show <installed-model-tag>
ollama ps
df -h "$HOME"
~~~

Replace <installed-model-tag> with an existing Ollama model. These commands inspect the machine; they do not install or download a model.

### One bounded decision test

1. Give the local model and the GPT control the same corrected transcript passages, candidate IDs, visual evidence, creative brief, and constrained editing tools.
2. Limit the test to one opening, one narrative transition, one conclusion choice, and one supporting-footage decision. Do not ask either reasoner to build a complete film.
3. Pass each accepted decision through the existing production planner, validators, compiler, and a short review preview. Do not manually edit either plan.
4. Stop after this single paired test. Do not repeat calls to chase a preferred answer and do not run a full-documentary export unless the small test shows a clear improvement.
5. Unload the local model before testing any other local model or visual model.

### Measurements to record

- Exact request count, retries, input/output tokens, and elapsed time per request.
- Peak Ollama runner RSS sampled at one-second intervals, minimum sampled free-memory or memory-pressure state, and whether the editor remained responsive.
- Transcript evidence hash, model tag/digest, quantization, context, temperature, preset, tool schema hash, and source passage/footage IDs.
- For each of the four decisions: chosen IDs/order, factual grounding, complete-thought continuity, whether the correction or cutaway survived compilation, and a short human quality score with a written reason.
- Distinguish model generation time from compilation/preview time. Report when a measurement was not collected rather than estimating it.

For a memory sample, keep a second Terminal window running this simple observer during the one test, then stop it afterward:

~~~sh
while true; do
  date '+%H:%M:%S'
  memory_pressure
  ps -axo pid,rss,comm | grep -E 'ollama|llama' | grep -v grep
  sleep 1
done
~~~

The output is a sample, not a system high-water mark. Do not compare a single app-process RSS with total unified-memory use.

## Decision gate

A larger local model earns a full documentary benchmark only if it materially improves multiple corrected-evidence decisions, follows the same constraints, preserves complete passages, and keeps the project responsive with safe memory headroom. If it does not, report the model limitation; do not compensate with more retries or another orchestration layer. If the local model improves only after transcript correction, keep evidence quality and model judgement as separate findings.

## Product direction

Until the controlled test and later genre tests establish otherwise, position the near-term product as an AI editing assistant: it can analyse local material, offer grounded editable cuts, surface transcript uncertainty, and keep the user in control. Preserve autonomous project-wide editing as the long-term objective. Do not promise professional autonomous output on 16 GB simply because a valid export can be produced.
