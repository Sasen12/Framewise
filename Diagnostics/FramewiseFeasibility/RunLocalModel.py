#!/usr/bin/env python3
"""One bounded Gemma plan + one bounded review for the diagnostic sandbox."""
import argparse
import json
import os
import subprocess
import threading
import time
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
EVIDENCE = ROOT / "Diagnostics/FramewiseFeasibility/evidence.json"
SWIFT_RUNNER = ROOT / "build/FramewiseFeasibilitySandbox"
FRAMEWORKS = ROOT / "build/DerivedDataRuntimeFillerCorrection/Build/Products/Debug"
OUTPUTS = ROOT / "build"

TOOLS_PLAN = [
    {"type": "function", "function": {"name": "make_rough_cut", "description": "Create a reviewable rough cut by selecting complete passage IDs in narrative order. Never provide timestamps or fabricate speech.", "parameters": {"type": "object", "properties": {"passage_ids": {"type": "array", "minItems": 1, "maxItems": 8, "items": {"type": "string", "enum": ["B008", "B010", "B015", "B035", "B036", "B042", "B045", "B056"]}}, "intent": {"type": "string", "maxLength": 300}, "summary": {"type": "string", "maxLength": 700}}, "required": ["passage_ids", "intent", "summary"], "additionalProperties": False}}},
    {"type": "function", "function": {"name": "add_cutaway", "description": "Place a cutaway over a selected spoken passage. Choose only footage supported by its visual evidence; contextual/illustrative footage must not imply the specific brake-pad incident.", "parameters": {"type": "object", "properties": {"segment_id": {"type": "string", "enum": ["S008", "S021"]}, "passage_id": {"type": "string", "enum": ["B008", "B010", "B015", "B035", "B036", "B042", "B045", "B056"]}, "rationale": {"type": "string", "maxLength": 180}}, "required": ["segment_id", "passage_id", "rationale"], "additionalProperties": False}}}
]
TOOLS_REVIEW = [{"type": "function", "function": {"name": "review_decision", "description": "Review the compiled draft once. Retain it or make one targeted dialogue correction using supplied passage IDs.", "parameters": {"type": "object", "properties": {"action": {"type": "string", "enum": ["retain", "extend", "replace", "remove", "reorder"]}, "passage_id": {"type": ["string", "null"], "enum": ["B008", "B010", "B015", "B035", "B036", "B042", "B045", "B056", None]}, "other_id": {"type": ["string", "null"], "enum": ["B008", "B010", "B015", "B035", "B036", "B042", "B045", "B056", None]}}, "required": ["action", "passage_id", "other_id"], "additionalProperties": False}}}]

SYSTEM_PLAN = """You are editing a short documentary profile from a fixed local evidence packet. Make a coherent, engaging cut with a clear opening, progression and conclusion. Choose only supplied complete passage IDs, keep the intended meaning and causal context, and do not infer factual details that the automatic transcript does not establish. Evidence notes are limited to individual inspected stills. Consider useful contextual cutaways, but do not force them. The first and last selected passages should serve as opening and conclusion. Prioritize editorial quality over runtime. Use the supplied editing tools; never estimate seconds or frame counts. One rough cut and any optional cutaway decisions are enough."""
SYSTEM_REVIEW = """You are reviewing one compiled short documentary draft. Focus on narrative coherence, whether the opening makes sense without missing context, complete spoken thoughts, conclusion, transitions, visual relevance and unsupported claims. Transcript wording is automatic and unverified against source audio. A flawed but coherent draft may be retained. Choose retain unless one supplied-ID correction clearly improves it. Make at most one targeted correction; do not invent or rewrite dialogue. Do not use timestamps."""

