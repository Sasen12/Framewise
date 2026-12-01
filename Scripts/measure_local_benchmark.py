#!/usr/bin/env python3
"""Run one local Framewise benchmark while sampling Ollama and system memory."""

import argparse
import json
import os
import re
import subprocess
import sys
import threading
import time
from pathlib import Path


def sample_processes():
    output = subprocess.run(["ps", "-axo", "pid=,rss=,command="], capture_output=True, text=True, check=False).stdout
    ollama_rss_kib = 0
    app_rss_kib = 0
    for line in output.splitlines():
        try:
            pid_text, rss_text, command = line.strip().split(None, 2)
            rss = int(rss_text)
        except (ValueError, TypeError):
            continue
        lowered = command.lower()
        if "ollama_llama_server" in lowered or "llama-server" in lowered:
            ollama_rss_kib += rss
        if "framewiseworkrooagenticbenchmark" in lowered:
            app_rss_kib = max(app_rss_kib, rss)
    return ollama_rss_kib, app_rss_kib


def sample_free_percent():
    result = subprocess.run(["memory_pressure", "-Q"], capture_output=True, text=True, check=False)
    match = re.search(r"System-wide memory free percentage:\s*(\d+)%", result.stdout + result.stderr)
    return int(match.group(1)) if match else None


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--log", required=True)
    parser.add_argument("--memory", required=True)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    command = args.command[1:] if args.command and args.command[0] == "--" else args.command
    if not command:
        parser.error("provide the benchmark executable after --")

    Path(args.log).parent.mkdir(parents=True, exist_ok=True)
    Path(args.memory).parent.mkdir(parents=True, exist_ok=True)
    samples = []
    start = time.monotonic()
    with open(args.log, "w", encoding="utf-8", buffering=1) as log, open(args.memory, "w", encoding="utf-8", buffering=1) as memory:
        process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1, env=os.environ.copy())

        def forward_output():
            assert process.stdout is not None
            for line in process.stdout:
                log.write(line)
                print(line, end="", flush=True)

        forwarder = threading.Thread(target=forward_output, daemon=True)
        forwarder.start()
        while process.poll() is None:
            elapsed = time.monotonic() - start
            runner_kib, app_kib = sample_processes()
            free_percent = sample_free_percent()
            record = {
                "elapsed_seconds": round(elapsed, 2),
                "ollama_runner_rss_mib": round(runner_kib / 1024, 1),
                "benchmark_process_rss_mib": round(app_kib / 1024, 1),
                "system_free_percent_sample": free_percent,
            }
            memory.write(json.dumps(record, sort_keys=True) + "\n")
            samples.append(record)
            time.sleep(1)
        code = process.wait()
        forwarder.join(timeout=5)

    runner_peak = max((item["ollama_runner_rss_mib"] for item in samples), default=0)
    app_peak = max((item["benchmark_process_rss_mib"] for item in samples), default=0)
    free_values = [item["system_free_percent_sample"] for item in samples if item["system_free_percent_sample"] is not None]
    print("SAMPLE_METRICS " + json.dumps({
        "exit_code": code,
        "elapsed_seconds": round(time.monotonic() - start, 2),
        "samples": len(samples),
        "ollama_runner_peak_sampled_mib": runner_peak,
        "benchmark_process_peak_sampled_mib": app_peak,
        "minimum_system_free_percent_sample": min(free_values) if free_values else None,
        "memory_log": str(Path(args.memory).resolve()),
    }, sort_keys=True), flush=True)
    return code


if __name__ == "__main__":
    sys.exit(main())
