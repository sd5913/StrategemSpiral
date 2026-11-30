extends EnemyAction

const FIREBALL_TEXTURE := preload("res://art/boom.png")
const PARRY_DIRECTIONS: Array[String] = ["up", "left", "down", "right"]
const SPELL_WINDUP_SECONDS := 1.8
const FIREBALL_TRAVEL_SECONDS := 2.5

const RETURN_SECONDS := 0.48

@export var damage := 10
var casting := false
var last_pattern: Array[String] = []

func _next_pattern() -> Array[String]:
	var pattern := PARRY_DIRECTIONS.duplicate()
	pattern.shuffle()
	if pattern == last_pattern:
		pattern.push_back(pattern.pop_front())
	last_pattern = pattern
	return pattern

func perform_action() -> void:
	if casting:
		return
	if not enemy or not target:
		Events.enemy_action_completed.emit(enemy)
		return

	casting = true
	var projectile := Sprite2D.new()
	projectile.name = "BossFireball"
	projectile.z_index = 4
	projectile.texture = FIREBALL_TEXTURE
	projectile.modulate = Color(0.75, 0.35, 1.0, 0.35)
	projectile.scale = Vector2(0.18, 0.18)
	projectile.global_position = enemy.global_position + Vector2(-10, -18)
	get_tree().current_scene.add_child(projectile)
	var sigil := _create_charge_sigil(enemy.global_position + Vector2(0, -25))

	var battle_scene := enemy.get_parent().get_parent()
	var qte := battle_scene.get_node_or_null("UltimateCardQTE")
	if qte and qte.has_method("show_telegraph"):
		qte.show_telegraph(SPELL_WINDUP_SECONDS)
	var sprite_rest_position := enemy.sprite_2d.position
	var windup := enemy.create_tween()
	windup.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	windup.tween_property(enemy.sprite_2d, "position", sprite_rest_position + Vector2(3, -4), 0.32)
	windup.parallel().tween_property(enemy.sprite_2d, "modulate", Color(0.82, 0.58, 1.0), 0.32)
	windup.tween_property(projectile, "scale", Vector2(0.52, 0.52), SPELL_WINDUP_SECONDS - 0.66)
	windup.parallel().tween_property(projectile, "modulate", Color(1.0, 0.42, 0.16, 1.0), SPELL_WINDUP_SECONDS - 0.66)
	windup.parallel().tween_property(projectile, "global_position", enemy.global_position + Vector2(-10, -31), SPELL_WINDUP_SECONDS - 0.66)
	windup.parallel().tween_property(sigil, "rotation", TAU * 1.5, SPELL_WINDUP_SECONDS - 0.66)
	windup.tween_property(enemy.sprite_2d, "position", sprite_rest_position + Vector2(1, -9), 0.18)
	windup.parallel().tween_property(projectile, "scale", Vector2(0.62, 0.62), 0.18)
	windup.tween_property(enemy.sprite_2d, "position", sprite_rest_position + Vector2(0, -3), 0.16)
	windup.parallel().tween_property(projectile, "scale", Vector2(0.72, 0.72), 0.16)
	windup.tween_callback(_release_spell.bind(projectile, sigil, qte, battle_scene, sprite_rest_position))

func _create_charge_sigil(world_position: Vector2) -> Line2D:
	var sigil := Line2D.new()
	sigil.name = "BossSpellChargeSigil"
	sigil.width = 1.5
	sigil.default_color = Color(0.78, 0.43, 1.0, 0.9)
	sigil.closed = true
	sigil.z_index = 3
	for point_index in range(17):
		var angle := TAU * float(point_index) / 16.0
		sigil.add_point(Vector2(cos(angle), sin(angle)) * 10.0)
	sigil.global_position = world_position
	get_tree().current_scene.add_child(sigil)
	return sigil

