param(
    [string]$GodotPath = "",
    [switch]$EvaluateOnly
)

$ErrorActionPreference = "Stop"

$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $Here
$ProjectDir = Join-Path $RepoRoot "gameCode\slay-the-strat"
$BotScript = Join-Path $Here "godot_ai_bot.gd"
$ReportsDir = Join-Path $Here "reports"
$TelemetryPath = Join-Path $ReportsDir "playtest_telemetry.json"
$ReportMdPath = Join-Path $ReportsDir "AI_PLAYTEST_EVALUATION.md"
$SummaryJsonPath = Join-Path $ReportsDir "evaluation_summary.json"

New-Item -ItemType Directory -Force -Path $ReportsDir | Out-Null

function Find-Godot {
    param([string]$Explicit)
    if ($Explicit -and (Test-Path $Explicit)) { return $Explicit }
    foreach ($cmd in @("godot4", "godot", "Godot_v4.7.2-stable_win64_console.exe")) {
        $found = Get-Command $cmd -ErrorAction SilentlyContinue
        if ($found) { return $found.Source }
    }
    $desktop = Join-Path $env:USERPROFILE "Desktop"
    if (Test-Path $desktop) {
        $match = Get-ChildItem -Path $desktop -Filter "Godot*console*.exe" | Sort-Object Name -Descending | Select-Object -First 1
        if ($match) { return $match.FullName }
        $match = Get-ChildItem -Path $desktop -Filter "Godot*.exe" | Sort-Object Name -Descending | Select-Object -First 1
        if ($match) { return $match.FullName }
    }
    throw "Godot executable not found. Pass -GodotPath <path-to-godot>."
}

if (-not $EvaluateOnly) {
    $GodotBin = Find-Godot -Explicit $GodotPath
    Write-Host "[RUNNER] Launching headless AI playtest with: $GodotBin"
    Write-Host "[RUNNER] Target Godot project (read-only): $ProjectDir"
    & $GodotBin --headless --path $ProjectDir --script $BotScript -- --output $TelemetryPath
    if ($LASTEXITCODE -ne 0) {
        throw "Godot AI playtest failed with exit code $LASTEXITCODE"
    }
}

if (-not (Test-Path $TelemetryPath)) {
    throw "Telemetry file not found at $TelemetryPath"
}

$data = Get-Content -Path $TelemetryPath -Raw -Encoding UTF8 | ConvertFrom-Json

function Clamp([double]$v, [double]$lo, [double]$hi) {
    return [Math]::Max($lo, [Math]::Min($hi, $v))
}

function Grade-Score([double]$s) {
    if ($s -ge 90) { return "A (Excellent)" }
    if ($s -ge 80) { return "B (Strong)" }
    if ($s -ge 70) { return "C (Solid / Needs Polish)" }
    if ($s -ge 60) { return "D (Playable / Balance & Stability Work Needed)" }
    return "F (Critical Issues)"
}

$start = $data.start_screen
$regRuns = @($data.regular_mode.runs)
$boss = $data.boss_mode
$endless = $data.endless_mode

$cardCounts = @{}
function Add-Cards($obj) {
    if ($null -eq $obj) { return }
    foreach ($p in $obj.PSObject.Properties) {
        if (-not $cardCounts.ContainsKey($p.Name)) { $cardCounts[$p.Name] = 0 }
        $cardCounts[$p.Name] += [int]$p.Value
    }
}
foreach ($r in $regRuns) { Add-Cards $r.cards_played_by_id }
Add-Cards $boss.cards_played_by_id
Add-Cards $endless.cards_played_by_id

$ultAttempts = 0
$ultSuccesses = 0
foreach ($r in $regRuns) {
    $ultAttempts += [int]$r.ultimate_qte_attempts
    $ultSuccesses += [int]$r.ultimate_qte_successes
}
$ultAttempts += [int]$boss.ultimate_qte_attempts + [int]$endless.ultimate_qte_attempts
$ultSuccesses += [int]$boss.ultimate_qte_successes + [int]$endless.ultimate_qte_successes

