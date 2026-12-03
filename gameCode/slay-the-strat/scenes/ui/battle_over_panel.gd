class_name BattleOverPanel
extends Panel

enum Type {WIN, LOSE, OBLITERATED}

@onready var label: Label = %Label
@onready var continue_button = %ContinueButton
@onready var restart_button = %RestartButton

const REGULAR := "res://scenes/battle/battle.tscn"
const BOSS := "res://scenes/battle/demon_king_battle.tscn"
const ENDLESS := "res://scenes/battle/endless.tscn"
const TITLE := "res://scenes/ui/start_screen.tscn"
var next_scene := ""
var finish_run := false

func _continue() -> void:
	if next_scene.is_empty() and not OS.has_feature("web"):
		get_tree().quit()
	else:
		get_tree().paused = false
		get_tree().change_scene_to_file(TITLE if next_scene.is_empty() else next_scene)

func _restart() -> void:
	get_tree().paused = false
	if finish_run:
		get_tree().change_scene_to_file(TITLE)
	else:
		get_tree().reload_current_scene()

func _ready() -> void:
	continue_button.pressed.connect(_continue)
	restart_button.pressed.connect(_restart)
	Events.battle_over_screen_requested.connect(show_screen)
	
func show_screen(text: String, type: Type) -> void:
	if _is_obliteration():
		text = "OBLITERATED"
		type = Type.OBLITERATED
	var scene := get_tree().current_scene
	if type == Type.WIN and scene:
		if scene.scene_file_path == REGULAR:
			next_scene = BOSS
			continue_button.text = "Face the Demon King"
		elif scene.scene_file_path == BOSS:
			next_scene = ENDLESS
			finish_run = true
			text = "Demon King\nDefeated!"
			continue_button.text = "Play Endless"
			restart_button.text = "Finish Run"
	label.text = text
	if next_scene.is_empty() and OS.has_feature("web"):
		continue_button.text = "Back to Title"
	label.remove_theme_color_override("font_color")
	if type == Type.OBLITERATED:
		label.add_theme_color_override("font_color", Color(1.0, 0.48, 0.3))
	continue_button.visible = true
	restart_button.visible = true
	show()
	get_tree().paused = true

func _is_obliteration() -> bool:
	var player_alive := false
	for player_node in get_tree().get_nodes_in_group("player"):
		var player := player_node as Player
		if player and player.stats.health > 0:
			player_alive = true
			break

	var enemies_alive := false
	for enemy_node in get_tree().get_nodes_in_group("enemies"):
		var enemy := enemy_node as Enemy
		if enemy and enemy.stats.health > 0:
			enemies_alive = true
			break

	return not player_alive and not enemies_alive
