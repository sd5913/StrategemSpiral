extends SceneTree

# Standalone AI Playtest Bot for StrategemSpiral (Zero-Impact External Runner)
# Run with:
#   godot --headless --path <path-to-slay-the-strat> --script <path-to-godot_ai_bot.gd> -- --output <json-path>
#
# This script never modifies any game scene, resource, or script. It instantiates
# the live game scenes in an isolated headless session, plays through Start Screen,
# Regular Combat, Demon King Boss Battle, and Endless Mode using a tactical AI agent,
# and writes structured JSON telemetry for English evaluation reporting.

const START_SCREEN_PATH := "res://scenes/ui/start_screen.tscn"
const REGULAR_BATTLE_PATH := "res://scenes/battle/battle.tscn"
const BOSS_BATTLE_PATH := "res://scenes/battle/demon_king_battle.tscn"
const ENDLESS_MODE_PATH := "res://scenes/battle/endless.tscn"

const DIR_TO_KEY := {
	"up": KEY_UP,
	"down": KEY_DOWN,
	"left": KEY_LEFT,
	"right": KEY_RIGHT,
}

const ARROW_TO_KEY := {
	"↑": KEY_UP,
	"↓": KEY_DOWN,
	"←": KEY_LEFT,
	"→": KEY_RIGHT,
}

const REGULAR_RUNS := 3
const ENDLESS_TARGET_WAVES := 5
const MAX_TURNS_PER_BATTLE := 25
const MAX_SECONDS_PER_BATTLE := 90.0

var output_path := ""
var battle_over_triggered := false
var last_battle_over_text := ""
var last_battle_over_type := -1
var current_hand_ready := false
var current_enemy_turn_ended := false
var total_player_hits := 0


func _initialize() -> void:
	output_path = _parse_output_path()
	call_deferred("_run_all_playtests")


func _parse_output_path() -> String:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--output" and i + 1 < args.size():
			return args[i + 1]
	var script_dir := (get_script() as Script).resource_path.get_base_dir()
	if script_dir.is_empty():
		return "playtest_telemetry.json"
	return script_dir.path_join("reports/playtest_telemetry.json")


func _run_all_playtests() -> void:
	var suite_start_ms := Time.get_ticks_msec()
	var events := root.get_node_or_null("Events")
	if events:
		events.battle_over_screen_requested.connect(_on_battle_over_screen_requested)
		events.player_hand_drawn.connect(_on_player_hand_drawn)
		events.enemy_turn_ended.connect(_on_enemy_turn_ended)
		events.player_hit.connect(_on_player_hit)

	print("[AI-BOT] Starting StrategemSpiral automated playtest suite...")

	var start_screen_result := await _test_start_screen()
	print("[AI-BOT] Start screen check: %s" % ("PASS" if start_screen_result["passed"] else "FAIL"))

	var regular_results: Array = []
	for run_idx in range(REGULAR_RUNS):
		print("[AI-BOT] Running Regular Mode battle %d/%d..." % [run_idx + 1, REGULAR_RUNS])
		var res := await _play_regular_battle(run_idx + 1)
		regular_results.append(res)
		print("[AI-BOT] Regular battle #%d -> %s (turns=%d, hp=%d/%d)" % [
			run_idx + 1, res["outcome"], res["turns"], res["player_end_hp"], res["player_max_hp"]
		])

	print("[AI-BOT] Running Demon King Boss Mode battle...")
	var boss_result := await _play_boss_battle()
	print("[AI-BOT] Boss battle -> %s (parries=%d/%d, hp=%d/%d, boss_hp=%d/%d)" % [
		boss_result["outcome"],
		boss_result["parry_successes"],
		boss_result["parry_attempts"],
		boss_result["player_end_hp"],
		boss_result["player_max_hp"],
		boss_result["boss_end_hp"],
		boss_result["boss_max_hp"],
	])

	print("[AI-BOT] Running Endless Mode (target up to %d waves)..." % ENDLESS_TARGET_WAVES)
	var endless_result := await _play_endless_mode()
	print("[AI-BOT] Endless mode -> %s (waves_cleared=%d, final_hp=%d)" % [
		endless_result["outcome"],
		endless_result["waves_cleared"],
		endless_result["final_hp"],
	])

	var total_duration_sec := float(Time.get_ticks_msec() - suite_start_ms) / 1000.0
	var telemetry := {
		"game_name": "StrategemSpiral (slayTheStrat)",
		"godot_version": Engine.get_version_info().get("string", "unknown"),
		"timestamp_utc": Time.get_datetime_string_from_system(true),
		"total_duration_seconds": snappedf(total_duration_sec, 0.01),
		"isolation_mode": "external_headless_scenetree_zero_game_file_modification",
		"start_screen": start_screen_result,
		"regular_mode": {
			"runs_attempted": REGULAR_RUNS,
			"runs": regular_results,
		},
		"boss_mode": boss_result,
		"endless_mode": endless_result,
	}

	_write_json(output_path, telemetry)
	print("[AI-BOT] Telemetry written to: %s" % output_path)
	quit(0)