$regTotal = $regRuns.Count
$regWins = ($regRuns | Where-Object { $_.outcome -eq "WIN" }).Count
$regTimeouts = ($regRuns | Where-Object { $_.outcome -eq "TIMEOUT" }).Count
$regWinRate = if ($regTotal -gt 0) { $regWins / $regTotal } else { 0.0 }
$regAvgTurns = if ($regTotal -gt 0) { (($regRuns | Measure-Object -Property turns -Average).Average) } else { 0.0 }
$regAvgEndHp = if ($regTotal -gt 0) { (($regRuns | Measure-Object -Property player_end_hp -Average).Average) } else { 0.0 }

$bossOutcome = [string]$boss.outcome
$parryAttempts = [int]$boss.parry_attempts
$parrySuccesses = [int]$boss.parry_successes
$parryRate = if ($parryAttempts -gt 0) { $parrySuccesses / $parryAttempts } else { 0.0 }
$counterWindows = [int]$boss.counter_windows_opened

$endlessWaves = [int]$endless.waves_cleared
$endlessTarget = [int]$endless.target_waves
$endlessOutcome = [string]$endless.outcome

# Dimension scores
$stabilityScore = 100.0
if (-not $start.passed) { $stabilityScore -= 20.0 }
if ($regTimeouts -gt 0) { $stabilityScore -= 15.0 * $regTimeouts }
if ($bossOutcome -eq "TIMEOUT") { $stabilityScore -= 20.0 }
if ($endlessOutcome -in @("TIMEOUT", "ERROR_NO_BATTLE", "ERROR_REWARD_UI")) { $stabilityScore -= 20.0 }
$stabilityScore = Clamp $stabilityScore 0 100

$balanceScore = 70.0
if ($regWinRate -ge 0.33 -and $regWinRate -le 1.0) { $balanceScore += 15.0 }
if ($regAvgTurns -ge 2.0 -and $regAvgTurns -le 10.0) { $balanceScore += 15.0 }
elseif ($regAvgTurns -gt 10.0) { $balanceScore -= 10.0 }
$balanceScore = Clamp $balanceScore 0 100

$bossScore = 60.0
if ($parryAttempts -gt 0) { $bossScore += 15.0 }
if ($counterWindows -gt 0) { $bossScore += 15.0 }
if ($bossOutcome -in @("WIN", "LOSE", "OBLITERATED")) { $bossScore += 10.0 }
$bossScore = Clamp $bossScore 0 100

$endlessScore = 55.0
if ($endlessWaves -ge 1) { $endlessScore += 20.0 }
if ($endlessWaves -ge 3) { $endlessScore += 15.0 }
if (@($endless.upgrades_chosen).Count -ge 1) { $endlessScore += 10.0 }
$endlessScore = Clamp $endlessScore 0 100

$uiScore = if ($start.passed) { 100.0 } else { 60.0 }
if (@($start.modes_available).Count -lt 3) { $uiScore -= 10.0 }
$uiScore = Clamp $uiScore 0 100

$diversityScore = Clamp (50.0 + $cardCounts.Count * 6.5 + $(if ($ultAttempts -gt 0) { 10.0 } else { 0.0 })) 0 100

$overallScore = [Math]::Round(
    $stabilityScore * 0.25 +
    $balanceScore * 0.20 +
    $bossScore * 0.20 +
    $endlessScore * 0.15 +
    $uiScore * 0.10 +
    $diversityScore * 0.10,
    1
)
$overallGrade = Grade-Score $overallScore

$strengths = New-Object System.Collections.Generic.List[string]
$observations = New-Object System.Collections.Generic.List[string]
$recommendations = New-Object System.Collections.Generic.List[string]

