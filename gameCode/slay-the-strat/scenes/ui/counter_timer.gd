class_name CounterTimer
extends CanvasLayer

signal finished

@onready var counter_panel: PanelContainer = $CounterPanel
@onready var counter_meter: ProgressBar = %CounterMeter

var active := false
var duration := 0.0
var elapsed := 0.0

func _ready() -> void:
	counter_panel.hide()
	Events.battle_over_screen_requested.connect(_on_battle_over)

func start(window_duration: float) -> void:
	active = true
	elapsed = 0.0
	duration = maxf(window_duration, 0.01)
	counter_meter.value = 100.0
	counter_panel.show()

func stop() -> void:
	active = false
	counter_panel.hide()

func _process(delta: float) -> void:
	if not active:
		return
	elapsed += delta
	counter_meter.value = maxf(1.0 - elapsed / duration, 0.0) * 100.0
	if elapsed >= duration:
		stop()
		finished.emit()

func _on_battle_over(_text: String, _type: BattleOverPanel.Type) -> void:
	stop()
