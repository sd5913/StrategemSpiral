extends Node

const BATTLE := preload("res://scenes/battle/battle.tscn")
const REWARDS := [
	["Ember Fang", "+2 attack", preload("res://art/endless_fang.png")],
	["Iron Ward", "+2 block/turn", preload("res://art/endless_ward.png")],
	["Heart Flask", "Heal 12 HP", preload("res://art/endless_flask.png")],
]

var wave := 1
var health := -1
var power := 0
var guard := 0
var battle
var choosing := false

func _ready() -> void:
	for i in REWARDS.size():
		var button := Button.new()
		button.text = "%s\n%s" % [REWARDS[i][0], REWARDS[i][1]]
		button.icon = REWARDS[i][2]
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.custom_minimum_size = Vector2(78, 46)
		button.add_theme_font_size_override("font_size", 8)
		button.pressed.connect(_choose.bind(i))
		$HUD/Rewards/Choices.add_child(button)
	_start_wave()

func _start_wave() -> void:
	battle = BATTLE.instantiate()
	battle.endless_wave = wave
	battle.carried_health = health
	battle.power_bonus = power
	battle.guard_bonus = guard
	var slots: Array = battle.get_node("EnemyHandler").get_children()
	slots.shuffle()
	var count := randi_range(2 if wave >= 4 else 1, 2 if wave == 1 else 3)
	for i in range(count, slots.size()):
		slots[i].free()
	battle.wave_won.connect(_offer_rewards)
	$HUD/Wave.text = "Wave %d" % wave
	add_child(battle)

func _offer_rewards() -> void:
	if choosing:
		return
	choosing = true
	get_tree().paused = true
	$HUD/Rewards/Title.text = "Wave %d cleared! Choose one" % wave
	$HUD/Rewards.show()
	$HUD/Rewards/Choices.get_child(0).grab_focus()

func _choose(index: int) -> void:
	if not choosing:
		return
	choosing = false
	health = battle.player.stats.health
	match index:
		0: power += 2
		1: guard += 2
		2: health = mini(health + 12, battle.char_stats.max_health)
	battle.battle_over_requested = true
	battle.free()
	$HUD/Rewards.hide()
	wave += 1
	_start_wave()