func _on_battle_over_screen_requested(text: String, type: int) -> void:
	battle_over_triggered = true
	last_battle_over_text = text
	last_battle_over_type = type


func _on_player_hand_drawn() -> void:
	current_hand_ready = true


func _on_enemy_turn_ended() -> void:
	current_enemy_turn_ended = true


func _on_player_hit() -> void:
	total_player_hits += 1


func _reset_run_flags() -> void:
	paused = false
	battle_over_triggered = false
	last_battle_over_text = ""
	last_battle_over_type = -1
	current_hand_ready = false
	current_enemy_turn_ended = false
	total_player_hits = 0


func _cleanup_scene(node: Node) -> void:
	paused = false
	if is_instance_valid(node):
		if node.get_parent():
			node.get_parent().remove_child(node)
		node.queue_free()
	await _wait_frames(3)


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _send_key(keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	Input.parse_input_event(ev)


func _read_qte_keys(qte: Node) -> Array[int]:
	var result: Array[int] = []
	if not is_instance_valid(qte):
		return result
	var seq = qte.get("sequence")
	if seq is Array and not seq.is_empty():
		for item in seq:
			var key_str := str(item)
			if DIR_TO_KEY.has(key_str):
				result.append(DIR_TO_KEY[key_str])
		if not result.is_empty():
			return result
	var keycaps = qte.get("keycaps")
	if keycaps is Array:
		for kc in keycaps:
			if is_instance_valid(kc) and kc.get_child_count() > 0:
				var arrow_text := str(kc.get_child(0).text)
				if ARROW_TO_KEY.has(arrow_text):
					result.append(ARROW_TO_KEY[arrow_text])
	return result


func _solve_active_qte(qte: Node, keystroke_delay_sec: float = 0.04) -> bool:
	if not is_instance_valid(qte) or not bool(qte.get("active")):
		return false
	var keys := _read_qte_keys(qte)
	if keys.is_empty():
		return false
	for k in keys:
		if not is_instance_valid(qte) or not bool(qte.get("active")):
			break
		_send_key(k)
		await create_timer(keystroke_delay_sec, true).timeout
	await _wait_frames(2)
	return not bool(qte.get("active"))


func _test_start_screen() -> Dictionary:
	_reset_run_flags()
	var issues: Array[String] = []
	var scene: Node = load(START_SCREEN_PATH).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _wait_frames(4)

	var title_label: Node = scene.get_node_or_null("Title")
	var mode_menu: Node = scene.get_node_or_null("ModeMenu")
	var regular_btn: Node = scene.get_node_or_null("ModeMenu/ModeButtons/Regular")
	var boss_btn: Node = scene.get_node_or_null("ModeMenu/ModeButtons/Boss")
	var endless_btn: Node = scene.get_node_or_null("ModeMenu/ModeButtons/Endless")

	if title_label == null:
		issues.append("Title label node missing on start screen.")
	if mode_menu == null:
		issues.append("ModeMenu node missing on start screen.")
	if regular_btn == null or boss_btn == null or endless_btn == null:
		issues.append("One or more mode buttons (Regular/Boss/Endless) are missing.")

	var menu_opened := false
	var menu_closed_with_esc := false
	if mode_menu != null:
		_send_key(KEY_SPACE)
		await _wait_frames(3)
		menu_opened = bool(scene.get("menu_open")) and bool(mode_menu.visible)
		if not menu_opened:
			issues.append("Pressing Space did not open the ModeMenu.")
		_send_key(KEY_ESCAPE)
		await _wait_frames(3)
		menu_closed_with_esc = not bool(scene.get("menu_open")) and not bool(mode_menu.visible)
		if not menu_closed_with_esc:
			issues.append("Pressing Escape did not close the ModeMenu.")

	var has_all_modes := regular_btn != null and boss_btn != null and endless_btn != null
	await _cleanup_scene(scene)
	return {
		"passed": issues.is_empty(),
		"modes_available": ["Regular", "Boss", "Endless"] if has_all_modes else [],
		"menu_open_on_input": menu_opened,
		"menu_close_on_escape": menu_closed_with_esc,
		"issues": issues,
	}


func _get_alive_enemies(battle: Node) -> Array:
	var alive: Array = []
	if not is_instance_valid(battle):
		return alive
	var handler: Node = battle.get_node_or_null("EnemyHandler")
	if not is_instance_valid(handler):
		return alive
	for child in handler.get_children():
		if is_instance_valid(child) and not child.is_queued_for_deletion():
			var st = child.get("stats")
			if st != null and int(st.get("health")) > 0:
				alive.append(child)
	return alive


func _enemy_name(enemy: Node) -> String:
	if not is_instance_valid(enemy):
		return "unknown"
	var st = enemy.get("stats")
	if st != null and st.get("ai") != null:
		var path := str(st.get("ai").resource_path).get_file().get_basename()
		if path.contains("wolf"):
			return "Wolf"
		if path.contains("golem"):
			return "Golem"
		if path.contains("ghost"):
			return "Skeleton/Ghost"
		if path.contains("gob"):
			return "Goblin"
		if path.contains("demon_king"):
			return "DemonKing"
		return path
	return enemy.name


func _estimate_incoming_damage(enemies: Array) -> int:
	var incoming := 0
	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		var act = enemy.get("current_action")
		if act == null:
			continue
		var intent = act.get("intent")
		if intent == null:
			continue
		var intent_num := str(intent.get("number")).strip_edges()
		if intent_num.is_valid_int():
			incoming += int(intent_num)
	return incoming


func _choose_target(enemies: Array) -> Node:
	if enemies.is_empty():
		return null
	# Respect Golem protection mechanic: attacking any ally redirects to the protecting Golem.
	for enemy in enemies:
		if bool(enemy.get("is_protecting_allies")):
			return enemy
	# Otherwise focus lowest-HP enemy to remove incoming damage quickly.
	var best: Node = enemies[0]
	for enemy in enemies:
		if int(enemy.get("stats").get("health")) < int(best.get("stats").get("health")):
			best = enemy
	return best


func _score_card(card: Resource, player: Node, enemies: Array, incoming_dmg: int, is_boss: bool) -> float:
	if card == null or not is_instance_valid(player):
		return -999.0
	var pstats = player.get("stats")
	if pstats == null or not pstats.call("can_play_card", card):
		return -999.0

	var hp := int(pstats.get("health"))
	var block := int(pstats.get("block"))
	var total_enemy_hp := 0
	for e in enemies:
		total_enemy_hp += int(e.get("stats").get("health"))

	match str(card.get("id")):
		"nuke_30_kill_streak":
			# High-risk AoE: 30 damage to everyone including player; safe if player survives or wipes all enemies cleanly.
			if hp > 32 and (enemies.size() >= 2 or total_enemy_hp >= 25):
				return 115.0
			return -50.0
		"adda_swap_health":
			# Swaps player HP with sum of all enemies' HP; huge upside when enemy total HP > player HP.
			if total_enemy_hp > hp + 8:
				return 125.0
			return -50.0
		"wssws_blood_ritual":
			# Doubles HP but drains 7 HP per turn; useful when low HP and not already draining.
			if hp <= 18 and hp >= 6 and int(pstats.get("blood_ritual_loss_per_turn")) == 0 and total_enemy_hp > 18:
				return 95.0
			return -50.0
		"last_gasp":
			# Drops HP to 5 and grants 3x damage; useful when already near 5 HP or going for lethal.
			if hp <= 9 and int(pstats.get("damage_multiplier")) == 1 and not is_boss:
				return 88.0
			return -50.0
		"warrior_sweep":
			if enemies.size() >= 2:
				return 82.0 + float(enemies.size()) * 6.0
			return 40.0
		"warrior_axe_attack":
			var dmg := (6 + int(pstats.get("attack_bonus"))) * int(pstats.get("damage_multiplier"))
			var target := _choose_target(enemies)
			if target and int(target.get("stats").get("health")) + int(target.get("stats").get("block")) <= dmg:
				return 92.0 # Lethal on a target!
			return 68.0
		"warrior_block":
			var unblocked := incoming_dmg - block
			if unblocked >= 5 and hp <= 28:
				return 86.0
			if unblocked >= 8:
				return 76.0
			if is_boss:
				return 20.0 # Boss attacks are countered by Parry QTE, prioritize DPS during counter window.
			return 35.0
		"mana_surge":
			if total_enemy_hp > 12:
				return 55.0
			return 15.0
		_:
			return 30.0


func _play_single_turn(battle: Node, metrics: Dictionary, is_boss: bool = false, max_actions: int = 8) -> void:
	var player: Node = battle.get_node_or_null("Player")
	var battle_ui: Node = battle.get_node_or_null("BattleUI")
	var ultimate_qte: Node = battle.get_node_or_null("UltimateCardQTE")
	if not is_instance_valid(player) or not is_instance_valid(battle_ui):
		return

	var hand_node: Node = battle_ui.get("hand")
	var end_turn_btn: Node = battle_ui.get("end_turn_button")

	var actions_taken := 0
	while actions_taken < max_actions:
		if battle_over_triggered or paused:
			return
		if is_boss and not bool(battle.get("boss_player_turn_active")):
			return

		var enemies := _get_alive_enemies(battle)
		if enemies.is_empty() or int(player.get("stats").get("health")) <= 0:
			return

		var incoming_dmg := _estimate_incoming_damage(enemies)
		var best_card_ui: Node = null
		var best_score := 0.0

		for child in hand_node.get_children():
			if not is_instance_valid(child) or child.is_queued_for_deletion():
				continue
			var card_res = child.get("card")
			if card_res == null:
				continue
			if bool(child.get("disabled")) or not bool(child.get("playable")):
				continue
			var score := _score_card(card_res, player, enemies, incoming_dmg, is_boss)
			if score > best_score:
				best_score = score
				best_card_ui = child

		if best_card_ui == null:
			break

		var chosen_card = best_card_ui.get("card")
		var card_id := str(chosen_card.get("id"))
		var is_ult := bool(chosen_card.get("is_ultimate"))
		var enemy_hp_before := 0
		for e in enemies:
			enemy_hp_before += int(e.get("stats").get("health"))

		var targets: Array[Node] = []
		if bool(chosen_card.call("is_single_targeted")):
			var chosen := _choose_target(enemies)
			if chosen == null:
				break
			targets.append(chosen)
		else:
			targets.append(player)

		best_card_ui.set("targets", targets)
		best_card_ui.call("play")
		actions_taken += 1

		metrics["cards_played_total"] = int(metrics["cards_played_total"]) + 1
		var by_id: Dictionary = metrics["cards_played_by_id"]
		by_id[card_id] = int(by_id.get(card_id, 0)) + 1

		await _wait_frames(2)

		# Handle Ultimate Card QTE if triggered
		if is_ult and is_instance_valid(ultimate_qte) and bool(ultimate_qte.get("active")):
			metrics["ultimate_qte_attempts"] = int(metrics["ultimate_qte_attempts"]) + 1
			var solved := await _solve_active_qte(ultimate_qte, 0.035)
			if solved:
				metrics["ultimate_qte_successes"] = int(metrics["ultimate_qte_successes"]) + 1
			# Nuke has a ~3.9s cutscene
			if card_id == "nuke_30_kill_streak":
				var waited := 0.0
				while waited < 5.0 and not battle_over_triggered and not paused:
					if not bool(battle.get("battle_over_resolution_in_progress")) and waited > 0.5:
						break
					await create_timer(0.15, true).timeout
					waited += 0.15
		else:
			# Wait briefly for attack lunge / damage tween
			await create_timer(0.32, true).timeout

		var enemies_after := _get_alive_enemies(battle)
		var enemy_hp_after := 0
		for e in enemies_after:
			enemy_hp_after += int(e.get("stats").get("health"))
		var dmg_delta := maxi(enemy_hp_before - enemy_hp_after, 0)
		metrics["damage_dealt_estimate"] = int(metrics["damage_dealt_estimate"]) + dmg_delta

	# End player turn if still active
	if not battle_over_triggered and not paused:
		if is_boss and not bool(battle.get("boss_player_turn_active")):
			return
		if is_instance_valid(end_turn_btn) and not bool(end_turn_btn.get("disabled")):
			end_turn_btn.pressed.emit()


func _play_regular_battle(run_number: int) -> Dictionary:
	_reset_run_flags()
	var start_ms := Time.get_ticks_msec()
	var battle: Node = load(REGULAR_BATTLE_PATH).instantiate()
	root.add_child(battle)
	current_scene = battle
	await _wait_frames(3)

	var player: Node = battle.get_node("Player")
	var start_hp := int(player.get("stats").get("health"))
	var max_hp := int(player.get("stats").get("max_health"))
	var enemy_types: Array[String] = []
	for e in _get_alive_enemies(battle):
		enemy_types.append(_enemy_name(e))

	var metrics := {
		"run_id": run_number,
		"enemy_composition": enemy_types,
		"player_start_hp": start_hp,
		"player_max_hp": max_hp,
		"player_end_hp": start_hp,
		"turns": 0,
		"cards_played_total": 0,
		"cards_played_by_id": {},
		"ultimate_qte_attempts": 0,
		"ultimate_qte_successes": 0,
		"damage_dealt_estimate": 0,
		"player_hits_taken": 0,
		"outcome": "TIMEOUT",
		"battle_over_text": "",
		"duration_seconds": 0.0,
	}

	var elapsed := 0.0
	while not battle_over_triggered and metrics["turns"] < MAX_TURNS_PER_BATTLE and elapsed < MAX_SECONDS_PER_BATTLE:
		# Wait for hand to finish drawing
		var wait_hand := 0.0
		while not current_hand_ready and not battle_over_triggered and wait_hand < 8.0:
			await create_timer(0.1, true).timeout
			wait_hand += 0.1
			elapsed += 0.1

		if battle_over_triggered:
			break

		current_hand_ready = false
		current_enemy_turn_ended = false
		metrics["turns"] = int(metrics["turns"]) + 1

		await _play_single_turn(battle, metrics, false)

		# Wait for enemies to complete their turn
		var wait_enemy := 0.0
		while not current_enemy_turn_ended and not battle_over_triggered and wait_enemy < 12.0:
			await create_timer(0.1, true).timeout
			wait_enemy += 0.1
			elapsed += 0.1

	metrics["player_end_hp"] = int(player.get("stats").get("health")) if is_instance_valid(player) and player.get("stats") != null else 0
	metrics["player_hits_taken"] = total_player_hits
	metrics["outcome"] = _outcome_name()
	metrics["battle_over_text"] = last_battle_over_text
	metrics["duration_seconds"] = snappedf(float(Time.get_ticks_msec() - start_ms) / 1000.0, 0.01)

	await _cleanup_scene(battle)
	return metrics


func _play_boss_battle() -> Dictionary:
	_reset_run_flags()
	var start_ms := Time.get_ticks_msec()
	var battle: Node = load(BOSS_BATTLE_PATH).instantiate()
	root.add_child(battle)
	current_scene = battle
	await _wait_frames(4)

	var player: Node = battle.get_node("Player")
	var boss: Node = battle.get_node_or_null("EnemyHandler/DemonKing")
	var parry_qte: Node = battle.get_node_or_null("DemonKingParryQTE")

	var start_hp := int(player.get("stats").get("health"))
	var max_hp := int(player.get("stats").get("max_health"))
	var boss_max_hp := int(boss.get("stats").get("max_health")) if is_instance_valid(boss) and boss.get("stats") != null else 0

	var metrics := {
		"player_start_hp": start_hp,
		"player_max_hp": max_hp,
		"player_end_hp": start_hp,
		"boss_max_hp": boss_max_hp,
		"boss_end_hp": boss_max_hp,
		"parry_attempts": 0,
		"parry_successes": 0,
		"parry_failures": 0,
		"counter_windows_opened": 0,
		"cards_played_total": 0,
		"cards_played_by_id": {},
		"ultimate_qte_attempts": 0,
		"ultimate_qte_successes": 0,
		"damage_dealt_estimate": 0,
		"player_hits_taken": 0,
		"outcome": "TIMEOUT",
		"battle_over_text": "",
		"duration_seconds": 0.0,
	}

	var elapsed := 0.0
	var max_boss_seconds := 110.0
	while not battle_over_triggered and elapsed < max_boss_seconds:
		if is_instance_valid(parry_qte) and bool(parry_qte.get("active")):
			metrics["parry_attempts"] = int(metrics["parry_attempts"]) + 1
			var parried := await _solve_active_qte(parry_qte, 0.04)
			if parried:
				metrics["parry_successes"] = int(metrics["parry_successes"]) + 1
			else:
				metrics["parry_failures"] = int(metrics["parry_failures"]) + 1
			# Wait for reflected fireball to stagger boss and open counter window
			var wait_counter := 0.0
			while not bool(battle.get("boss_player_turn_active")) and not battle_over_triggered and wait_counter < 2.5:
				await create_timer(0.08, true).timeout
				wait_counter += 0.08
				elapsed += 0.08

		if battle_over_triggered:
			break

		if bool(battle.get("boss_player_turn_active")):
			metrics["counter_windows_opened"] = int(metrics["counter_windows_opened"]) + 1
			# Ensure cards are ready and play swiftly within the 6.5s counter window
			await _wait_frames(3)
			await _play_single_turn(battle, metrics, true, 6)
			# Wait for boss turn closure before next loop
			var wait_close := 0.0
			while bool(battle.get("boss_player_turn_active")) and not battle_over_triggered and wait_close < 7.0:
				await create_timer(0.1, true).timeout
				wait_close += 0.1
				elapsed += 0.1
		else:
			await create_timer(0.08, true).timeout
			elapsed += 0.08

	metrics["player_end_hp"] = int(player.get("stats").get("health")) if is_instance_valid(player) and player.get("stats") != null else 0
	metrics["boss_end_hp"] = int(boss.get("stats").get("health")) if is_instance_valid(boss) and boss.get("stats") != null else 0
	metrics["player_hits_taken"] = total_player_hits
	metrics["outcome"] = _outcome_name()
	metrics["battle_over_text"] = last_battle_over_text
	metrics["duration_seconds"] = snappedf(float(Time.get_ticks_msec() - start_ms) / 1000.0, 0.01)

	await _cleanup_scene(battle)
	return metrics


func _play_endless_mode() -> Dictionary:
	_reset_run_flags()
	var start_ms := Time.get_ticks_msec()
	var endless: Node = load(ENDLESS_MODE_PATH).instantiate()
	root.add_child(endless)
	current_scene = endless
	await _wait_frames(4)

	var waves_cleared := 0
	var upgrades_chosen: Array[String] = []
	var wave_logs: Array = []
	var reward_names := ["Ember Fang (+2 attack)", "Iron Ward (+2 block/turn)", "Heart Flask (Heal 12 HP)"]
	var final_outcome := "COMPLETED_TARGET_WAVES"
	var final_hp := 0

	var metrics := {
		"cards_played_total": 0,
		"cards_played_by_id": {},
		"ultimate_qte_attempts": 0,
		"ultimate_qte_successes": 0,
		"damage_dealt_estimate": 0,
	}

	for _w in range(ENDLESS_TARGET_WAVES):
		var battle: Node = endless.get("battle")
		if not is_instance_valid(battle):
			final_outcome = "ERROR_NO_BATTLE"
			break

		var wave_num: int = int(endless.get("wave"))
		var player: Node = battle.get_node("Player")
		var wave_start_hp := int(player.get("stats").get("health"))
		var enemy_types: Array[String] = []
		for e in _get_alive_enemies(battle):
			enemy_types.append(_enemy_name(e))

		var turns := 0
		var elapsed := 0.0
		current_hand_ready = false
		while not battle_over_triggered and not bool(endless.get("choosing")) and turns < MAX_TURNS_PER_BATTLE and elapsed < 60.0:
			var wait_hand := 0.0
			while not current_hand_ready and not battle_over_triggered and not bool(endless.get("choosing")) and wait_hand < 8.0:
				await create_timer(0.1, true).timeout
				wait_hand += 0.1
				elapsed += 0.1

			if battle_over_triggered or bool(endless.get("choosing")):
				break

			current_hand_ready = false
			current_enemy_turn_ended = false
			turns += 1
			await _play_single_turn(battle, metrics, false)

			var wait_enemy := 0.0
			while not current_enemy_turn_ended and not battle_over_triggered and not bool(endless.get("choosing")) and wait_enemy < 10.0:
				await create_timer(0.1, true).timeout
				wait_enemy += 0.1
				elapsed += 0.1

		final_hp = int(player.get("stats").get("health")) if is_instance_valid(player) and player.get("stats") != null else 0

		if bool(endless.get("choosing")):
			waves_cleared += 1
			var choice_idx := 0
			if final_hp <= int(float(player.get("stats").get("max_health")) * 0.65):
				choice_idx = 2 # Heart Flask
			elif int(endless.get("power")) <= int(endless.get("guard")):
				choice_idx = 0 # Ember Fang
			else:
				choice_idx = 1 # Iron Ward

			upgrades_chosen.append(reward_names[choice_idx])
			wave_logs.append({
				"wave": wave_num,
				"enemies": enemy_types,
				"turns": turns,
				"start_hp": wave_start_hp,
				"end_hp": final_hp,
				"cleared": true,
				"upgrade_picked": reward_names[choice_idx],
			})

			if waves_cleared >= ENDLESS_TARGET_WAVES:
				final_outcome = "TARGET_WAVES_CLEARED"
				break

			var choices_box: Node = endless.get_node_or_null("HUD/Rewards/Choices")
			if choices_box and choices_box.get_child_count() > choice_idx:
				choices_box.get_child(choice_idx).pressed.emit()
				await _wait_frames(4)
			else:
				final_outcome = "ERROR_REWARD_UI"
				break
		else:
			wave_logs.append({
				"wave": wave_num,
				"enemies": enemy_types,
				"turns": turns,
				"start_hp": wave_start_hp,
				"end_hp": final_hp,
				"cleared": false,
				"upgrade_picked": "None",
			})
			final_outcome = _outcome_name() if battle_over_triggered else "TIMEOUT"
			break

	var final_power: int = int(endless.get("power"))
	var final_guard: int = int(endless.get("guard"))
	await _cleanup_scene(endless)

	return {
		"target_waves": ENDLESS_TARGET_WAVES,
		"waves_cleared": waves_cleared,
		"outcome": final_outcome,
		"final_hp": final_hp,
		"final_attack_bonus": final_power,
		"final_turn_guard": final_guard,
		"upgrades_chosen": upgrades_chosen,
		"wave_logs": wave_logs,
		"cards_played_total": metrics["cards_played_total"],
		"cards_played_by_id": metrics["cards_played_by_id"],
		"ultimate_qte_attempts": metrics["ultimate_qte_attempts"],
		"ultimate_qte_successes": metrics["ultimate_qte_successes"],
		"duration_seconds": snappedf(float(Time.get_ticks_msec() - start_ms) / 1000.0, 0.01),
	}


func _outcome_name() -> String:
	if not battle_over_triggered:
		return "TIMEOUT"
	match last_battle_over_type:
		0:
			return "WIN"
		1:
			return "LOSE"
		2:
			return "OBLITERATED"
		_:
			return "UNKNOWN"


func _write_json(path: String, data: Dictionary) -> void:
	var dir_path := path.get_base_dir()
	if not dir_path.is_empty():
		DirAccess.make_dir_recursive_absolute(dir_path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data, "\t"))
		file.close()
	else:
		push_error("[AI-BOT] Failed to write telemetry JSON to: %s" % path)
