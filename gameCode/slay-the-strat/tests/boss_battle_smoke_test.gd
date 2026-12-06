extends Node

const KEY_CODES := {"↑": KEY_UP, "←": KEY_LEFT, "↓": KEY_DOWN, "→": KEY_RIGHT}
const ROTATION_TO_ARROW := {0: "→", 90: "↓", 180: "←", -90: "↑"}

func _read_prompt(qte: UltimateCardQTE) -> String:
	var letters := ""
	for keycap in qte.keycaps:
		var icon := keycap.get_child(0) as Control
		var arrow := icon.get_child(0) as Polygon2D
		letters += ROTATION_TO_ARROW[roundi(arrow.rotation_degrees)]
	return letters

func _wait_for_next_parry(qte: DemonKingParryQTE, casting_panel: PanelContainer) -> bool:
	var saw_casting_panel := false
	var saw_cast_progress := false
	for frame in range(360):
		if qte.telegraph_active:
			saw_casting_panel = casting_panel.visible and not qte.panel.visible
			saw_cast_progress = saw_cast_progress or qte.casting_meter.value > 0.0
		if qte.active:
			return saw_casting_panel and saw_cast_progress and not casting_panel.visible and qte.panel.visible
		await get_tree().physics_frame
	return false

func _ready() -> void:
	call_deferred("_run_test")

