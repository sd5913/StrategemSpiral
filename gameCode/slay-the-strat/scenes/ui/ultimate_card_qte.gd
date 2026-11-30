extends CanvasLayer

const DURATION := 3.0
const CHARGE_TEXT := "CASTING..."
const SEQUENCE_TEXT := "PARRY"

@onready var panel: PanelContainer = $Panel
@onready var prompt_label: Label = %PromptLabel
@onready var keys: HBoxContainer = %Keys
@onready var meter: ProgressBar = %Meter

var active := false
var telegraph_active := false
var elapsed := 0.0
var telegraph_duration := 0.0
var sequence: Array[String] = []
var progress := 0
var keycaps: Array[PanelContainer] = []
var keycap_styles: Array[StyleBoxFlat] = []
var success_callback: Callable
var failure_callback: Callable

func _ready() -> void:
	panel.hide()
	Events.ultimate_card_qte_started.connect(start)
	Events.battle_over_screen_requested.connect(_on_battle_over)

func start(new_sequence: Array[String], success: Callable, failure: Callable) -> void:
	if active:
		return
	var is_parry := telegraph_active
	telegraph_active = false
	sequence = new_sequence
	progress = 0
	elapsed = 0.0
	success_callback = success
	failure_callback = failure
	active = true
	prompt_label.text = SEQUENCE_TEXT if is_parry else "COMBO"
	keys.show()
	meter.value = 0.0
	_build_key_prompt()
	panel.show()
	panel.reset_size()
	panel.offset_left = -roundf(panel.size.x / 2)
	panel.offset_right = panel.offset_left + panel.get_combined_minimum_size().x

func show_telegraph(duration: float) -> void:
	active = false
	telegraph_active = true
	elapsed = 0.0
	telegraph_duration = maxf(duration, 0.01)
	prompt_label.text = CHARGE_TEXT
	keys.hide()
	meter.value = 0.0
	panel.show()
	panel.reset_size()
	panel.offset_left = -roundf(panel.size.x / 2)
	panel.offset_right = panel.offset_left + panel.get_combined_minimum_size().x

func _build_key_prompt() -> void:
	for child in keys.get_children():
		keys.remove_child(child)
		child.queue_free()
	keycaps.clear()
	keycap_styles.clear()
	for direction in sequence:
		var keycap := PanelContainer.new()
		keycap.custom_minimum_size = Vector2(12, 12)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.1, 0.09, 0.22)
		style.border_width_left = 1
		style.border_width_top = 1
		style.border_width_right = 1
		style.border_width_bottom = 1
		style.border_color = Color(0.42, 0.34, 0.72)
		style.corner_radius_top_left = 2
		style.corner_radius_top_right = 2
		style.corner_radius_bottom_right = 2
		style.corner_radius_bottom_left = 2
		keycap.add_theme_stylebox_override("panel", style)

		var key_label := Label.new()
		key_label.add_theme_font_override("font", ThemeDB.fallback_font)
		key_label.text = _direction_arrow(direction)
		key_label.custom_minimum_size = Vector2(10, 10)
		key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		key_label.add_theme_color_override("font_color", Color(0.96, 0.93, 1.0))
		key_label.add_theme_font_size_override("font_size", 10)
		keycap.add_child(key_label)
		keys.add_child(keycap)
		keycaps.append(keycap)
		keycap_styles.append(style)
	_update_keycaps()

func _direction_arrow(direction: String) -> String:
	match direction:
		"up":
			return "↑"
		"down":
			return "↓"
		"left":
			return "←"
		"right":
			return "→"
		_:
			return "?"

func _update_keycaps() -> void:
	for index in range(keycap_styles.size()):
		var style := keycap_styles[index]
		if index < progress:
			style.bg_color = Color(0.08, 0.32, 0.3)
			style.border_color = Color(0.35, 0.9, 0.76)
		elif index == progress:
			style.bg_color = Color(0.24, 0.18, 0.44)
			style.border_color = Color(0.72, 0.6, 1.0)
		else:
			style.bg_color = Color(0.1, 0.09, 0.22)
			style.border_color = Color(0.42, 0.34, 0.72)
		keycaps[index].add_theme_stylebox_override("panel", style)

func _process(delta: float) -> void:
	if telegraph_active:
		elapsed += delta
		meter.value = minf(elapsed / telegraph_duration, 1.0) * 100.0
		return
	if not active:
		return
	elapsed += delta
	meter.value = elapsed / DURATION * 100.0
	if elapsed >= DURATION:
		_resolve(false)

func _unhandled_input(event: InputEvent) -> void:
	if not active or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key_event := event as InputEventKey
	var direction := ""
	match key_event.keycode:
		KEY_W, KEY_UP:
			direction = "up"
		KEY_S, KEY_DOWN:
			direction = "down"
		KEY_A, KEY_LEFT:
			direction = "left"
		KEY_D, KEY_RIGHT:
			direction = "right"
		_:
			return
	get_viewport().set_input_as_handled()
	if direction == sequence[progress]:
		progress += 1
		_update_keycaps()
		if progress >= sequence.size():
			_resolve(true)
	else:
		_resolve(false)

func _resolve(success: bool) -> void:
	if not active:
		return
	active = false
	panel.hide()
	var callback := success_callback if success else failure_callback
	success_callback = Callable()
	failure_callback = Callable()
	if callback.is_valid():
		callback.call()

func _on_battle_over(_text: String, _type: BattleOverPanel.Type) -> void:
	active = false
	panel.hide()
	success_callback = Callable()
	failure_callback = Callable()
