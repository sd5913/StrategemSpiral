class_name BattleUI
extends CanvasLayer

@export var char_stats: CharacterStats : set = _set_char_stats

@onready var hand: Hand = $hand as Hand
@onready var mana_ui: ManaUI = $ManaUI as ManaUI
@onready var end_turn_button: Button = %EndTurnButton
var boss_cards_locked := false

func _ready() -> void:
	Events.player_hand_drawn.connect(_on_player_hand_drawn)
	end_turn_button.pressed.connect(_on_end_turn_button_pressed)

func _set_char_stats(value: CharacterStats) -> void:
	char_stats = value
	mana_ui.char_stats = char_stats
	hand.char_stats = char_stats

func _on_player_hand_drawn() -> void:
	if boss_cards_locked:
		hand.disable_hand()
		hand.hide()
		end_turn_button.disabled = true
		end_turn_button.hide()
	else:
		hand.show()
		end_turn_button.show()
		hand.enable_hand()
		end_turn_button.disabled = false

func set_boss_cards_locked(locked: bool) -> void:
	boss_cards_locked = locked
	if locked:
		hand.disable_hand()
		hand.hide()
		end_turn_button.disabled = true
		end_turn_button.hide()
	else:
		hand.show()
		end_turn_button.show()
		hand.enable_hand()
		end_turn_button.disabled = false
	
func _on_end_turn_button_pressed() -> void:
	end_turn_button.disabled = true
	Events.player_turn_ended.emit()
