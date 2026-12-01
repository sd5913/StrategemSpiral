class_name DemonKingParryQTE
extends UltimateCardQTE

signal parry_failed

const CASTING_TEXT := "CASTING..."
const PARRY_TEXT := "PARRY"

@onready var casting_panel: PanelContainer = %CastingPanel
@onready var casting_label: Label = %CastingLabel
@onready var casting_meter: ProgressBar = %CastingMeter

var telegraph_active := false
var telegraph_duration := 0.0

func _ready() -> void:
	super._ready()
	casting_panel.hide()
	Events.battle_over_screen_requested.connect(_on_battle_over_casting)

func show_telegraph(duration: float) -> void:
	active = false
	telegraph_active = true
	elapsed = 0.0
	telegraph_duration = maxf(duration, 0.01)
	casting_label.text = CASTING_TEXT
	prompt_label.text = CASTING_TEXT
	keys.hide()
	meter.value = 0.0
	panel.hide()
	casting_meter.value = 0.0
	casting_panel.show()

func start(new_sequence: Array[String], success: Callable, failure: Callable) -> void:
	if active:
		return
	telegraph_active = false
	casting_panel.hide()
	super.start(new_sequence, success, failure)
	prompt_label.text = PARRY_TEXT

func _process(delta: float) -> void:
	if telegraph_active:
		elapsed += delta
		casting_meter.value = minf(elapsed / telegraph_duration, 1.0) * 100.0
		return
	super._process(delta)

func _resolve(success: bool) -> void:
	if not success:
		parry_failed.emit()
	super._resolve(success)

func _on_wrong_input() -> void:
	_resolve(false)

func _on_battle_over_casting(_text: String, _type: BattleOverPanel.Type) -> void:
	telegraph_active = false
	casting_panel.hide()
