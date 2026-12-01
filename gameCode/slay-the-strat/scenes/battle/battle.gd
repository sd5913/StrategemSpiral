extends Node2D

@export var char_stats: CharacterStats
@export var music: AudioStream
@export var ghost_enemy_stats: EnemyStats
@export var gob_enemy_stats: EnemyStats
@export var golem_enemy_stats: EnemyStats
@export var wolf_enemy_stats: EnemyStats
@export var boss_mode := false

@onready var battle_ui: BattleUI = $BattleUI as BattleUI
@onready var player_handler: PlayerHandler = $PlayerHandler as PlayerHandler
@onready var player: Player = $Player as Player
@onready var enemy_handler: EnemyHandler = $EnemyHandler as EnemyHandler
signal wave_won

var endless_wave := 0
var carried_health := -1
var power_bonus := 0
var guard_bonus := 0
var battle_over_requested := false
var battle_over_resolution_in_progress := false
var first_boss_window := true
var boss_defense_succeeded := false
var punish_timer: Timer
var punish_window_active := false
const BOSS_PUNISH_WINDOW_SECONDS := 5.0


func _ready() -> void:
	_shuffle_enemy_types()

	var new_stats: CharacterStats = char_stats.create_instance()
	if endless_wave > 0:
		new_stats.attack_bonus = power_bonus
		new_stats.turn_guard = guard_bonus
		if carried_health >= 0:
			new_stats.health = carried_health
	battle_ui.char_stats = new_stats
	player.stats = new_stats
	
	enemy_handler.child_order_changed.connect(_on_enemies_child_order_changed)
	Events.enemy_turn_ended.connect(_on_enemy_turn_ended)
	
	if boss_mode:
		Events.player_turn_ended.connect(_close_boss_punish_window)
	else:
		Events.player_turn_ended.connect(player_handler.end_turn)
	Events.player_hand_discarded.connect(enemy_handler.start_turn)
	Events.player_died.connect(_on_player_died)
	Events.battle_over_resolution_started.connect(_on_battle_over_resolution_started)
	Events.battle_over_resolution_finished.connect(_on_battle_over_resolution_finished)
	Events.battle_over_screen_requested.connect(_on_battle_over_requested)
	if boss_mode:
		punish_timer = Timer.new()
		punish_timer.one_shot = true
		add_child(punish_timer)
		punish_timer.timeout.connect(Events.player_turn_ended.emit)
		battle_ui.set_boss_cards_locked(true)
		Events.boss_defense_resolved.connect(_on_boss_defense_resolved)
	
	start_battle(new_stats)
	if boss_mode:
		# Enemy stats initialize their AI after the enemy node emits `ready`.
		# Defer the first boss action so its action picker and current action exist.
		call_deferred("_start_boss_encounter")

func _start_boss_encounter() -> void:
	await get_tree().process_frame
	for child in enemy_handler.get_children():
		var enemy := child as Enemy
		if not enemy:
			continue
		if not enemy.enemy_action_picker:
			enemy.setup_ai()
		enemy.enemy_action_picker.target = player
		var opening_spell := enemy.enemy_action_picker.get_node_or_null("DemonKingFireball") as EnemyAction
		if opening_spell:
			opening_spell.enemy = enemy
			opening_spell.target = player
			enemy.current_action = opening_spell
		else:
			push_error("Demon King AI is missing its opening fireball action.")
			enemy.update_action()
		enemy.do_turn()
	
func _shuffle_enemy_types() -> void:
	if boss_mode:
		return
	var shuffled_stats: Array[EnemyStats] = [
		ghost_enemy_stats,
		gob_enemy_stats,
		golem_enemy_stats,
		wolf_enemy_stats,
	]
	shuffled_stats.shuffle()
	shuffled_stats.resize(3)

	var enemy_index := 0
	for child in enemy_handler.get_children():
		var enemy := child as Enemy
		if enemy:
			enemy.stats = shuffled_stats[enemy_index]
			if endless_wave > 1:
				enemy.stats.max_health += 3 * (endless_wave - 1)
				enemy.stats.health = enemy.stats.max_health
			enemy_index += 1

func start_battle(stats: CharacterStats) -> void:
	get_tree().paused = false
	MusicPlayer.play(music, true)
	enemy_handler.reset_enemy_actions()
	player_handler.start_battle(stats)
	
func _on_enemies_child_order_changed() -> void:
	_check_battle_result()
	
func _on_enemy_turn_ended() -> void:
	if boss_mode:
		if boss_defense_succeeded:
			boss_defense_succeeded = false
			if first_boss_window:
				first_boss_window = false
			else:
				player_handler.start_turn()
			_open_boss_punish_window()
			return
		# A failed parry lets the boss repeat the spell rather than granting free attacks.
		enemy_handler.reset_enemy_actions()
		enemy_handler.start_turn()
		return
	player_handler.start_turn()
	enemy_handler.reset_enemy_actions()

func _on_boss_defense_resolved(success: bool) -> void:
	boss_defense_succeeded = success

func _open_boss_punish_window() -> void:
	if punish_window_active or battle_over_requested:
		return
	punish_window_active = true
	battle_ui.set_boss_cards_locked(false)
	punish_timer.start(BOSS_PUNISH_WINDOW_SECONDS)

func _close_boss_punish_window() -> void:
	if not punish_window_active or battle_over_requested:
		return
	punish_timer.stop()
	punish_window_active = false
	for child in enemy_handler.get_children():
		var enemy := child as Enemy
		if enemy:
			enemy.is_stunned = false
			enemy.clear_boss_stagger()
	battle_ui.set_boss_cards_locked(true)
	player_handler.end_turn()
	
func _on_boss_defeat_started() -> void:
	punish_timer.stop()
	punish_window_active = false
	battle_ui.set_boss_cards_locked(true)

func _on_player_died() -> void:
	_check_battle_result()

func _check_battle_result() -> void:
	if not is_inside_tree() or battle_over_requested or battle_over_resolution_in_progress:
		return

	var scene_tree := get_tree()
	if not scene_tree:
		return

	var player_alive := false
	for player_node in scene_tree.get_nodes_in_group("player"):
		var battle_player := player_node as Player
		if battle_player and battle_player.stats.health > 0:
			player_alive = true
			break

	var enemies_alive := false
	for enemy_node in scene_tree.get_nodes_in_group("enemies"):
		var enemy := enemy_node as Enemy
		if enemy and enemy.stats.health > 0:
			enemies_alive = true
			break

	if not player_alive and not enemies_alive:
		Events.battle_over_screen_requested.emit("OBLITERATED", BattleOverPanel.Type.OBLITERATED)
	elif not player_alive:
		Events.battle_over_screen_requested.emit("Dang.", BattleOverPanel.Type.LOSE)
	elif not enemies_alive and endless_wave > 0:
		battle_over_requested = true
		wave_won.emit()
	elif not enemies_alive:
		Events.battle_over_screen_requested.emit("Gottem! :D", BattleOverPanel.Type.WIN)

func _on_battle_over_resolution_started() -> void:
	battle_over_resolution_in_progress = true

func _on_battle_over_resolution_finished() -> void:
	battle_over_resolution_in_progress = false
	_check_battle_result()

func _on_battle_over_requested(_text: String, _type: BattleOverPanel.Type) -> void:
	battle_over_requested = true
