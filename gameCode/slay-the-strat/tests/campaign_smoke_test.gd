extends Node

const TITLE := "res://scenes/ui/start_screen.tscn"
const REGULAR := "res://scenes/battle/battle.tscn"
const BOSS := "res://scenes/battle/demon_king_battle.tscn"
const ENDLESS := "res://scenes/battle/endless.tscn"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_test.call_deferred()

func _test() -> void:
	var tree := get_tree()
	tree.current_scene = null
	for play_endless in [false, true]:
		tree.change_scene_to_file(TITLE)
		await tree.scene_changed
		var title := tree.current_scene
		var buttons := title.get_node("ModeMenu/ModeButtons")
		for mode in ["Boss", "Endless"]:
			var shortcut := buttons.get_node(mode) as Button
			if not shortcut.disabled or shortcut.focus_mode != Control.FOCUS_NONE or not shortcut.pressed.get_connections().is_empty():
				_fail("The %s shortcut must be disabled and disconnected." % mode)
				return
		var enter := InputEventKey.new()
		enter.pressed = true
		enter.keycode = KEY_ENTER
		title._unhandled_input(enter)
		var regular := buttons.get_node("Regular") as Button
		if not regular.has_focus():
			_fail("Opening the title menu should focus Regular.")
			return
		regular.pressed.emit()
		await tree.scene_changed
		if tree.current_scene.scene_file_path != REGULAR:
			_fail("Regular should start the campaign.")
			return
		_clear_encounter()
		await tree.process_frame
		await tree.process_frame
		var result := _result()
		if not result.visible or result.continue_button.text != "Face the Demon King":
			_fail("Regular victory should unlock the boss.")
			return
		result.continue_button.pressed.emit()
		await tree.scene_changed
		if tree.current_scene.scene_file_path != BOSS:
			_fail("The victory button should load the boss encounter.")
			return
		_clear_encounter()
		await tree.process_frame
		await tree.process_frame
		result = _result()
		if not result.visible or result.continue_button.text != "Play Endless" or result.restart_button.text != "Finish Run":
			_fail("Boss victory should offer Endless and Finish Run.")
			return
		if play_endless:
			result.continue_button.pressed.emit()
		else:
			result.restart_button.pressed.emit()
		await tree.scene_changed
		if tree.current_scene.scene_file_path != (ENDLESS if play_endless else TITLE):
			_fail("The boss victory choice loaded the wrong scene.")
			return
	print("PASS: campaign progression and both boss victory choices")
	tree.quit()

func _clear_encounter() -> void:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		enemy.queue_free()

func _result() -> BattleOverPanel:
	return get_tree().current_scene.get_node("BattleOverLayer/BattleOverPanel") as BattleOverPanel

func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(1)