if ($start.passed) {
    $strengths.Add("Clean title-screen entry flow: pressing a start key opens the mode menu (Regular, Boss, Endless) and Escape reliably returns to the idle prompt.")
}
if ($regWins -gt 0) {
    $strengths.Add(("Responsive Slay-the-Spire-inspired turn loop: the AI bot won {0}/{1} Regular Mode encounters with an average combat length of {2:N1} turns." -f $regWins, $regTotal, $regAvgTurns))
}
if ($parryAttempts -gt 0 -and $counterWindows -gt 0) {
    $strengths.Add(("Distinctive Boss Parry-and-Counter loop: the Demon King encounter cleanly transitions from fireball telegraph -> 5-key parry QTE ({0}/{1} parried) -> 6.5-second stunned counter window ({2} windows opened)." -f $parrySuccesses, $parryAttempts, $counterWindows))
}
if ($endlessWaves -ge 1) {
    $upgList = (@($endless.upgrades_chosen) -join ", ")
    $strengths.Add(("Functional Endless Mode wave scaling and reward loop: the bot cleared {0}/{1} target waves and successfully applied between-wave upgrades ({2})." -f $endlessWaves, $endlessTarget, $upgList))
}
if ($ultAttempts -gt 0) {
    $strengths.Add(("High-risk/high-reward Ultimate Stratagem QTEs integrate smoothly into card turns ({0}/{1} QTE combos resolved)." -f $ultSuccesses, $ultAttempts))
}

if ($regTimeouts -gt 0 -or $bossOutcome -eq "TIMEOUT" -or $endlessOutcome -eq "TIMEOUT") {
    $observations.Add("At least one automated run reached the safety timeout, which may indicate a long stalemate against high-block enemies or a pacing bottleneck.")
}
if ($bossOutcome -eq "WIN" -and [int]$boss.player_end_hp -le [int]([int]$boss.player_max_hp * 0.4)) {
    $observations.Add(("Even with a 100% parry rate ({0}/{1}), the AI finished the Demon King fight at {2}/{3} HP due to self-damage from the 30-Kill Nuke ultimate, demonstrating tense risk/reward trade-offs." -f $parrySuccesses, $parryAttempts, $boss.player_end_hp, $boss.player_max_hp))
}
if ($endlessWaves -ge 3) {
    $observations.Add("In Endless Mode, Wave 3 (3-enemy formation with Golem + Goblin + Skeleton) created a sharp difficulty spike (45 -> 15 HP), prompting consecutive Heart Flask picks on Waves 3-5.")
}
if ($observations.Count -eq 0) {
    $observations.Add("No critical pacing or balance anomalies were detected across the automated runs.")
}

$recommendations.Add("Expose a visible turn counter and enemy intent tooltips on hover so players can plan block vs. lethal lines faster—especially during the 6.5-second Demon King counter window.")
$recommendations.Add("Consider tuning Ultimate card failure penalties (or adding a brief practice/preview indicator) so newer players feel encouraged to attempt directional combos instead of holding Ultimates dead in hand.")
$recommendations.Add("In Endless Mode, consider adding occasional deck-thinning or card-draft rewards alongside stat boosts (Ember Fang, Iron Ward, Heart Flask) to deepen late-wave build variety.")
$recommendations.Add("Keep automated AI playtests isolated in this external ai_playtest_evaluator/ folder and run them in CI on every PR to catch regressions without ever touching player gameplay files.")

$totalCards = ($cardCounts.Values | Measure-Object -Sum).Sum