class Sampler:
    def __init__(self):
        self.samples = []
        self.stop_event = threading.Event()
        self.thread = threading.Thread(target=self.run, daemon=True)

    def run(self):
        while not self.stop_event.is_set():
            try:
                rows = subprocess.check_output(["ps", "-axo", "rss=,command="], text=True).splitlines()
                rss = [int(row.strip().split(None, 1)[0]) for row in rows
                       if "ollama" in row.lower() and ("runner" in row.lower() or "llama" in row.lower())]
                vm = subprocess.check_output(["vm_stat"], text=True)
                pages = next((int(line.split(":")[1].strip().rstrip(".")) for line in vm.splitlines()
                              if line.startswith("Pages free:")), None)
                self.samples.append({"time": time.time(), "runnerRSSMiB": max(rss) / 1024 if rss else None,
                                     "freePages": pages, "freeMiB": pages * 16384 / 1048576 if pages is not None else None})
            except Exception:
                pass
            self.stop_event.wait(0.5)

    def start(self): self.thread.start()
    def stop(self):
        self.stop_event.set()
        self.thread.join(timeout=2)

def chat(model, messages, tools, maximum_tokens=1024):
    body = {"model": model, "messages": messages, "tools": tools, "stream": False,
            "think": False, "keep_alive": "2m",
            "options": {"temperature": 0, "num_ctx": 12288, "num_predict": maximum_tokens}}
    req = urllib.request.Request("http://127.0.0.1:11434/api/chat", data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json"}, method="POST")
    start = time.perf_counter()
    with urllib.request.urlopen(req, timeout=300) as response:
        result = json.loads(response.read())
    result["wall_seconds"] = time.perf_counter() - start
    return result

def tool_calls(result):
    return [(c.get("function", {}).get("name"), c.get("function", {}).get("arguments", {}))
            for c in result.get("message", {}).get("tool_calls", [])]

def save_json(path, value):
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n")

def render(model, plan_path, project_path):
    env = dict(os.environ)
    env["DYLD_FRAMEWORK_PATH"] = str(FRAMEWORKS)
    proc = subprocess.run([str(SWIFT_RUNNER), "--render", str(plan_path), str(project_path)],
                         cwd=ROOT, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=True)
    (OUTPUTS / f"FramewiseFeasibility_{model.replace(':','-')}_render.log").write_text(proc.stdout)
    return proc.stdout

def apply_review(plan, args):
    action, first, second = args.get("action"), args.get("passage_id"), args.get("other_id")
    ids = plan["orderedPassageIDs"]
    if action == "retain": return True
    if action == "extend" and first in {p["id"] for p in json.loads(EVIDENCE.read_text())["passages"]} and first not in ids and second in ids:
        ids.insert(ids.index(second), first)
    elif action == "replace" and first in ids and second in {p["id"] for p in json.loads(EVIDENCE.read_text())["passages"]} and second not in ids:
        ids[ids.index(first)] = second
    elif action == "remove" and first in ids and len(ids) > 2:
        ids.remove(first)
    elif action == "reorder" and first in ids and second in ids and first != second:
        ids.remove(first)
        ids.insert(ids.index(second), first)
    else:
        return False
    plan["orderedPassageIDs"] = ids
    return True

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--model", default="gemma4:12b-it-qat")
    parser.add_argument("--project", default="build/FramewiseWorkrooReviewCorrectionGemma12B.frameproj")
    parser.add_argument("--review-only", action="store_true", help="Review the already rendered saved plan without repeating planning.")
    args = parser.parse_args()
    evidence = json.loads(EVIDENCE.read_text())
    output_base = f"FramewiseFeasibility_{args.model.replace(':','-')}"
    plan_path = OUTPUTS / f"{output_base}.plan.json"
    metrics = {"model": args.model, "contextTokens": 12288, "temperature": 0,
               "think": False, "generationLimit": 1024, "reviewGenerationLimit": 256,
               "retryLimit": 0, "requests": [],
               "evidence": str(EVIDENCE), "toolDefinitions": TOOLS_PLAN + TOOLS_REVIEW}
    sampler = Sampler(); sampler.start()
    start = time.perf_counter()
    try:
        if args.review_only:
            plan = json.loads(plan_path.read_text())
            metrics["planningMetrics"] = "Not persisted by the first diagnostic process, which stopped at the compiler precondition; plan itself was saved and reused without regeneration."
        else:
            first = chat(args.model, [
                {"role": "system", "content": SYSTEM_PLAN},
                {"role": "user", "content": "CREATIVE BRIEF AND FIXED EVIDENCE\n" + json.dumps(evidence, ensure_ascii=False)}
            ], TOOLS_PLAN)
            metrics["requests"].append({"stage": "create", "modelWallSeconds": first["wall_seconds"],
                "totalDurationSeconds": first.get("total_duration", 0)/1e9,
                "promptTokens": first.get("prompt_eval_count"), "outputTokens": first.get("eval_count"),
                "toolCalls": tool_calls(first), "content": first.get("message", {}).get("content", "")})
            calls = tool_calls(first)
            rough = next((a for n,a in calls if n == "make_rough_cut"), None)
            if not rough:
                raise RuntimeError("Gemma did not call make_rough_cut; no retry was attempted.")
            cutaways = []
            for name, call_args in calls:
                if name == "add_cutaway":
                    cutaways.append({"segmentID": call_args["segment_id"], "overPassageID": call_args["passage_id"], "rationale": call_args["rationale"]})
            plan = {"model": args.model, "intent": rough["intent"], "summary": rough["summary"],
                    "orderedPassageIDs": rough["passage_ids"], "cutaways": cutaways, "openingTitleText": None}
            save_json(plan_path, plan)
            # Persist the completed plan response before any compiler/export step.
            save_json(OUTPUTS / f"{output_base}.metrics.json", metrics)
            render(args.model, plan_path, ROOT / args.project)
        draft_path = OUTPUTS / f"{output_base}.draft.json"
        draft = json.loads(draft_path.read_text())
        review = chat(args.model, [
            {"role": "system", "content": SYSTEM_REVIEW},
            {"role": "user", "content": "FIXED EVIDENCE\n" + json.dumps(evidence, ensure_ascii=False) +
             "\n\nCOMPILED DRAFT (inspect_draft result)\n" + json.dumps(draft, ensure_ascii=False) +
             "\nChoose review_decision once. No retry."}
        ], TOOLS_REVIEW, maximum_tokens=256)
        metrics["requests"].append({"stage": "review", "modelWallSeconds": review["wall_seconds"],
            "totalDurationSeconds": review.get("total_duration", 0)/1e9,
            "promptTokens": review.get("prompt_eval_count"), "outputTokens": review.get("eval_count"),
            "toolCalls": tool_calls(review), "content": review.get("message", {}).get("content", "")})
        review_call = next((a for n,a in tool_calls(review) if n == "review_decision"), None)
        decision_valid = bool(review_call and apply_review(plan, review_call))
        metrics["reviewDecisionValid"] = decision_valid
        metrics["reviewMutationApplied"] = bool(decision_valid and review_call.get("action") != "retain")
        metrics["reviewDecision"] = review_call
        if metrics["reviewMutationApplied"]:
            save_json(plan_path, plan)
            render(args.model, plan_path, ROOT / args.project)
        metrics["finalDraft"] = json.loads(draft_path.read_text())
        metrics["elapsedSeconds"] = time.perf_counter() - start
    finally:
        sampler.stop()
    metrics["memorySamples"] = sampler.samples
    valid = [s["runnerRSSMiB"] for s in sampler.samples if s["runnerRSSMiB"] is not None]
    metrics["peakSampledRunnerRSSMiB"] = max(valid) if valid else None
    free = [s["freeMiB"] for s in sampler.samples if s["freeMiB"] is not None]
    metrics["minimumSampledFreePagesMiB"] = min(free) if free else None
    save_json(OUTPUTS / f"{output_base}.metrics.json", metrics)
    print(json.dumps({k:v for k,v in metrics.items() if k not in ("toolDefinitions", "memorySamples")}, indent=2))

if __name__ == "__main__":
    main()
