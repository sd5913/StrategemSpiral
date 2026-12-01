extends Node

func _ready() -> void:
	call_deferred("exercise")

func exercise() -> void:
	var run = preload("res://scenes/battle/endless.tscn").instantiate()
	add_child(run)
	for choice in [0, 1, 2]:
		await get_tree().process_frame
		var battle = run.battle
		var slots = battle.enemy_handler.get_children()
		if slots.is_empty() or slots.size() > 3:
			return fail("formation")
		battle.player.stats.health = 10
		for enemy in slots:
			enemy.stats.health = 0
			enemy.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
		if not run.choosing or not get_tree().paused:
			return fail("reward missing")
		run.get_node("HUD/Rewards/Choices").get_child(choice).pressed.emit()
		if get_tree().paused or run.battle.player.stats.health != (22 if choice == 2 else 10):
			return fail("health carry")
	if run.wave != 4 or run.power != 2 or run.battle.player.stats.block != 2:
		return fail("upgrade carry")
	var axe := load("res://characters/warrior/cards/warrior_axe_attack.tres") as Card
	var sweep := load("res://characters/warrior/cards/warrior_sweep_attack.tres") as Card
	var axe_tooltip := axe.get_tooltip_text(run.battle.player.stats)
	var sweep_tooltip := sweep.get_tooltip_text(run.battle.player.stats)
	if not axe_tooltip.contains('[color="ff0000"]8[/color]'):
		return fail("upgraded axe tooltip damage")
	if not sweep_tooltip.contains('[color="ff0000"] 5 [/color]'):
		return fail("upgraded sweep tooltip damage")
	run.battle.player.stats.health = 0
	Events.player_died.emit()
	if run.choosing or not get_tree().paused:
		return fail("defeat")
	print("PASS: three wave victories, all rewards, fourth wave defeat")
	get_tree().quit()

func fail(reason: String) -> void:
	push_error(reason)
	get_tree().quit(1)