func _run_test() -> void:
	var battle: Node = load("res://scenes/battle/demon_king_battle.tscn").instantiate()
	get_tree().root.add_child(battle)
	get_tree().current_scene = battle
	await get_tree().process_frame
	await get_tree().create_timer(2.1).timeout

	var qte := battle.get_node("DemonKingParryQTE") as DemonKingParryQTE
	var card_qte := battle.get_node("UltimateCardQTE") as UltimateCardQTE
	var casting_panel := qte.get_node("%CastingPanel") as PanelContainer
	var counter_timer := battle.get_node("BossCounterTimer") as CounterTimer
	var counter_panel := counter_timer.get_node("CounterPanel") as PanelContainer
	var counter_label := counter_panel.get_node("CounterLayout/CounterLabel") as Label
	var tooltip := battle.get_node("BattleUI/Tooltip") as Tooptip
	if not qte.get("active"):
		_fail("QTE did not start after the boss windup.")
		return
	if card_qte.active or casting_panel.visible:
		_fail("The parry QTE should not activate the card QTE or casting panel.")
		return
	if qte.get("progress") != 0:
		_fail("QTE must wait for player input after it appears.")
		return
	var player := battle.get_node("Player") as Player
	var prompt := qte.get_node("Panel") as PanelContainer
	var rect := prompt.get_global_rect()
	print("Parry HUD: ", rect)
	if rect.end.y > 40 or rect.size.x > 120 or absf(rect.get_center().x - 128) > 1:
		_fail("The Demon King parry prompt must use the branch's compact top-center layout.")
		return
	var health_before_hit := player.stats.health
	var wrong_key := InputEventKey.new()
	var first_pattern := _read_prompt(qte)
	if first_pattern.length() != 5:
		_fail("The Demon King parry prompt should contain five inputs.")
		return
	wrong_key.keycode = KEY_D if not first_pattern.begins_with("→") else KEY_A
	wrong_key.pressed = true
	Input.parse_input_event(wrong_key)
	for frame in range(220):
		if not qte.active:
			break
		await get_tree().physics_frame
	await get_tree().process_frame
	if qte.active:
		_fail("The parry QTE should resolve after its timer expires.")
		return
	if player.stats.health != health_before_hit - 20:
		_fail("An expired QTE should deal the fireball damage.")
		return
	if battle.boss_player_turn_active or not battle.battle_ui.boss_cards_locked:
		_fail("A failed parry should skip the player turn.")
		return
	var card_sequence: Array[String] = ["up"]
	Events.ultimate_card_qte_started.emit(card_sequence, Callable(), Callable())
	await get_tree().process_frame
	if not card_qte.active or qte.active:
		_fail("A card QTE should activate independently of the Demon King parry QTE.")
		return
	if _read_prompt(card_qte) != "↑":
		_fail("The card prompt should draw an upward arrow without a font.")
		return
	var card_rect: Rect2 = card_qte.get_node("Panel").get_global_rect()
	if absf(card_rect.get_center().x - 128) > 1 or absf(card_rect.get_center().y - 72) > 1:
		_fail("The card QTE should retain its large, centered layout in the Demon King battle.")
		return
	var card_key := InputEventKey.new()
	card_key.keycode = KEY_UP
	card_key.pressed = true
	Input.parse_input_event(card_key)
	await get_tree().process_frame
	if card_qte.active:
		_fail("The independent card QTE did not resolve.")
		return
	var second_prompt_started := await _wait_for_next_parry(qte, casting_panel)
	if not second_prompt_started:
		_fail("Boss did not resume attacking after the failed parry skipped the player turn.")
		return
	var health_before_timeout := player.stats.health
	var second_pattern := _read_prompt(qte)
	if second_pattern == first_pattern:
		_fail("The spell after a miss repeated the previous prompt.")
		return
	await get_tree().create_timer(3.2).timeout
	if player.stats.health != health_before_timeout - 20:
		_fail("QTE timeout should deal the fireball damage.")
		return
	if battle.boss_player_turn_active or not battle.battle_ui.boss_cards_locked:
		_fail("A QTE timeout should skip the player turn.")
		return
	var third_prompt_started := await _wait_for_next_parry(qte, casting_panel)
	if not third_prompt_started:
		_fail("Boss did not resume attacking after the QTE timeout skipped the player turn.")
		return

	var fireball := battle.get_node("BossFireball") as Sprite2D
	var third_pattern := _read_prompt(qte)
	if third_pattern == second_pattern or third_pattern.length() != 5:
		_fail("Expected a fresh five-key prompt after timeout.")
		return
	for letter in third_pattern:
		var key_event := InputEventKey.new()
		key_event.keycode = KEY_CODES[letter]
		key_event.pressed = true
		Input.parse_input_event(key_event)
		await get_tree().process_frame

	await get_tree().process_frame
	var boss := battle.get_node("EnemyHandler/DemonKing") as Enemy
	await get_tree().create_timer(0.21).timeout
	var sword := player.sprite_2d.get_node_or_null("ParrySword") as Sprite2D
	if not sword or sword.to_global(Vector2(5, -15)).distance_to(fireball.global_position) > 2.0:
		_fail("The sword tip must contact the fireball.")
		return
	var contact := fireball.global_position
	await get_tree().create_timer(0.045).timeout
	if contact.distance_to(fireball.global_position) > 1 or battle.boss_player_turn_active:
		_fail("Parry must hold at sword contact before launch.")
		return
	await get_tree().create_timer(0.28).timeout
	if fireball.global_position.x <= contact.x or fireball.global_position.x >= boss.global_position.x or boss.is_stunned:
		_fail("Return flight must be visible before impact.")
		return
	await get_tree().create_timer(0.25).timeout
	if not boss.is_stunned or not battle.boss_player_turn_active:
		_fail("Correct QTE input did not stagger the boss and open the card window.")
		return
	if not is_instance_valid(boss.stagger_stars) or boss.stagger_stars.get_child_count() != 3:
		_fail("Boss stagger should display three stars above the boss.")
		return
	if boss.stagger_tween == null or not boss.stagger_tween.is_running():
		_fail("The boss should animate into its stunned pose after a successful parry.")
		return

	await get_tree().create_timer(0.3).timeout
	if boss.sprite_2d.texture != boss.stunned_art or boss.intent_ui.visible:
		_fail("Stun should show the kneeling pose without an attack indicator.")
		return
	await get_tree().create_timer(5.2).timeout
	if not battle.boss_player_turn_active or battle.battle_ui.boss_cards_locked or qte.active or qte.telegraph_active:
		_fail("The successful-parry player turn should remain open before the counter window expires.")
		return
	if not counter_timer.active or not counter_panel.visible or counter_label.text != "COUNTER!":
		_fail("A successful parry should show its counter countdown.")
		return
	battle.battle_ui.end_turn_button.pressed.emit()
	if battle.boss_player_turn_active or not battle.battle_ui.boss_cards_locked:
		_fail("Ending the player turn early should stop the counter window and lock cards.")
		return
	await get_tree().create_timer(0.4).timeout
	if boss.is_stunned or boss.sprite_2d.texture != boss.stats.art or not battle.battle_ui.boss_cards_locked:
		_fail("Closing the card window must restore the standing boss and lock the hand.")
		return
	var next_prompt_started := await _wait_for_next_parry(qte, casting_panel)
	var fourth_pattern := _read_prompt(qte)
	if not next_prompt_started or fourth_pattern == third_pattern:
		_fail("The spell after a successful parry must offer a new prompt.")
		return
	print("Parry prompts across miss, timeout and stun recovery: ", [first_pattern, second_pattern, third_pattern, fourth_pattern])
	for letter in fourth_pattern:
		var key := InputEventKey.new()
		key.keycode = KEY_CODES[letter]
		key.pressed = true
		Input.parse_input_event(key)
		await get_tree().process_frame
	await get_tree().create_timer(0.9).timeout
	if not battle.boss_player_turn_active or not counter_timer.active or not counter_panel.visible or counter_label.text != "COUNTER!":
		_fail("A successful parry should start the counter countdown.")
		return
	var counter_rect := counter_panel.get_global_rect()
	for card_name in ["axe_attack", "blood_ritual", "nuke", "last_gasp"]:
		var card := load("res://characters/warrior/cards/warrior_%s.tres" % card_name) as Card
		var description := card.get_tooltip_text(player.stats)
		tooltip.show_tooltip(card.icon, description)
		await get_tree().process_frame
		await get_tree().process_frame
		var description_label := tooltip.get_node("%TooptipText") as RichTextLabel
		var popup := tooltip.get_global_rect()
		var hand := battle.get_node("BattleUI/hand") as Control
		if popup.size.y > 32 or popup.end.y > hand.get_global_rect().position.y:
			_fail("Card tooltip should stay compact and above the hand: %s, %s" % [card_name, popup])
			return
		if description_label.text != description or description_label.get_content_height() > description_label.size.y:
			_fail("Card tooltip should display the full live description: %s" % card_name)
			return
	tooltip.hide_tooltip()
	var tooltip_rect := tooltip.get_global_rect()
	if counter_rect.position.x < tooltip_rect.end.x or counter_rect.end.x > 256:
		_fail("The counter timer should sit at the right edge without covering the tooltip.")
		return
	await get_tree().create_timer(5.2).timeout
	if not battle.boss_player_turn_active or not counter_timer.active:
		_fail("The counter window should remain open before 6.5 seconds.")
		return
	card_qte.start(
		["up"],
		Callable(self, "_fail").bind("Counter expiry should cancel an unfinished ultimate cast."),
		Callable(self, "_fail").bind("Counter expiry should cancel an unfinished ultimate cast.")
	)
	await get_tree().create_timer(counter_timer.duration - counter_timer.elapsed + 0.08).timeout
	if battle.boss_player_turn_active or not battle.battle_ui.boss_cards_locked or counter_timer.active or counter_panel.visible or card_qte.active:
		_fail("The 6.5-second counter window should cancel the ultimate cast and end the player turn.")
		return
	boss.take_damage(999)
	await get_tree().create_timer(0.34).timeout
	if not boss.dying or battle.battle_over_requested or not battle.battle_ui.boss_cards_locked:
		_fail("Lethal hit should lock cards and play the death sequence before victory.")
		return
	await get_tree().create_timer(0.40).timeout
	if boss.sprite_2d.visible or battle.battle_over_requested:
		_fail("Explosion should replace the boss before the result panel.")
		return
	await get_tree().create_timer(0.65).timeout
	if is_instance_valid(boss) or not battle.battle_over_requested:
		_fail("The explosion must finish and yield to the result screen.")
		return
	get_tree().current_scene = null
	battle.free()
	var defeat_battle: Node = load("res://scenes/battle/demon_king_battle.tscn").instantiate()
	get_tree().root.add_child(defeat_battle)
	get_tree().current_scene = defeat_battle
	await get_tree().process_frame
	player = defeat_battle.get_node("Player") as Player
	player.stats.block = 0
	player.stats.health = 1
	player.take_damage(1)
	await get_tree().create_timer(0.8).timeout
	if not is_instance_valid(player) or not player.is_defeated or absf(player.sprite_2d.rotation) < deg_to_rad(60):
		_fail("A defeated player should remain visible lying down.")
		return
	print("Sword contact, turn-based boss, player death and victory passed.")
	get_tree().quit(0)

func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(1)