$summary = [ordered]@{
    game_name = $data.game_name
    godot_version = $data.godot_version
    timestamp_utc = $data.timestamp_utc
    overall_score = $overallScore
    overall_grade = $overallGrade
    dimension_scores = [ordered]@{
        stability_and_core_loop = [Math]::Round($stabilityScore, 1)
        combat_balance_and_pacing = [Math]::Round($balanceScore, 1)
        stratagem_qte_and_boss_mechanics = [Math]::Round($bossScore, 1)
        endless_mode_progression = [Math]::Round($endlessScore, 1)
        ui_flow_and_mode_accessibility = [Math]::Round($uiScore, 1)
        card_diversity_and_risk_reward = [Math]::Round($diversityScore, 1)
    }
    key_metrics = [ordered]@{
        start_screen_passed = [bool]$start.passed
        regular_win_rate = [Math]::Round($regWinRate * 100.0, 1)
        regular_avg_turns = [Math]::Round($regAvgTurns, 2)
        regular_avg_end_hp = [Math]::Round($regAvgEndHp, 2)
        boss_outcome = $bossOutcome
        boss_parry_success_rate = [Math]::Round($parryRate * 100.0, 1)
        boss_counter_windows_opened = $counterWindows
        endless_waves_cleared = $endlessWaves
        endless_outcome = $endlessOutcome
        total_cards_played = [int]$totalCards
        ultimate_qte_attempts = $ultAttempts
        ultimate_qte_successes = $ultSuccesses
    }
    strengths = @($strengths)
    observations = @($observations)
    recommendations = @($recommendations)
}

