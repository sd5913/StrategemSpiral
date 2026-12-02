# StrategemSpiral — Automated AI Playtest & Evaluation Report

- **Game Build**: `StrategemSpiral (slayTheStrat)`
- **Engine**: Godot `4.7.2-stable (official)`
- **Timestamp (UTC)**: `2026-12-02T03:38:13`
- **Total Playtest Duration**: `148.13s`
- **Player Impact Guarantee**: **Zero** — executed externally in headless mode with no modifications to `gameCode/slay-the-strat/`.

## 1. Executive Summary

**Overall Evaluation Score**: **98.9 / 100** — **A (Excellent)**

| Evaluation Dimension | Score (0–100) |
| --- | ---: |
| Stability & Core Loop | 100.0 |
| Combat Balance & Pacing | 100.0 |
| Stratagem QTE & Boss Mechanics | 100.0 |
| Endless Mode Progression | 100.0 |
| UI Flow & Mode Accessibility | 90.0 |
| Card Diversity & Risk/Reward | 99.0 |

## 2. Mode-by-Mode Playtest Results

### 2.1 Start Screen & Mode Selection
- **Status**: `PASS`
- **Detected Modes**: `Regular, Boss, Endless (verified)`
- **Open Menu via Keypress**: `True`
- **Close Menu via Escape**: `True`

### 2.2 Regular Mode (3 Automated Encounters)
- **Win Rate**: `3/3` (`100.0%`)
- **Average Turns per Battle**: `5.67`
- **Average Ending HP**: `16.7`

| Run | Enemy Composition | Outcome | Turns | Ending HP | Cards Played | Ult QTEs | Duration |
| :---: | --- | :---: | ---: | ---: | ---: | :---: | ---: |
| #1 | Goblin, Wolf, Skeleton/Ghost | **WIN** | 7 | 19/45 | 16 | 0/0 | 20.87s |
| #2 | Goblin, Golem, Skeleton/Ghost | **WIN** | 4 | 15/45 | 11 | 1/1 | 16.11s |
| #3 | Wolf, Skeleton/Ghost, Goblin | **WIN** | 6 | 16/45 | 14 | 0/0 | 21.64s |

### 2.3 Boss Mode (Demon King Encounter)
- **Outcome**: **WIN** (`Gottem! :D`)
- **Player HP**: `15/45`
- **Demon King HP**: `0/55`
- **Parry QTE Performance**: `5/5` (`100.0%`)
- **Counter Windows Opened**: `5`
- **Cards Played in Counter Windows**: `12`
- **Duration**: `24.86s`

### 2.4 Endless Mode (Wave Progression)
- **Outcome**: **TARGET_WAVES_CLEARED**
- **Waves Cleared**: `5/5`
- **Final Player HP**: `24`
- **Accumulated Upgrades**: `+2 Attack`, `+2 Block/Turn`

| Wave | Enemies | Cleared | Turns | Start HP -> End HP | Upgrade Chosen |
| :---: | --- | :---: | ---: | :---: | --- |
| 1 | Skeleton/Ghost | YES | 1 | 45 -> 45 | Ember Fang (+2 attack) |
| 2 | Wolf, Skeleton/Ghost | YES | 2 | 45 -> 45 | Iron Ward (+2 block/turn) |
| 3 | Skeleton/Ghost, Golem, Goblin | YES | 4 | 45 -> 15 | Heart Flask (Heal 12 HP) |
| 4 | Skeleton/Ghost, Wolf | YES | 4 | 27 -> 24 | Heart Flask (Heal 12 HP) |
| 5 | Skeleton/Ghost, Golem | YES | 8 | 36 -> 24 | Heart Flask (Heal 12 HP) |

## 3. Card Usage & Stratagem Telemetry

| Card ID | Times Played |
| --- | ---: |
| `warrior_axe_attack` | 42 |
| `warrior_block` | 24 |
| `warrior_sweep` | 17 |
| `mana_surge` | 14 |
| `nuke_30_kill_streak` | 3 |
| `adda_swap_health` | 1 |

- **Total Ultimate QTE Attempts**: `4` (`4` succeeded)

## 4. Key Strengths

- Clean title-screen entry flow: pressing a start key opens the mode menu (Regular, Boss, Endless) and Escape reliably returns to the idle prompt.
- Responsive Slay-the-Spire-inspired turn loop: the AI bot won 3/3 Regular Mode encounters with an average combat length of 5.7 turns.
- Distinctive Boss Parry-and-Counter loop: the Demon King encounter cleanly transitions from fireball telegraph -> 5-key parry QTE (5/5 parried) -> 6.5-second stunned counter window (5 windows opened).
- Functional Endless Mode wave scaling and reward loop: the bot cleared 5/5 target waves and successfully applied between-wave upgrades (Ember Fang (+2 attack), Iron Ward (+2 block/turn), Heart Flask (Heal 12 HP), Heart Flask (Heal 12 HP), Heart Flask (Heal 12 HP)).
- High-risk/high-reward Ultimate Stratagem QTEs integrate smoothly into card turns (4/4 QTE combos resolved).

## 5. Balance & Gameplay Observations

- Even with a 100% parry rate (5/5), the AI finished the Demon King fight at 15/45 HP due to self-damage from the 30-Kill Nuke ultimate, demonstrating tense risk/reward trade-offs.
- In Endless Mode, Wave 3 (3-enemy formation with Golem + Goblin + Skeleton) created a sharp difficulty spike (45 -> 15 HP), prompting consecutive Heart Flask picks on Waves 3-5.

## 6. Actionable Recommendations

- Expose a visible turn counter and enemy intent tooltips on hover so players can plan block vs. lethal lines faster—especially during the 6.5-second Demon King counter window.
- Consider tuning Ultimate card failure penalties (or adding a brief practice/preview indicator) so newer players feel encouraged to attempt directional combos instead of holding Ultimates dead in hand.
- In Endless Mode, consider adding occasional deck-thinning or card-draft rewards alongside stat boosts (Ember Fang, Iron Ward, Heart Flask) to deepen late-wave build variety.
- Keep automated AI playtests isolated in this external ai_playtest_evaluator/ folder and run them in CI on every PR to catch regressions without ever touching player gameplay files.
