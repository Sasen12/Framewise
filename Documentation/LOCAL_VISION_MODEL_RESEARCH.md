# Local visual models for Framewise

Research captured 30 November 2026. This note covers model/runtime feasibility and architecture; it is not a measured Framewise benchmark. Public model scores and package sizes do not establish that a model can identify a particular Workroo action or choose an editorially valid shot.

## Findings

- **Qwen3-VL** is a current general-purpose image/video family with dense 2B, 4B, 8B, and 32B variants. Its technical report describes interleaved image/video inputs and temporal alignment. MLX Swift's current VLM package lists tested Qwen3-VL 4-bit/8-bit checkpoints, including 4B. This is the strongest candidate for a higher-quality Framewise visual pass, but Framewise has not measured its action recognition, latency, or peak memory on actual footage.
- **SmolVLM / SmolVLM2** targets constrained-device inference. Its paper reports 256M–2.2B variants and under 1 GB inference GPU memory for SmolVLM-256M. MLX Swift lists a 500M video-instruct checkpoint. This is a useful fast/low-memory candidate for shot descriptions and coarse retrieval, not yet verified for editorial grounding.
- **Qwen2.5-VL 3B and Qwen2-VL 2B** are smaller compatible alternatives listed by MLX Swift. They are fallbacks to benchmark against newer Qwen3-VL, rather than assumed defaults.
- **Gemma 3 vision 4B** is another Apple Silicon compatible image model listed by MLX Swift. Current compatibility lists are moving targets; model architecture support and an MLX checkpoint must be checked before offering a choice.
- Apple's on-device Vision classification remains a no-download baseline. In Framewise's Workroo sample it produced broad labels (for example, person/computer/machine), which were insufficient to prove an exact repair or support a dialogue-specific cutaway.

### Current Ollama candidates (30 November 2026)

- Ollama's official Qwen3.5 library lists image-capable 0.8B, 2B, and 4B variants. Published package ranges are about 1.2–1.3 GB, 2.7–3.1 GB, and 3.3–4.0 GB respectively. These are useful candidates for an Apple Silicon evaluation ladder, not measured Framewise recommendations. Start evaluation at 0.8B/2B on a 16 GB Mac; only promote a model after real footage relevance, hallucination, latency, and memory tests.
- Gemma 3n is designed for everyday devices, but Ollama lists E2B at about 7.8 GB and E4B at about 9.8 GB. The installed E4B on the benchmark Mac is therefore not a safe default for a 16 GB editor: package size is not peak memory, and the editor, decoder, context cache, and macOS need headroom. It remains installed but was not loaded for the Workroo benchmark.
- Ollama accepts image bytes in the chat request's `images` field. A Framewise adapter can stay provider-independent while sending short, ordered frame sequences to an already installed image-capable model. Keep frames bounded and local, unload the vision model before narrative planning, and label every returned description as an unverified suggestion tied to the exact segment ID.
- The current MLX Swift support registry includes Qwen3-VL 4B, Qwen2.5-VL 3B, Gemma 3 4B, and SmolVLM2 500M among its tested VLM checkpoints. This offers a future native Apple Silicon provider, but adding MLX brings its own packaging, model cache, memory lifecycle, and download-consent work. It has not yet been integrated or benchmarked in Framewise.

## Hardware guidance

- **16 GB unified memory:** keep language and vision inference sequential. Start evaluation with SmolVLM2-500M or Qwen3-VL-4B 4-bit, small 512-pixel representative frames, low image count, bounded context, and no more than one active model. The model weights alone do not represent working memory; AVFoundation decode buffers, KV cache, the editor, and macOS compete for the same pool. The current Framewise benchmark has only verified a text-only Qwen3 8B planning run on this machine, not any VLM's memory or speed.
- **32 GB and above:** offer larger visual models and more frame coverage only when the user selects them and live available-memory checks permit it. Do not encode the 16 GB limits into the provider API.
- Treat published parameter counts, quantization, and downloadable file size as recommendation hints. Measure resident/peak memory, warm and cold latency, decode throughput, and pressure on target Apple Silicon before calling a configuration supported.

## Architecture decisions

1. Keep the existing deterministic AVFoundation frame sampler as the source of frame IDs, source ranges, dimensions, and project references. A model must never invent timestamps or source coordinates.
2. Put visual inference behind a model-independent local provider protocol. The current Ollama adapter can be the first provider for already-installed image-capable models; a native MLX Swift adapter can be added behind the same contract if dependency size and model lifecycle are acceptable. Discover provider/model capabilities instead of naming Qwen in editing code.
3. Make the visual model optional and separately selectable from the narrative model. Reuse installed models; show package size and obtain explicit consent before any pull. Keep the manual editor available when the user skips setup.
4. For 16 GB systems, process bounded frame batches, then release the VLM before starting language planning. For larger machines, allow more frames and optional overlap only after measured memory budgets permit it.
5. Store model output as a provenance-bearing, explicitly **unverified visual suggestion** tied to the exact sampled frame/segment ID. It can improve search and help a reviewer inspect a candidate, but it must not become authoritative evidence merely because a model wrote it. Preserve the source frame/label and uncertainty; never let narrative text or a confident rationale upgrade an observation's status.
6. Let the finishing planner and an independent review pass inspect the actual bounded candidate frame when their selected models support images. If visual evidence is ambiguous, omit the cutaway and retain the interview. Structured output validation and the deterministic compiler remain the final gate; AI review is advisory and cannot prove correctness.
7. Use one shared editorial evidence format across Ollama, MLX, and future local runtimes. Keep provider-specific image encoding, quantization, model discovery, loading/unloading, and cancellation outside the editing engine.

## Recommended next benchmark

Use the same fixed set of Workroo source windows, exact dialogue anchors, and difficult negative examples (including a generic vehicle image paired with a brake-pad claim). Compare Apple's Vision-only baseline, a small SmolVLM2 model, and Qwen3-VL 4B using the same image size and prompt. Record per-shot precision/recall, unsupported-action hallucinations, cutaway/anchor relevance, cold/warm latency, peak memory pressure, and failure rate. Do not tune or declare a winner from a single anecdotal prompt. Do not download a model without the user's consent.

## Primary sources

- [Qwen3-VL Technical Report (arXiv)](https://arxiv.org/abs/2511.21631)
- [SmolVLM paper (arXiv)](https://arxiv.org/abs/2504.05299)
- [MLX Swift Language Models: MLXVLM README](https://github.com/ml-explore/mlx-swift-lm/blob/main/Libraries/MLXVLM/README.md)
- [MLX Swift Language Models: supported model registry](https://github.com/ml-explore/mlx-swift-lm/blob/main/skills/mlx-swift-lm/references/supported-models.md)
- [Apple Vision framework](https://developer.apple.com/documentation/vision)
- [Ollama Qwen3.5 model library and variant sizes](https://ollama.com/library/qwen3.5)
- [Ollama Gemma 3n variants and sizes](https://ollama.com/library/gemma3n)
- [Ollama vision API image input](https://ollama.com/blog/vision-models)