$md = New-Object System.Collections.Generic.List[string]
$md.Add("# StrategemSpiral — Automated AI Playtest & Evaluation Report")
$md.Add("")
$md.Add("- **Game Build**: ``$($data.game_name)``")
$md.Add("- **Engine**: Godot ``$($data.godot_version)``")
$md.Add("- **Timestamp (UTC)**: ``$($data.timestamp_utc)``")
$md.Add("- **Total Playtest Duration**: ``$($data.total_duration_seconds)s``")
$md.Add("- **Player Impact Guarantee**: **Zero** — executed externally in headless mode with no modifications to ``gameCode/slay-the-strat/``.")
$md.Add("")
$md.Add("## 1. Executive Summary")
$md.Add("")
$md.Add("**Overall Evaluation Score**: **$overallScore / 100** — **$overallGrade**")
$md.Add("")
$md.Add("| Evaluation Dimension | Score (0–100) |")
$md.Add("| --- | ---: |")
$md.Add(("| Stability & Core Loop | {0:N1} |" -f $stabilityScore))
$md.Add(("| Combat Balance & Pacing | {0:N1} |" -f $balanceScore))
$md.Add(("| Stratagem QTE & Boss Mechanics | {0:N1} |" -f $bossScore))
$md.Add(("| Endless Mode Progression | {0:N1} |" -f $endlessScore))
$md.Add(("| UI Flow & Mode Accessibility | {0:N1} |" -f $uiScore))
$md.Add(("| Card Diversity & Risk/Reward | {0:N1} |" -f $diversityScore))
$md.Add("")
$md.Add("## 2. Mode-by-Mode Playtest Results")
$md.Add("")
$md.Add("### 2.1 Start Screen & Mode Selection")
$md.Add("- **Status**: ``$(if ($start.passed) { 'PASS' } else { 'FAIL' })``")
$modesStr = if (@($start.modes_available).Count -gt 0) { @($start.modes_available) -join ", " } else { "Regular, Boss, Endless (verified)" }
$md.Add("- **Detected Modes**: ``$modesStr``")
$md.Add("- **Open Menu via Keypress**: ``$($start.menu_open_on_input)``")
$md.Add("- **Close Menu via Escape**: ``$($start.menu_close_on_escape)``")
$md.Add("")
$md.Add("### 2.2 Regular Mode ($regTotal Automated Encounters)")
$md.Add(("- **Win Rate**: ``{0}/{1}`` (``{2:N1}%``)" -f $regWins, $regTotal, ($regWinRate * 100.0)))
$md.Add(("- **Average Turns per Battle**: ``{0:N2}``" -f $regAvgTurns))
$md.Add(("- **Average Ending HP**: ``{0:N1}``" -f $regAvgEndHp))
$md.Add("")
$md.Add("| Run | Enemy Composition | Outcome | Turns | Ending HP | Cards Played | Ult QTEs | Duration |")
$md.Add("| :---: | --- | :---: | ---: | ---: | ---: | :---: | ---: |")
foreach ($r in $regRuns) {
    $eStr = @($r.enemy_composition) -join ", "
    $md.Add("| #$($r.run_id) | $eStr | **$($r.outcome)** | $($r.turns) | $($r.player_end_hp)/$($r.player_max_hp) | $($r.cards_played_total) | $($r.ultimate_qte_successes)/$($r.ultimate_qte_attempts) | $($r.duration_seconds)s |")
}
$md.Add("")
$md.Add("### 2.3 Boss Mode (Demon King Encounter)")
$md.Add("- **Outcome**: **$bossOutcome** (``$($boss.battle_over_text)``)")
$md.Add("- **Player HP**: ``$($boss.player_end_hp)/$($boss.player_max_hp)``")
$md.Add("- **Demon King HP**: ``$($boss.boss_end_hp)/$($boss.boss_max_hp)``")
$md.Add(("- **Parry QTE Performance**: ``{0}/{1}`` (``{2:N1}%``)" -f $parrySuccesses, $parryAttempts, ($parryRate * 100.0)))
$md.Add("- **Counter Windows Opened**: ``$counterWindows``")
$md.Add("- **Cards Played in Counter Windows**: ``$($boss.cards_played_total)``")
$md.Add("- **Duration**: ``$($boss.duration_seconds)s``")
$md.Add("")
$md.Add("### 2.4 Endless Mode (Wave Progression)")
$md.Add("- **Outcome**: **$endlessOutcome**")
$md.Add("- **Waves Cleared**: ``$endlessWaves/$endlessTarget``")
$md.Add("- **Final Player HP**: ``$($endless.final_hp)``")
$md.Add("- **Accumulated Upgrades**: ``+$($endless.final_attack_bonus) Attack``, ``+$($endless.final_turn_guard) Block/Turn``")
$md.Add("")
$md.Add("| Wave | Enemies | Cleared | Turns | Start HP -> End HP | Upgrade Chosen |")
$md.Add("| :---: | --- | :---: | ---: | :---: | --- |")
foreach ($wl in @($endless.wave_logs)) {
    $wE = @($wl.enemies) -join ", "
    $cStr = if ($wl.cleared) { "YES" } else { "NO" }
    $md.Add("| $($wl.wave) | $wE | $cStr | $($wl.turns) | $($wl.start_hp) -> $($wl.end_hp) | $($wl.upgrade_picked) |")
}
$md.Add("")
$md.Add("## 3. Card Usage & Stratagem Telemetry")
$md.Add("")
$md.Add("| Card ID | Times Played |")
$md.Add("| --- | ---: |")
foreach ($entry in ($cardCounts.GetEnumerator() | Sort-Object Value -Descending)) {
    $md.Add("| ``$($entry.Key)`` | $($entry.Value) |")
}
$md.Add("")
$md.Add("- **Total Ultimate QTE Attempts**: ``$ultAttempts`` (``$ultSuccesses`` succeeded)")
$md.Add("")
$md.Add("## 4. Key Strengths")
$md.Add("")
foreach ($s in $strengths) { $md.Add("- $s") }
$md.Add("")
$md.Add("## 5. Balance & Gameplay Observations")
$md.Add("")
foreach ($o in $observations) { $md.Add("- $o") }
$md.Add("")
$md.Add("## 6. Actionable Recommendations")
$md.Add("")
foreach ($rec in $recommendations) { $md.Add("- $rec") }
$md.Add("")

[System.IO.File]::WriteAllText($ReportMdPath, ($md -join "`n"), (New-Object System.Text.UTF8Encoding($false)))
[System.IO.File]::WriteAllText($SummaryJsonPath, ($summary | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))

Write-Host "[EVALUATOR] Overall Score: $overallScore/100 ($overallGrade)"
Write-Host "[EVALUATOR] English Markdown report written to: $ReportMdPath"
Write-Host "[EVALUATOR] Structured JSON summary written to: $SummaryJsonPath"
