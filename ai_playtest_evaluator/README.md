# StrategemSpiral AI Playtest Bot & English Evaluator

An isolated, zero-impact automated AI playtesting suite and all-English evaluation generator for **StrategemSpiral** (`gameCode/slay-the-strat`).

## Zero-Impact Guarantee for Players

- **No game files are modified.** All bot, runner, and evaluator code resides exclusively inside this standalone `ai_playtest_evaluator/` folder.
- **No autoloads, scenes, resources, or `project.godot` settings are altered.** Normal players launching the game in Godot or exported builds experience the exact unmodified game.
- **Headless external execution.** The bot runs via Godot's `--headless --script` `SceneTree` runner against `gameCode/slay-the-strat`.

## What the AI Bot Tests

1. **Start Screen & Mode Menu (`start_screen.tscn`)**: Verifies title initialization, keypress menu activation, availability of Regular / Boss / Endless modes, and Escape dismissal.
2. **Regular Mode (`battle.tscn`)**: Plays 3 full encounters with a tactical heuristic agent that evaluates enemy intents, Golem ally-protection redirection, AoE vs. single-target lethal lines, defensive blocking, and high-risk Ultimate Stratagem QTE combos.
3. **Boss Mode (`demon_king_battle.tscn`)**: Plays the full Demon King encounter, reading and executing 5-key directional Parry QTEs via real `InputEventKey` events and capitalizing on the 6.5-second stunned counter window.
4. **Endless Mode (`endless.tscn`)**: Plays consecutive scaling waves (up to 5 target waves), dynamically choosing between-wave upgrades (`Ember Fang`, `Iron Ward`, `Heart Flask`) based on remaining HP and stats.

## How to Run

### Windows (PowerShell — zero dependencies beyond Godot)

```powershell
powershell -ExecutionPolicy Bypass -File ai_playtest_evaluator/run_ai_playtest.ps1
```

### Cross-Platform (Python 3)

```bash
python ai_playtest_evaluator/run_ai_playtest.py
```

Optional: pass a specific Godot 4 binary path:

```bash
python ai_playtest_evaluator/run_ai_playtest.py --godot "C:/Path/To/Godot_v4.7.2-stable_win64_console.exe"
```

## Generated Outputs (`reports/`)

- `reports/playtest_telemetry.json` — Raw per-mode gameplay telemetry captured from the live Godot engine.
- `reports/AI_PLAYTEST_EVALUATION.md` — Full all-English gameplay evaluation report with 0–100 dimension scores, mode-by-mode breakdowns, card telemetry, strengths, balance observations, and recommendations.
- `reports/evaluation_summary.json` — Structured English JSON summary suitable for CI dashboards.