func _release_spell(
	projectile: Sprite2D,
	sigil: Line2D,
	qte: Node,
	battle_scene: Node,
	sprite_rest_position: Vector2
) -> void:
	if not is_instance_valid(enemy) or not is_instance_valid(target) or not is_instance_valid(projectile):
		if is_instance_valid(projectile):
			projectile.queue_free()
		if is_instance_valid(sigil):
			sigil.queue_free()
		return

	var release_tween := enemy.create_tween()
	release_tween.tween_property(enemy.sprite_2d, "position", sprite_rest_position, 0.12)
	release_tween.parallel().tween_property(enemy.sprite_2d, "modulate", Color(1.0, 0.72, 0.38), 0.12)
	release_tween.tween_property(enemy.sprite_2d, "modulate", Color.WHITE, 0.16)
	var projectile_tween := projectile.create_tween()
	projectile_tween.tween_property(projectile, "global_position", target.global_position + Vector2(0, -6), FIREBALL_TRAVEL_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var sigil_tween := sigil.create_tween()
	sigil_tween.tween_property(sigil, "scale", Vector2(2.0, 2.0), 0.28)
	sigil_tween.parallel().tween_property(sigil, "modulate:a", 0.0, 0.28)
	sigil_tween.tween_callback(sigil.queue_free)
	var pattern := _next_pattern()
	if qte and qte.has_method("start"):
		qte.start(
			pattern,
			Callable(self, "_on_defense_success").bind(projectile, projectile_tween),
			Callable(self, "_on_defense_failure").bind(projectile)
		)
	else:
		push_error("Demon King battle is missing its UltimateCardQTE node.")
		Events.ultimate_card_qte_started.emit(
			pattern,
			Callable(self, "_on_defense_success").bind(projectile, projectile_tween),
			Callable(self, "_on_defense_failure").bind(projectile)
		)

func _on_defense_success(projectile: Sprite2D, incoming: Tween) -> void:
	incoming.kill()
	var chest := enemy.global_position + Vector2(-3, -4)
	var rebound := projectile.create_tween()
	(target as Player).parry_fireball(projectile, rebound)
	rebound.tween_property(projectile, "scale", Vector2(0.52, 0.92), 0.11)
	rebound.tween_property(projectile, "global_position", chest, RETURN_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	rebound.parallel().tween_property(projectile, "scale", Vector2(1.15, 0.60), 0.14)
	rebound.tween_callback(_on_reflected_hit.bind(projectile))

func _on_reflected_hit(projectile: Sprite2D) -> void:
	var burst := projectile.create_tween()
	burst.tween_property(projectile, "scale", Vector2.ONE, 0.09)
	burst.parallel().tween_property(projectile, "modulate:a", 0.0, 0.12)
	burst.tween_callback(projectile.queue_free)
	SfxPlayer.play(sound)
	enemy.is_stunned = true
	enemy.play_boss_stagger()
	casting = false
	Events.boss_defense_resolved.emit(true)
	Events.enemy_action_completed.emit(enemy)

func _on_defense_failure(projectile: Sprite2D) -> void:
	if is_instance_valid(projectile):
		projectile.queue_free()
	var impact := Sprite2D.new()
	impact.texture = FIREBALL_TEXTURE
	impact.modulate = Color(1.0, 0.28, 0.08, 0.95)
	impact.scale = Vector2(0.3, 0.3)
	impact.global_position = target.global_position + Vector2(0, -6)
	get_tree().current_scene.add_child(impact)
	var impact_tween := impact.create_tween()
	impact_tween.tween_property(impact, "scale", Vector2.ONE, 0.12)
	impact_tween.parallel().tween_property(impact, "modulate:a", 0.0, 0.2)
	impact_tween.tween_callback(impact.queue_free)
	var damage_effect := DamageEffect.new()
	damage_effect.amount = damage
	damage_effect.sound = sound
	var targets: Array[Node] = [target]
	damage_effect.execute(targets)
	casting = false
	Events.boss_defense_resolved.emit(false)
	Events.enemy_action_completed.emit(enemy)
