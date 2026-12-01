class_name Enemy
extends Area2D

const ARROW_OFFSET := 5
const WHITE_SPRITE_MATERIAL := preload("res://art/white_sprite_material.tres")

@export var stats: EnemyStats : set = set_enemy_stats
@export var stunned_art: Texture2D
@export var appearance_scale := Vector2.ONE
@export var target_area_scale := Vector2.ONE

@onready var sprite_2d: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var arrow: Sprite2D = $Arrow
@onready var stats_ui: StatsUI = $StatsUI as StatsUI
@onready var intent_ui: IntentUI = $IntentUI as IntentUI

var enemy_action_picker: EnemyActionPicker
var current_action: EnemyAction : set = set_current_action
var is_protecting_allies := false
var is_stunned := false
var stagger_tween: Tween
var stagger_stars: Node2D

func set_current_action(value: EnemyAction) -> void:
	current_action = value
	if current_action:
		intent_ui.update_intent(current_action.intent)

func set_enemy_stats(value: EnemyStats) -> void:
	if not value:
		return
	stats = value.create_instance()
	
	if not stats.stats_changed.is_connected(update_stats):
		stats.stats_changed.connect(update_stats)
		stats.stats_changed.connect(update_action)
		
	update_enemy()
	
func setup_ai() -> void:
	if enemy_action_picker:
		enemy_action_picker.queue_free()
		
	var new_action_picker: EnemyActionPicker = stats.ai.instantiate()
	add_child(new_action_picker)
	enemy_action_picker = new_action_picker
	enemy_action_picker.enemy = self
	

func update_stats() -> void:
	stats_ui.update_stats(stats)
	
func update_action() -> void:
	if not enemy_action_picker:
		return
		
	if not current_action:
		current_action = enemy_action_picker.get_action()
		return
		
	var new_conditional_action := enemy_action_picker.get_first_conditional_action()
	if new_conditional_action and current_action != new_conditional_action:
		current_action = new_conditional_action

func update_enemy() -> void:
	if not stats is Stats:
		return
	if not is_inside_tree():
		await ready
	
	sprite_2d.texture = stats.art
	sprite_2d.scale = appearance_scale
	if collision_shape.shape is RectangleShape2D and stats.art:
		collision_shape.shape = collision_shape.shape.duplicate()
		(collision_shape.shape as RectangleShape2D).size = stats.art.get_size() * appearance_scale * target_area_scale
	arrow.position = Vector2.RIGHT * (sprite_2d.get_rect().size.x / 2 + ARROW_OFFSET)
	if stunned_art:
		var half_size: Vector2 = stats.art.get_size() * appearance_scale * 0.5
		stats_ui.position.y = roundf(half_size.y) + 1
		intent_ui.position.y = -roundf(half_size.y) - 16
		arrow.position.x = half_size.x + ARROW_OFFSET
	setup_ai()
	update_stats()
	
func take_damage(damage: int) -> void:
	if stats.health <= 0:
		return

	if not is_protecting_allies and get_parent():
		for child in get_parent().get_children():
			var ally := child as Enemy
			if ally and ally != self and ally.is_protecting_allies and ally.stats.health > 0:
				ally.take_damage(damage)
				return
		
	sprite_2d.material = WHITE_SPRITE_MATERIAL
	
	var tween := create_tween()
	tween.tween_callback(Shaker.shake.bind(self, 16, 0.15))
	tween.tween_callback(stats.take_damage.bind(damage))
	tween.tween_interval(0.18)
	
	tween.finished.connect(
		func():
			sprite_2d.material = null
			if stats.health <= 0:
				defeat()
	)

func defeat() -> void:
	queue_free()

func play_boss_stagger() -> void:
	if not stunned_art:
		return
	intent_ui.hide()
	sprite_2d.texture = stunned_art
	sprite_2d.scale = appearance_scale
	var grounded_y := roundf((stats.art.get_height() - stunned_art.get_height()) * appearance_scale.y / 2.0)
	sprite_2d.position = Vector2(0, grounded_y - 4)
	stagger_tween = create_tween()
	stagger_tween.tween_property(sprite_2d, "position:y", grounded_y, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_set_pose_target(stunned_art, Vector2(0, grounded_y))
	_spawn_stun_stars()
	stagger_stars.position = Vector2(0, grounded_y - stunned_art.get_height() * appearance_scale.y / 2.0 - 5)

func _set_pose_target(texture: Texture2D, center: Vector2) -> void:
	var bounds := texture.get_size() * appearance_scale
	(collision_shape.shape as RectangleShape2D).size = bounds * target_area_scale
	collision_shape.position = center
	arrow.position = center + Vector2(bounds.x / 2.0 + ARROW_OFFSET, 0)

func clear_boss_stagger() -> void:
	if not stunned_art:
		return
	if stagger_tween:
		stagger_tween.kill()
	if is_instance_valid(stagger_stars):
		stagger_stars.queue_free()
	stagger_stars = null
	sprite_2d.texture = stats.art
	sprite_2d.position = Vector2.ZERO
	sprite_2d.scale = appearance_scale
	_set_pose_target(stats.art, Vector2.ZERO)
	if current_action:
		intent_ui.update_intent(current_action.intent)

func _spawn_stun_stars() -> void:
	stagger_stars = Node2D.new()
	stagger_stars.name = "StunStars"
	stagger_stars.z_index = 5
	add_child(stagger_stars)
	for index in range(3):
		var star := Polygon2D.new()
		star.polygon = _star_points(3.0 if index == 1 else 2.0)
		star.color = Color(1.0, 0.88, 0.56)
		star.position = Vector2((index - 1) * 9, abs(index - 1) * 2)
		stagger_stars.add_child(star)
		var star_tween := star.create_tween().set_loops()
		star_tween.tween_property(star, "rotation", TAU, 0.9 + index * 0.15)
		star_tween.parallel().tween_property(star, "position:y", star.position.y - 3.0, 0.35).set_trans(Tween.TRANS_SINE)
		star_tween.tween_property(star, "position:y", star.position.y, 0.35).set_trans(Tween.TRANS_SINE)

func _star_points(radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point_index in range(8):
		var angle := -PI / 2.0 + point_index * PI / 4.0
		var point_radius := radius if point_index % 2 == 0 else radius * 0.42
		points.append(Vector2(cos(angle), sin(angle)) * point_radius)
	return points

func do_turn() -> void:
	stats.block = 0
	
	if not current_action:
		return
	current_action.perform_action()

func _on_area_entered(_area: Area2D) -> void:
	arrow.show()

func _on_area_exited(_area: Area2D) -> void:
	arrow.hide()
