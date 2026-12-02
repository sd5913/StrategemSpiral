#!/usr/bin/env python3
"""
One-command runner for the StrategemSpiral AI Playtest Bot & English Evaluator.
Runs Godot in headless mode against `gameCode/slay-the-strat` without modifying
any game files, then generates the all-English evaluation report.
"""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path


def find_godot_executable(explicit_path: str | None) -> Path:
    if explicit_path:
        p = Path(explicit_path)
        if p.exists():
            return p
        raise FileNotFoundError(f"Specified Godot binary not found: {p}")

    for name in ("godot4", "godot", "Godot_v4.7.2-stable_win64_console.exe", "Godot_v4.7.2-stable_win64.exe"):
        found = shutil.which(name)
        if found:
            return Path(found)

    desktop = Path.home() / "Desktop"
    if desktop.exists():
        for pattern in ("Godot*console*.exe", "Godot*.exe"):
            matches = sorted(desktop.glob(pattern), reverse=True)
            if matches:
                return matches[0]

    raise FileNotFoundError(
        "Could not locate Godot executable automatically. Pass --godot <path-to-godot>."
    )


def main() -> int:
    parser = argparse.ArgumentParser(description="Run StrategemSpiral AI playtest and generate English evaluation.")
    parser.add_argument("--godot", type=str, default=None, help="Path to Godot 4 console/editor binary.")
    parser.add_argument("--timeout", type=int, default=300, help="Max timeout in seconds for the Godot playtest run.")
    args = parser.parse_args()

    here = Path(__file__).resolve().parent
    repo_root = here.parent
    project_dir = repo_root / "gameCode" / "slay-the-strat"
    bot_script = here / "godot_ai_bot.gd"
    reports_dir = here / "reports"
    telemetry_path = reports_dir / "playtest_telemetry.json"
    report_md_path = reports_dir / "AI_PLAYTEST_EVALUATION.md"
    summary_json_path = reports_dir / "evaluation_summary.json"

    if not (project_dir / "project.godot").exists():
        print(f"[ERROR] Godot project not found at: {project_dir}", file=sys.stderr)
        return 1

    godot_bin = find_godot_executable(args.godot)
    reports_dir.mkdir(parents=True, exist_ok=True)

    cmd = [
        str(godot_bin),
        "--headless",
        "--path",
        str(project_dir),
        "--script",
        str(bot_script),
        "--",
        "--output",
        str(telemetry_path),
    ]
    print(f"[RUNNER] Launching headless AI playtest with: {godot_bin}")
    print(f"[RUNNER] Target Godot project (read-only): {project_dir}")

    proc = subprocess.run(cmd, cwd=str(repo_root), timeout=args.timeout)
    if proc.returncode != 0:
        print(f"[ERROR] Godot AI playtest exited with code {proc.returncode}", file=sys.stderr)
        return proc.returncode

    if not telemetry_path.exists():
        print(f"[ERROR] Telemetry file was not created at {telemetry_path}", file=sys.stderr)
        return 1

    eval_cmd = [
        sys.executable,
        str(here / "evaluate_playtest.py"),
        "--telemetry",
        str(telemetry_path),
        "--report-md",
        str(report_md_path),
        "--summary-json",
        str(summary_json_path),
    ]
    eval_proc = subprocess.run(eval_cmd, cwd=str(repo_root))
    return eval_proc.returncode


if __name__ == "__main__":
    raise SystemExit(main())
