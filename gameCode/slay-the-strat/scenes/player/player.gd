class_name Player
extends Node2D

const WHITE_SPRITE_MATERIAL := preload("res://art/white_sprite_material.tres")

@export var stats: CharacterStats : set = set_character_stats

@onready var sprite_2d: Sprite2D = $Sprite2D
@onready var stats_ui: StatsUI = $StatsUI as StatsUI

var shiver_tween: Tween
var shiver_origin := Vector2.ZERO
var damage_tween: Tween
var is_defeated := false

const ATTACK_STOP_GAP := 20.0
const ATTACK_LUNGE_SPEED := 560.0
const ATTACK_LUNGE_MIN_TIME := 0.10
const ATTACK_LUNGE_MAX_TIME := 0.22
const ATTACK_HIT_PAUSE := 0.045
const HIT_RECOIL_DISTANCE := 18.0
const HIT_RECOIL_TIME := 0.10
const HIT_RECOVER_TIME := 0.16

func _ready() -> void:
	shiver_origin = position
	Events.battle_over_screen_requested.connect(stop_shiver)

func start_shiver() -> void:
	stop_shiver()
	shiver_origin = position
	shiver_tween = Shaker.shake_loop(self, 3.0)

func stop_shiver(_text := "", _type = null) -> void:
	if shiver_tween and shiver_tween.is_running():
		shiver_tween.kill()
		position = shiver_origin
	shiver_tween = null

func set_character_stats(value: CharacterStats) -> void:
	stats = value
	
	if not stats.stats_changed.is_connected(update_stats):
		stats.stats_changed.connect(update_stats)
		
	update_player()
	
func update_player() -> void:
	if not stats is CharacterStats:
		return
	if not is_inside_tree():
		await ready
	
	sprite_2d.texture = stats.art
	update_stats()
	
func update_stats() -> void:
	stats_ui.update_stats(stats)

