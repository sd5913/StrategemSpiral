extends Card

const BASE_DAMAGE := 6

func get_tooltip_text(char_stats: CharacterStats) -> String:
	var current_damage := (BASE_DAMAGE + char_stats.attack_bonus) * char_stats.damage_multiplier
	return tooltip_text.replace("{damage}", str(current_damage))

func apply_effects(targets: Array[Node]) -> void:
	var damage_effect := DamageEffect.new()
	damage_effect.amount = BASE_DAMAGE
	damage_effect.sound = sound
	damage_effect.execute(targets)
