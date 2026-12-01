extends Enemy

signal defeat_started
var dying := false

func do_turn() -> void:
	if not dying and stats.health > 0:
		super.do_turn()

func defeat() -> void:
	if dying:
		return
	dying = true
	defeat_started.emit()
	intent_ui.hide()
	stats_ui.hide()
	arrow.hide()
	if stagger_tween:
		stagger_tween.kill()
	if is_instance_valid(stagger_stars):
		stagger_stars.queue_free()
	collision_shape.set_deferred("disabled", true)
	var origin := sprite_2d.position
	var death := create_tween()
	for step in range(10):
		var offset_x := (2 + floori(step / 3.0)) * (1 if step % 2 == 0 else -1)
		death.tween_property(sprite_2d, "position:x", origin.x + offset_x, 0.045)
	death.tween_callback(_explode.bind(origin))
	death.tween_interval(0.48)
	death.tween_callback(queue_free)

func _explode(center: Vector2) -> void:
	sprite_2d.hide()
	SfxPlayer.play(preload("res://art/bang.mp3"))
	for index in range(9):
		var flare := Sprite2D.new()
		flare.texture = preload("res://art/boom.png")
		flare.z_index = 5
		flare.position = center
		flare.scale = Vector2.ONE * (0.85 if index == 0 else 0.23)
		flare.modulate = Color(1.0, 0.81, 0.42)
		add_child(flare)
		var burst := flare.create_tween()
		var direction := Vector2.RIGHT.rotated(TAU * (index - 1) / 8.0)
		var distance := 0.0 if index == 0 else 17.0 + (index % 3) * 6.0
		burst.tween_property(flare, "position", center + direction * distance, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		burst.parallel().tween_property(flare, "scale", flare.scale * 1.7, 0.14)
		burst.parallel().tween_property(flare, "modulate", Color(0.95, 0.24, 0.08, 0), 0.27).set_delay(0.12)
