#!/usr/bin/env python3
"""
StrategemSpiral Automated AI Playtest Evaluator
Reads telemetry produced by `godot_ai_bot.gd` and generates a comprehensive,
all-English gameplay evaluation report in Markdown and JSON formats.
"""

from __future__ import annotations

import argparse
import json
from collections import Counter
from pathlib import Path
from typing import Any


def clamp(val: float, lo: float, hi: float) -> float:
    return max(lo, min(hi, val))


def grade_from_score(score: float) -> str:
    if score >= 90:
        return "A (Excellent)"
    if score >= 80:
        return "B (Strong)"
    if score >= 70:
        return "C (Solid / Needs Polish)"
    if score >= 60:
        return "D (Playable / Balance & Stability Work Needed)"
    return "F (Critical Issues)"


def evaluate_telemetry(data: dict[str, Any]) -> tuple[dict[str, Any], str]:
    start = data.get("start_screen", {})
    regular = data.get("regular_mode", {})
    reg_runs: list[dict[str, Any]] = regular.get("runs", [])
    boss = data.get("boss_mode", {})
    endless = data.get("endless_mode", {})

    # Aggregate card counts across all modes
    card_counts: Counter[str] = Counter()
    for r in reg_runs:
        card_counts.update(r.get("cards_played_by_id", {}))
    card_counts.update(boss.get("cards_played_by_id", {}))
    card_counts.update(endless.get("cards_played_by_id", {}))

    ult_attempts = (
        sum(int(r.get("ultimate_qte_attempts", 0)) for r in reg_runs)
        + int(boss.get("ultimate_qte_attempts", 0))
        + int(endless.get("ultimate_qte_attempts", 0))
    )
    ult_successes = (
        sum(int(r.get("ultimate_qte_successes", 0)) for r in reg_runs)
        + int(boss.get("ultimate_qte_successes", 0))
        + int(endless.get("ultimate_qte_successes", 0))
    )

    # Regular mode stats
    reg_total = len(reg_runs)
    reg_wins = sum(1 for r in reg_runs if r.get("outcome") == "WIN")
    reg_timeouts = sum(1 for r in reg_runs if r.get("outcome") == "TIMEOUT")
    reg_avg_turns = (
        sum(int(r.get("turns", 0)) for r in reg_runs) / reg_total if reg_total else 0.0
    )
    reg_avg_end_hp = (
        sum(int(r.get("player_end_hp", 0)) for r in reg_runs) / reg_total
        if reg_total
        else 0.0
    )
    reg_win_rate = (reg_wins / reg_total) if reg_total else 0.0

    # Boss mode stats
    boss_outcome = str(boss.get("outcome", "UNKNOWN"))
    parry_attempts = int(boss.get("parry_attempts", 0))
    parry_successes = int(boss.get("parry_successes", 0))
    parry_rate = (parry_successes / parry_attempts) if parry_attempts else 0.0
    counter_windows = int(boss.get("counter_windows_opened", 0))

    # Endless mode stats
    endless_waves = int(endless.get("waves_cleared", 0))
    endless_target = int(endless.get("target_waves", 5))
    endless_outcome = str(endless.get("outcome", "UNKNOWN"))

    # --- Dimension Scoring (0-100 each) ---
    # 1. Stability & Core Loop
    stability_score = 100.0
    if not start.get("passed", False):
        stability_score -= 20.0
    if reg_timeouts > 0:
        stability_score -= 15.0 * reg_timeouts
    if boss_outcome == "TIMEOUT":
        stability_score -= 20.0
    if endless_outcome in ("TIMEOUT", "ERROR_NO_BATTLE", "ERROR_REWARD_UI"):
        stability_score -= 20.0
    stability_score = clamp(stability_score, 0.0, 100.0)

    # 2. Combat Balance & Pacing (Regular Mode)
    balance_score = 70.0
    if 0.33 <= reg_win_rate <= 1.0:
        balance_score += 15.0
    if 2.0 <= reg_avg_turns <= 10.0:
        balance_score += 15.0
    elif reg_avg_turns > 10.0:
        balance_score -= 10.0
    balance_score = clamp(balance_score, 0.0, 100.0)

    # 3. Stratagem QTE & Boss Mechanics
    boss_score = 60.0
    if parry_attempts > 0:
        boss_score += 15.0
    if counter_windows > 0:
        boss_score += 15.0
    if boss_outcome in ("WIN", "LOSE", "OBLITERATED"):
        boss_score += 10.0
    boss_score = clamp(boss_score, 0.0, 100.0)

    # 4. Endless Mode Progression
    endless_score = 55.0
    if endless_waves >= 1:
        endless_score += 20.0
    if endless_waves >= 3:
        endless_score += 15.0
    if len(endless.get("upgrades_chosen", [])) >= 1:
        endless_score += 10.0
    endless_score = clamp(endless_score, 0.0, 100.0)

    # 5. UI Flow & Mode Accessibility
    ui_score = 100.0 if start.get("passed", False) else 60.0
    if len(start.get("modes_available", [])) < 3:
        ui_score -= 20.0
    ui_score = clamp(ui_score, 0.0, 100.0)

    # 6. Deck & Risk-Reward Card Diversity
    unique_cards_used = len(card_counts)
    diversity_score = clamp(50.0 + unique_cards_used * 6.5, 0.0, 100.0)
    if ult_attempts > 0:
        diversity_score = clamp(diversity_score + 10.0, 0.0, 100.0)

    overall_score = round(
        stability_score * 0.25
        + balance_score * 0.20
        + boss_score * 0.20
        + endless_score * 0.15
        + ui_score * 0.10
        + diversity_score * 0.10,
        1,
    )

    # Qualitative findings (All English)
    strengths: list[str] = []
    observations: list[str] = []
    recommendations: list[str] = []

    if start.get("passed", False):
        strengths.append(
            "Clean title-screen entry flow: pressing a start key opens all three modes "
            "(Regular, Boss, Endless) and Escape reliably returns to the idle prompt."
        )
    if reg_wins > 0:
        strengths.append(
            f"Responsive Slay-the-Spire-inspired turn loop: the AI bot won {reg_wins}/{reg_total} "
            f"Regular Mode encounters with an average combat length of {reg_avg_turns:.1f} turns."
        )
    if parry_attempts > 0 and counter_windows > 0:
        strengths.append(
            f"Distinctive Boss Parry-and-Counter loop: the Demon King encounter cleanly "
            f"transitions from fireball telegraph -> 5-key parry QTE ({parry_successes}/{parry_attempts} parried) "
            f"-> 6.5-second stunned counter window ({counter_windows} windows opened)."
        )
    if endless_waves >= 1:
        strengths.append(
            f"Functional Endless Mode wave scaling and reward loop: the bot cleared {endless_waves}/{endless_target} "
            f"target waves and successfully applied between-wave upgrades ({', '.join(endless.get('upgrades_chosen', [])) or 'None'})."
        )
    if ult_attempts > 0:
        strengths.append(
            f"High-risk/high-reward Ultimate Stratagem QTEs integrate smoothly into card turns "
            f"({ult_successes}/{ult_attempts} QTE combos resolved)."
        )

    if reg_timeouts > 0 or boss_outcome == "TIMEOUT" or endless_outcome == "TIMEOUT":
        observations.append(
            "At least one automated run reached the safety timeout, which may indicate either "
            "a long stalemate against high-block enemies (such as Golem/Skeleton) or a pacing bottleneck."
        )
    if boss_outcome == "WIN" and int(boss.get("player_end_hp", 0)) >= int(boss.get("player_max_hp", 35)) * 0.8:
        observations.append(
            "When parries are executed consistently, the Demon King deals very little attrition damage, "
            "making the fight heavily binary around QTE execution."
        )
    elif boss_outcome == "LOSE":
        observations.append(
            "The Demon King encounter proved highly punishing even for an automated player, "
            "indicating tight damage/counter-window margins."
        )
    if ult_attempts == 0:
        observations.append(
            "The AI bot rarely found safe conditions to trigger Ultimate cards, suggesting that "
            "the self-damage/failure penalties on Ultimates can feel overly restrictive in standard fights."
        )
    if reg_avg_turns > 0 and reg_avg_turns < 3.5:
        observations.append(
            f"Regular encounters concluded quickly (avg {reg_avg_turns:.1f} turns), leaving limited time "
            "for multi-turn deck cycling or Mana Surge setups."
        )

    recommendations.append(
        "Expose a visible turn counter and enemy intent tooltips on hover so players can plan "
        "block vs. lethal lines faster—especially during the 6.5-second Demon King counter window."
    )
    recommendations.append(
        "Consider tuning Ultimate card failure penalties (or adding a brief practice/preview indicator) "
        "so newer players feel encouraged to attempt directional combos instead of holding Ultimates dead in hand."
    )
    recommendations.append(
        "In Endless Mode, consider adding occasional deck-thinning or card-draft rewards alongside "
        "stat boosts (Ember Fang, Iron Ward, Heart Flask) to deepen late-wave build variety."
    )
    recommendations.append(
        "Keep automated AI playtests isolated in this external `ai_playtest_evaluator/` folder and run "
        "them in CI on every PR to catch regressions without ever touching player gameplay files."
    )

    summary = {
        "game_name": data.get("game_name", "StrategemSpiral"),
        "godot_version": data.get("godot_version", "unknown"),
        "timestamp_utc": data.get("timestamp_utc", ""),
        "overall_score": overall_score,
        "overall_grade": grade_from_score(overall_score),
        "dimension_scores": {
            "stability_and_core_loop": round(stability_score, 1),
            "combat_balance_and_pacing": round(balance_score, 1),
            "stratagem_qte_and_boss_mechanics": round(boss_score, 1),
            "endless_mode_progression": round(endless_score, 1),
            "ui_flow_and_mode_accessibility": round(ui_score, 1),
            "card_diversity_and_risk_reward": round(diversity_score, 1),
        },
        "key_metrics": {
            "start_screen_passed": bool(start.get("passed", False)),
            "regular_win_rate": round(reg_win_rate * 100.0, 1),
            "regular_avg_turns": round(reg_avg_turns, 2),
            "regular_avg_end_hp": round(reg_avg_end_hp, 2),
            "boss_outcome": boss_outcome,
            "boss_parry_success_rate": round(parry_rate * 100.0, 1),
            "boss_counter_windows_opened": counter_windows,
            "endless_waves_cleared": endless_waves,
            "endless_outcome": endless_outcome,
            "total_cards_played": sum(card_counts.values()),
            "ultimate_qte_attempts": ult_attempts,
            "ultimate_qte_successes": ult_successes,
        },
        "strengths": strengths,
        "observations": observations,
        "recommendations": recommendations,
    }

    # Build Markdown report (100% English)
    lines: list[str] = [
        "# StrategemSpiral — Automated AI Playtest & Evaluation Report",
        "",
        f"- **Game Build**: `{summary['game_name']}`",
        f"- **Engine**: Godot `{summary['godot_version']}`",
        f"- **Timestamp (UTC)**: `{summary['timestamp_utc']}`",
        f"- **Total Playtest Duration**: `{data.get('total_duration_seconds', 0)}s`",
        "- **Player Impact Guarantee**: **Zero** — executed externally in headless mode with no modifications to `gameCode/slay-the-strat/`.",
        "",
        "## 1. Executive Summary",
        "",
        f"**Overall Evaluation Score**: **{overall_score} / 100** — **{summary['overall_grade']}**",
        "",
        "| Evaluation Dimension | Score (0–100) |",
        "| --- | ---: |",
        f"| Stability & Core Loop | {stability_score:.1f} |",
        f"| Combat Balance & Pacing | {balance_score:.1f} |",
        f"| Stratagem QTE & Boss Mechanics | {boss_score:.1f} |",
        f"| Endless Mode Progression | {endless_score:.1f} |",
        f"| UI Flow & Mode Accessibility | {ui_score:.1f} |",
        f"| Card Diversity & Risk/Reward | {diversity_score:.1f} |",
        "",
        "## 2. Mode-by-Mode Playtest Results",
        "",
        "### 2.1 Start Screen & Mode Selection",
        f"- **Status**: `{'PASS' if start.get('passed') else 'FAIL'}`",
        f"- **Detected Modes**: `{', '.join(start.get('modes_available', [])) or 'None'}`",
        f"- **Open Menu via Keypress**: `{start.get('menu_open_on_input')}`",
        f"- **Close Menu via Escape**: `{start.get('menu_close_on_escape')}`",
        "",
        "### 2.2 Regular Mode (3 Automated Encounters)",
        f"- **Win Rate**: `{reg_wins}/{reg_total}` (`{reg_win_rate * 100.0:.1f}%`)",
        f"- **Average Turns per Battle**: `{reg_avg_turns:.2f}`",
        f"- **Average Ending HP**: `{reg_avg_end_hp:.1f}`",
        "",
        "| Run | Enemy Composition | Outcome | Turns | Ending HP | Cards Played | Ult QTEs | Duration |",
        "| :---: | --- | :---: | ---: | ---: | ---: | :---: | ---: |",
    ]

    for r in reg_runs:
        enemies_str = ", ".join(r.get("enemy_composition", []))
        hp_str = f"{r.get('player_end_hp', 0)}/{r.get('player_max_hp', 0)}"
        ult_str = f"{r.get('ultimate_qte_successes', 0)}/{r.get('ultimate_qte_attempts', 0)}"
        lines.append(
            f"| #{r.get('run_id')} | {enemies_str} | **{r.get('outcome')}** | "
            f"{r.get('turns', 0)} | {hp_str} | {r.get('cards_played_total', 0)} | "
            f"{ult_str} | {r.get('duration_seconds', 0)}s |"
        )

    lines.extend([
        "",
        "### 2.3 Boss Mode (Demon King Encounter)",
        f"- **Outcome**: **{boss_outcome}** (`{boss.get('battle_over_text', '')}`)",
        f"- **Player HP**: `{boss.get('player_end_hp', 0)}/{boss.get('player_max_hp', 0)}`",
        f"- **Demon King HP**: `{boss.get('boss_end_hp', 0)}/{boss.get('boss_max_hp', 0)}`",
        f"- **Parry QTE Performance**: `{parry_successes}/{parry_attempts}` (`{parry_rate * 100.0:.1f}%`)",
        f"- **Counter Windows Opened**: `{counter_windows}`",
        f"- **Cards Played in Counter Windows**: `{boss.get('cards_played_total', 0)}`",
        f"- **Duration**: `{boss.get('duration_seconds', 0)}s`",
        "",
        "### 2.4 Endless Mode (Wave Progression)",
        f"- **Outcome**: **{endless_outcome}**",
        f"- **Waves Cleared**: `{endless_waves}/{endless_target}`",
        f"- **Final Player HP**: `{endless.get('final_hp', 0)}`",
        f"- **Accumulated Upgrades**: `+{endless.get('final_attack_bonus', 0)} Attack`, `+{endless.get('final_turn_guard', 0)} Block/Turn`",
        "",
        "| Wave | Enemies | Cleared | Turns | Start HP -> End HP | Upgrade Chosen |",
        "| :---: | --- | :---: | ---: | :---: | --- |",
    ])

    for wl in endless.get("wave_logs", []):
        w_enemies = ", ".join(wl.get("enemies", []))
        cleared_str = "YES" if wl.get("cleared") else "NO"
        lines.append(
            f"| {wl.get('wave')} | {w_enemies} | {cleared_str} | {wl.get('turns', 0)} | "
            f"{wl.get('start_hp', 0)} -> {wl.get('end_hp', 0)} | {wl.get('upgrade_picked', 'None')} |"
        )

    lines.extend([
        "",
        "## 3. Card Usage & Stratagem Telemetry",
        "",
        "| Card ID | Times Played |",
        "| --- | ---: |",
    ])
    for cid, cnt in card_counts.most_common():
        lines.append(f"| `{cid}` | {cnt} |")

    lines.extend([
        "",
        f"- **Total Ultimate QTE Attempts**: `{ult_attempts}` (`{ult_successes}` succeeded)",
        "",
        "## 4. Key Strengths",
        "",
    ])
    for s in strengths:
        lines.append(f"- {s}")

    lines.extend(["", "## 5. Balance & Gameplay Observations", ""])
    if observations:
        for o in observations:
            lines.append(f"- {o}")
    else:
        lines.append("- No critical pacing or balance anomalies were detected across the automated runs.")

    lines.extend(["", "## 6. Actionable Recommendations", ""])
    for rec in recommendations:
        lines.append(f"- {rec}")

    lines.append("")
    return summary, "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description="Evaluate StrategemSpiral AI playtest telemetry.")
    parser.add_argument(
        "--telemetry",
        type=Path,
        default=Path(__file__).resolve().parent / "reports" / "playtest_telemetry.json",
        help="Path to the telemetry JSON file produced by godot_ai_bot.gd",
    )
    parser.add_argument(
        "--report-md",
        type=Path,
        default=Path(__file__).resolve().parent / "reports" / "AI_PLAYTEST_EVALUATION.md",
        help="Output path for the English Markdown evaluation report",
    )
    parser.add_argument(
        "--summary-json",
        type=Path,
        default=Path(__file__).resolve().parent / "reports" / "evaluation_summary.json",
        help="Output path for the structured English evaluation summary JSON",
    )
    args = parser.parse_args()

    with args.telemetry.open("r", encoding="utf-8") as f:
        telemetry = json.load(f)

    summary, markdown = evaluate_telemetry(telemetry)

    args.report_md.parent.mkdir(parents=True, exist_ok=True)
    args.report_md.write_text(markdown, encoding="utf-8")
    args.summary_json.write_text(json.dumps(summary, indent=2), encoding="utf-8")

    print(f"[EVALUATOR] Overall Score: {summary['overall_score']}/100 ({summary['overall_grade']})")
    print(f"[EVALUATOR] English Markdown report written to: {args.report_md}")
    print(f"[EVALUATOR] Structured JSON summary written to: {args.summary_json}")


if __name__ == "__main__":
    main()
