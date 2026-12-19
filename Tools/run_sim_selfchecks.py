#!/usr/bin/env python3
"""Run Soda's in-app self-checks on a booted iOS simulator and gate on their log markers.

The self-checks only print (no exit code), so this runner launches the Debug
build once per argument set with --console-pty, waits for the group's summary
marker, terminates the app, and fails (non-zero) if a marker is missing or a
failure line appears. Usage:

    python3 Tools/run_sim_selfchecks.py <simulator-udid> <bundle-id> [log-dir]
"""
import os
import re
import select
import subprocess
import sys
import time
from pathlib import Path

# (launch argument, summary regex that must appear, failure substrings)
GROUPS = [
    ("-r34-tests", re.compile(r"离线自检通过 (\d+) 项"), ["未通过"]),
    ("-voice-tests", re.compile(r"全部通过 300"), ["读不到 voice_tests", "唯一失败 [1-9]"]),
    ("-voice-lifecycle-tests", re.compile(r"\[LIFECYCLE\] 合计 (\d+)/(\d+)"), ["[LIFECYCLE] FAIL"]),
    ("-p4-tests", re.compile(r"\[P4\] 合计 PASS (\d+)/(\d+)"), ["[P4] FAIL"]),
]

TIMEOUT_SECONDS = 180


def run_group(udid: str, bundle: str, argument: str) -> str:
    subprocess.run(
        ["xcrun", "simctl", "terminate", udid, bundle],
        capture_output=True, text=True,
    )
    proc = subprocess.Popen(
        ["xcrun", "simctl", "launch", "--console-pty", udid, bundle, argument],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
    )
    # Read raw chunks via os.read: mixing select() with a buffered text reader
    # can strand already-buffered lines where select() never sees them.
    chunks = []
    deadline = time.time() + TIMEOUT_SECONDS
    pattern = next(p for a, p, _ in GROUPS if a == argument)
    try:
        while time.time() < deadline:
            ready, _, _ = select.select([proc.stdout], [], [], 1.0)
            if not ready:
                if proc.poll() is not None:
                    break
                continue
            chunk = os.read(proc.stdout.fileno(), 65536)
            if not chunk:
                if proc.poll() is not None:
                    break
                continue
            chunks.append(chunk)
            if pattern.search(b"".join(chunks).decode("utf-8", "replace")):
                # Give trailing lines a moment to flush, then stop the app.
                time.sleep(1)
                break
    finally:
        subprocess.run(
            ["xcrun", "simctl", "terminate", udid, bundle],
            capture_output=True, text=True,
        )
        try:
            proc.wait(timeout=10)
        except subprocess.TimeoutExpired:
            proc.kill()
    return b"".join(chunks).decode("utf-8", "replace")


def main() -> int:
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    udid, bundle = sys.argv[1], sys.argv[2]
    log_dir = Path(sys.argv[3]) if len(sys.argv) > 3 else Path(".")
    log_dir.mkdir(parents=True, exist_ok=True)

    failures = []
    for argument, pattern, bad_markers in GROUPS:
        log = run_group(udid, bundle, argument)
        name = argument.strip("-").replace("-", "_")
        (log_dir / f"selfcheck-{name}.log").write_text(log, encoding="utf-8")
        match = pattern.search(log)
        problems = []
        if not match:
            problems.append(f"summary marker missing: {pattern.pattern}")
        elif match.lastindex and match.lastindex >= 2 and match.group(1) != match.group(2):
            problems.append(f"pass count {match.group(1)} != total {match.group(2)}")
        for marker in bad_markers:
            if re.search(marker, log):
                problems.append(f"failure marker present: {marker}")
        status = "PASS" if not problems else "FAIL"
        print(f"[sim-selfcheck] {status} {argument} {'; '.join(problems)}")
        if problems:
            failures.append(argument)
            print(log[-4000:])
    if failures:
        print(f"[sim-selfcheck] FAILED groups: {', '.join(failures)}")
        return 1
    print("[sim-selfcheck] all groups PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
