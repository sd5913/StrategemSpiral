extends Node2D

const REGULAR_SCENE_PATH := "res://scenes/battle/battle.tscn"
const BOSS_SCENE_PATH := "res://scenes/battle/demon_king_battle.tscn"
const ENDLESS_SCENE_PATH := "res://scenes/battle/endless.tscn"
const TITLE_BASE_Y := 18.0
const TITLE_FLOAT_AMPLITUDE := 1.5
const TITLE_FLOAT_SPEED := 2.0
const TRANSITION_DURATION := 0.7

@onready var title_label: Label = $Title
@onready var endless_hint: Label = $EndlessHint
@onready var mode_menu: Node2D = $ModeMenu
@onready var background: Sprite2D = $Background
var float_time := 0.0
var menu_open := false
var is_transitioning := false


func _ready() -> void:
	$ModeMenu/ModeButtons/Regular.pressed.connect(_start_mode.bind(REGULAR_SCENE_PATH))
	$ModeMenu/ModeButtons/Boss.pressed.connect(_start_mode.bind(BOSS_SCENE_PATH))
	$ModeMenu/ModeButtons/Endless.pressed.connect(_start_mode.bind(ENDLESS_SCENE_PATH))


func _process(delta: float) -> void:
	if is_transitioning:
		return

	float_time += delta
	title_label.position.y = TITLE_BASE_Y + roundf(
		sin(float_time * TITLE_FLOAT_SPEED) * TITLE_FLOAT_AMPLITUDE
	)


func _unhandled_input(event: InputEvent) -> void:
	if is_transitioning:
		return

	if menu_open:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			menu_open = false
			mode_menu.hide()
			endless_hint.show()
			get_viewport().set_input_as_handled()
		return

	if _is_start_input(event):
		menu_open = true
		mode_menu.show()
		endless_hint.hide()
		get_viewport().set_input_as_handled()


func _is_start_input(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo
	if event is InputEventMouseButton or event is InputEventJoypadButton:
		return event.pressed
	return false


func _start_mode(scene_path: String) -> void:
	if is_transitioning:
		return

	is_transitioning = true
	mode_menu.hide()
	endless_hint.hide()
	title_label.hide()

	var viewport_size := get_viewport_rect().size
	var texture_size := background.texture.get_size()
	var half_texture_width := texture_size.x / 2.0
	var door_scale := Vector2(
		viewport_size.x / texture_size.x,
		viewport_size.y / texture_size.y
	)
	var transition_layer := CanvasLayer.new()
	transition_layer.layer = 100
	get_tree().root.add_child(transition_layer)

	var left_door := _create_door(
		Rect2(0.0, 0.0, half_texture_width, texture_size.y),
		Vector2(viewport_size.x * 0.25, viewport_size.y * 0.5),
		door_scale
	)
	var right_door := _create_door(
		Rect2(half_texture_width, 0.0, half_texture_width, texture_size.y),
		Vector2(viewport_size.x * 0.75, viewport_size.y * 0.5),
		door_scale
	)
	transition_layer.add_child(left_door)
	transition_layer.add_child(right_door)

	var tween := transition_layer.create_tween().set_parallel(true)
	var left_tweener := tween.tween_property(
		left_door, "position:x", -viewport_size.x * 0.25, TRANSITION_DURATION
	)
	left_tweener.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	var right_tweener := tween.tween_property(
		right_door, "position:x", viewport_size.x * 1.25, TRANSITION_DURATION
	)
	right_tweener.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.finished.connect(transition_layer.queue_free)

	var error := get_tree().change_scene_to_file(scene_path)
	if error != OK:
		tween.kill()
		transition_layer.queue_free()
		is_transitioning = false
		title_label.show()
		mode_menu.show()
		push_error("Failed to load selected game mode: %s" % scene_path)


func _create_door(region: Rect2, door_position: Vector2, door_scale: Vector2) -> Sprite2D:
	var atlas := AtlasTexture.new()
	atlas.atlas = background.texture
	atlas.region = region

	var door := Sprite2D.new()
	door.texture = atlas
	door.position = door_position
	door.scale = door_scale
	return door
