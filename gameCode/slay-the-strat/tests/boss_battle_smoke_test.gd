extends Node

const KEY_CODES := {"↑": KEY_UP, "←": KEY_LEFT, "↓": KEY_DOWN, "→": KEY_RIGHT}

func _read_prompt(qte: Node) -> String:
	var letters := ""
	for keycap in qte.keycaps:
		letters += keycap.get_child(0).text
	return letters

func _ready() -> void:
	call_deferred("_run_test")

func _run_test() -> void:
	var battle: Node = load("res://scenes/battle/demon_king_battle.tscn").instantiate()
	get_tree().root.add_child(battle)
	get_tree().current_scene = battle
	await get_tree().process_frame
	await get_tree().create_timer(2.1).timeout

	var qte: Node = battle.get_node("UltimateCardQTE")
	if not qte.get("active"):
		_fail("QTE did not start after the boss windup.")
		return
	if qte.get("progress") != 0:
		_fail("QTE must wait for player input after it appears.")
		return
	var player := battle.get_node("Player") as Player
	var prompt := qte.get_node("Panel") as Control
	var rect := prompt.get_global_rect()
	print("Parry HUD: ", rect)
	if rect.end.y > 30 or rect.size.x > 120 or absf(rect.get_center().x - 128) > 1:
		_fail("Parry HUD must fit in the top strip and stay centered.")
		return
	var health_before_hit := player.stats.health
	var wrong_key := InputEventKey.new()
	var first_pattern := _read_prompt(qte)
	wrong_key.keycode = KEY_D if not first_pattern.begins_with("→") else KEY_A
	wrong_key.pressed = true
	Input.parse_input_event(wrong_key)
	await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	if player.stats.health != health_before_hit - 10:
		_fail("Wrong QTE input should deal the fireball damage.")
		return
	if not qte.get("telegraph_active"):
		_fail("Boss should start charging its next fireball after a failed parry.")
		return
	await get_tree().create_timer(2.1).timeout
	if not qte.get("active"):
		_fail("Boss did not restart its QTE after the failed-parry recovery windup.")
		return
	var health_before_timeout := player.stats.health
	var second_pattern := _read_prompt(qte)
	if second_pattern == first_pattern:
		_fail("The spell after a miss repeated the previous prompt.")
		return
	await get_tree().create_timer(3.2).timeout
	if player.stats.health != health_before_timeout - 10:
		_fail("QTE timeout should deal the fireball damage.")
		return
	if not qte.get("telegraph_active"):
		_fail("Boss should begin another windup after the QTE timeout.")
		return
	await get_tree().create_timer(2.1).timeout
	if not qte.get("active"):
		_fail("Boss did not restart its QTE after timeout recovery.")
		return

	var fireball := battle.get_node("BossFireball") as Sprite2D
	var third_pattern := _read_prompt(qte)
	if third_pattern == second_pattern or third_pattern.length() != 4:
		_fail("Expected a fresh four-key prompt after timeout.")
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
	if contact.distance_to(fireball.global_position) > 1 or battle.punish_window_active:
		_fail("Parry must hold at sword contact before launch.")
		return
	await get_tree().create_timer(0.28).timeout
	if fireball.global_position.x <= contact.x or fireball.global_position.x >= boss.global_position.x or boss.is_stunned:
		_fail("Return flight must be visible before impact.")
		return
	await get_tree().create_timer(0.25).timeout
	if not boss.is_stunned or not battle.punish_window_active:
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
	battle.battle_ui.end_turn_button.pressed.emit()
	if battle.punish_window_active or not battle.punish_timer.is_stopped():
		_fail("Ending early must disarm the original card-window timer.")
		return
	await get_tree().create_timer(5.0).timeout
	if boss.is_stunned or boss.sprite_2d.texture != boss.stats.art or not battle.battle_ui.boss_cards_locked:
		_fail("Closing the card window must restore the standing boss and lock the hand.")
		return
	for frame in range(360):
		if qte.active:
			break
		await get_tree().physics_frame
	var fourth_pattern := _read_prompt(qte)
	if not qte.active or fourth_pattern == third_pattern:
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
	print("Sword contact, charged return, boss explosion and victory passed.")
	get_tree().quit(0)

func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(1)