func play_attack(targets: Array[Node], on_hit: Callable) -> void:
	var target: Node2D
	var nearest_distance := INF
	for candidate in targets:
		if not candidate is Node2D or not candidate.is_in_group("enemies"):
			continue
		var enemy := candidate as Node2D
		var distance := global_position.distance_squared_to(enemy.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			target = enemy
	if not target:
		if on_hit.is_valid():
			on_hit.call()
		return

	var start_position := sprite_2d.position
	var target_in_player_space := to_local(target.global_position)
	var to_target := target_in_player_space - start_position
	var distance_to_target := to_target.length()
	if distance_to_target <= ATTACK_STOP_GAP:
		if on_hit.is_valid():
			on_hit.call()
		return

	var direction := to_target / distance_to_target
	var travel_distance := distance_to_target - ATTACK_STOP_GAP
	var hit_position := target_in_player_space - direction * ATTACK_STOP_GAP
	var travel_time := clampf(
		travel_distance / ATTACK_LUNGE_SPEED,
		ATTACK_LUNGE_MIN_TIME,
		ATTACK_LUNGE_MAX_TIME
	)

	var approach_tween := create_tween()
	approach_tween.tween_method(_set_attack_sprite_position, start_position, hit_position, travel_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await approach_tween.finished

	var sprite_scale := sprite_2d.scale
	sprite_2d.scale = sprite_scale * Vector2(1.15, 0.85)
	var impact_tween := create_tween()
	impact_tween.tween_property(sprite_2d, "scale", sprite_scale, 0.07).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if on_hit.is_valid():
		on_hit.call()
	await get_tree().create_timer(ATTACK_HIT_PAUSE).timeout

	var return_tween := create_tween()
	return_tween.tween_method(_set_attack_sprite_position, hit_position, start_position, travel_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await return_tween.finished

func _set_attack_sprite_position(value: Vector2) -> void:
	sprite_2d.position = value.round()
	
# Swing the blade cut from the knight's original 32px sprite around its grip.
func parry_fireball(projectile: Sprite2D, motion: Tween) -> void:
	var grip := Vector2(7, 4)
	var tip := Vector2(5, -15)
	var strike_angle := deg_to_rad(62.0)
	var home := sprite_2d.position
	var strike := home + Vector2(4, -1)
	var contact := to_global(strike + grip + tip.rotated(strike_angle))
	var sword := Sprite2D.new()
	sword.name = "ParrySword"
	sword.texture = sprite_2d.texture
	sword.region_enabled = true
	sword.region_rect = Rect2(22, 0, 10, 23)
	sword.centered = false
	sword.offset = Vector2(-1, -20)
	sword.position = grip
	sprite_2d.add_child(sword)
	sprite_2d.region_enabled = true
	sprite_2d.region_rect = Rect2(0, 0, 22, 32)
	sprite_2d.offset = Vector2(-5, 0)
	motion.tween_property(sword, "rotation", deg_to_rad(-27), 0.10)
	motion.parallel().tween_property(sprite_2d, "position", home + Vector2(-2, 0), 0.10)
	motion.parallel().tween_property(projectile, "global_position", contact + Vector2(7, -3), 0.10)
	motion.tween_property(sword, "rotation", strike_angle, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	motion.parallel().tween_property(sprite_2d, "position", strike, 0.09)
	motion.parallel().tween_property(projectile, "global_position", contact, 0.09)
	motion.tween_callback(func():
		SfxPlayer.play(preload("res://art/slash.ogg"))
		projectile.modulate = Color(1.0, 0.94, 0.65)
		var recover := create_tween()
		recover.tween_interval(0.11)
		recover.tween_property(sword, "rotation", 0.0, 0.17)
		recover.parallel().tween_property(sprite_2d, "position", home, 0.17)
		recover.tween_callback(func():
			sprite_2d.region_enabled = false
			sprite_2d.offset = Vector2.ZERO
			sword.queue_free()
		)
	)

func take_damage(damage: int) -> void:
	if stats.health <= 0 or is_defeated:
		return
	if damage_tween and damage_tween.is_running():
		damage_tween.kill()

	# Move only the character sprite so the health UI remains anchored.
	var home_position := sprite_2d.position
	var home_rotation := sprite_2d.rotation
	var recoil_direction := _get_recoil_direction()
	var hit_position := home_position + Vector2(recoil_direction * HIT_RECOIL_DISTANCE, -3.0)
	stats.take_damage(damage)
	Shaker.shake(self, 5, 0.10)
	sprite_2d.material = WHITE_SPRITE_MATERIAL

	damage_tween = create_tween()
	damage_tween.tween_property(sprite_2d, "position", hit_position, HIT_RECOIL_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	damage_tween.parallel().tween_property(sprite_2d, "rotation", deg_to_rad(8.0 * -recoil_direction), HIT_RECOIL_TIME)
	damage_tween.tween_interval(0.035)
	if stats.health <= 0:
		is_defeated = true
		damage_tween.tween_property(sprite_2d, "position", hit_position + Vector2(recoil_direction * 8.0, 8.0), 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		damage_tween.parallel().tween_property(sprite_2d, "rotation", deg_to_rad(82.0 * -recoil_direction), 0.20)
		damage_tween.parallel().tween_property(sprite_2d, "modulate:a", 0.0, 0.35)
		damage_tween.tween_callback(func(): Events.player_died.emit())
	else:
		damage_tween.tween_property(sprite_2d, "position", home_position, HIT_RECOVER_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		damage_tween.parallel().tween_property(sprite_2d, "rotation", home_rotation, HIT_RECOVER_TIME)
		damage_tween.tween_callback(func(): sprite_2d.material = null)

func _get_recoil_direction() -> float:
	var nearest_enemy: Node2D
	var nearest_distance := INF
	for candidate in get_tree().get_nodes_in_group("enemies"):
		if not candidate is Node2D:
			continue
		var enemy := candidate as Node2D
		var distance := global_position.distance_squared_to(enemy.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_enemy = enemy
	if nearest_enemy:
		var direction := signf(global_position.x - nearest_enemy.global_position.x)
		if direction != 0.0:
			return direction
	return -1.0
