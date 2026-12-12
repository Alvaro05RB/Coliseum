extends Node
## Keeps track of the run: time survived, score and difficulty.
##
## - Enemies call add_score() when they die. They reach this node through
##   the "run" group: get_tree().call_group("run", "add_score", ...).
## - Spawners ask get_spawn_speed() and get_extra_enemies() to know how much
##   faster to summon and how many more enemies to allow as time passes.
## - The timer stops when the player dies.
## - At "boss_time" it brings in the boss (The Overseer) once.

@export_group("Difficulty")
## Spawning gets this much faster every minute (0.5 = +50% per minute).
@export var spawn_speedup_per_minute: float = 0.5
## Spawning is never more than this many times faster than at the start.
@export var max_spawn_speed: float = 4.0
## Every this many seconds, each spawner can have one more enemy alive.
@export var seconds_per_extra_enemy: float = 45.0
@export var max_extra_enemies: int = 6

@export_group("Boss")
@export var boss_scene: PackedScene = preload("res://Scenes/boss_overseer.tscn")
## Seconds into the run when the boss appears.
@export var boss_time: float = 60.0
## Big warning text in the middle of the screen when the boss comes.
@export var boss_banner: Label

@export_group("UI")
@export var score_label: Label
@export var time_label: Label
## Smaller, lighter line with the high scores ("BEST 4200 · 03:12.5").
@export var best_label: Label

@export_group("High score")
## File where the high scores are saved (user:// is a folder Godot gives
## each game to save its data).
@export var save_path: String = "user://highscore.cfg"

var score: int = 0
var scores: Dictionary = {1: 0, 2: 0}
var personal_best: Dictionary = {}
var time_survived: float = 0.0
var running: bool = true
var player: Node = null

# High scores (loaded from the save file)
var best_score: int = 0
var best_time: float = 0.0
var new_record: bool = false  # true once this run beats a high score

# Boss
var boss_spawned: bool = false
## True while the boss is alive (spawners summon nothing meanwhile).
var boss_active: bool = false


func _ready() -> void:
	add_to_group("run")
	if score_label == null:
		score_label = get_node_or_null("../HUD/ScoreLabel") as Label
	if time_label == null:
		time_label = get_node_or_null("../HUD/TimeLabel") as Label
	if best_label == null:
		best_label = get_node_or_null("../HUD/BestLabel") as Label
	if boss_banner == null:
		boss_banner = get_node_or_null("../HUD/BossBanner") as Label
	load_high_scores()
	update_labels()


func _process(delta: float) -> void:
	if not running:
		return
	if Players.all_dead(get_tree()):
		running = false  # the run is over: stop the timer
		save_high_scores()
		return
	time_survived += delta
	update_labels()

	if not boss_spawned and time_survived >= boss_time:
		spawn_boss()


# ---------------------------------------------------------------------------
# Boss
# ---------------------------------------------------------------------------

## Brings in the boss at the top of the arena, with a warning and its music.
func spawn_boss() -> void:
	boss_spawned = true
	if boss_scene == null:
		return
	boss_active = true

	var boss := boss_scene.instantiate() as Node2D
	var coliseum := get_tree().get_first_node_in_group("coliseum") as Coliseum
	if coliseum != null:
		var area := coliseum.get_inner_rect()
		boss.position = Vector2(area.get_center().x, area.position.y + 100.0)
	get_tree().current_scene.add_child(boss)

	Audio.play("boss_warning")
	Audio.play_boss_music()
	show_boss_banner()


## "THE OVERSEER" flashing in the middle of the screen for a few seconds.
func show_boss_banner() -> void:
	if boss_banner == null:
		return
	boss_banner.visible = true
	boss_banner.modulate.a = 1.0
	var tween := boss_banner.create_tween()
	for i in 3:
		tween.tween_property(boss_banner, "modulate:a", 0.25, 0.3)
		tween.tween_property(boss_banner, "modulate:a", 1.0, 0.3)
	tween.tween_interval(0.6)
	tween.tween_property(boss_banner, "modulate:a", 0.0, 0.6)
	tween.tween_callback(boss_banner.hide)


## The boss calls this when it dies (through the "run" group).
func boss_defeated(points: int, where: Vector2) -> void:
	boss_active = false
	add_score(points, where)
	Audio.stop_boss_music()


# ---------------------------------------------------------------------------
# Difficulty
# ---------------------------------------------------------------------------

## How many times faster spawners summon (1.0 at the start).
func get_spawn_speed() -> float:
	var speed := 1.0 + time_survived / 60.0 * spawn_speedup_per_minute
	return minf(speed, max_spawn_speed)


## How many more enemies each spawner can have alive (0 at the start).
func get_extra_enemies() -> int:
	return mini(int(time_survived / seconds_per_extra_enemy) + (Players.count - 1) * 2, max_extra_enemies + (Players.count - 1) * 2)


# ---------------------------------------------------------------------------
# Score
# ---------------------------------------------------------------------------

## Adds points and shows "+points" floating up where the enemy died.
func add_score(points: int, where: Vector2) -> void:
	if not running:
		return
	score += points
	var scorer := Players.last_hitter if Players.count > 1 else 1
	scores[scorer] = int(scores.get(scorer, 0)) + points
	update_labels()
	show_floating_points(points, where)

	# Small "pop" on the score label
	if score_label != null:
		score_label.scale = Vector2(1.2, 1.2)
		score_label.create_tween().tween_property(score_label, "scale", Vector2.ONE, 0.15)


func show_floating_points(points: int, where: Vector2) -> void:
	var label := Label.new()
	label.text = "+%d" % points
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	label.add_theme_color_override("font_outline_color", Color(0.2, 0.05, 0.1))
	label.add_theme_constant_override("outline_size", 4)
	label.z_index = 10  # in front of everything
	get_tree().current_scene.add_child(label)
	label.global_position = where + Vector2(-20, -110)

	# Float up and fade out, then delete it
	var tween := label.create_tween().set_parallel(true)
	tween.tween_property(label, "global_position:y", label.global_position.y - 40, 0.8)
	tween.tween_property(label, "modulate:a", 0.0, 0.8)
	tween.chain().tween_callback(label.queue_free)


# ---------------------------------------------------------------------------
# HUD
# ---------------------------------------------------------------------------

func update_labels() -> void:
	update_player_labels()
	if score_label != null:
		score_label.text = "SCORE  %d" % score
	if time_label != null:
		time_label.text = format_time(time_survived)
	update_best_label()


func update_player_labels() -> void:
	for id in Players.labels:
		var label := Players.labels[id] as Label
		if label == null or not is_instance_valid(label):
			continue
		var player_name := Players.name_of(id)
		var best := maxi(int(personal_best.get(player_name, 0)), int(scores.get(id, 0)))
		label.text = "%s  %d   BEST %d" % [player_name, int(scores.get(id, 0)), best]


## "BEST 4200 · 03:12.5". If this run is beating a record, the record shown
## is this run's (it updates live) and the line flashes gold once.
func update_best_label() -> void:
	if best_label == null:
		return
	var shown_score := maxi(best_score, score)
	var shown_time := maxf(best_time, time_survived)
	best_label.text = "BEST  %d  ·  %s" % [shown_score, format_time(shown_time)]

	var beating := score > best_score or time_survived > best_time
	if beating and not new_record:
		new_record = true
		best_label.modulate = Color(1.0, 0.85, 0.4, 1.0)  # gold for a moment
		best_label.create_tween().tween_property(best_label, "modulate", Color(1, 1, 1, 0.55), 1.5)


# ---------------------------------------------------------------------------
# High scores (saved in a small file with ConfigFile)
# ---------------------------------------------------------------------------

func load_high_scores() -> void:
	var file := ConfigFile.new()
	if file.load(save_path) == OK:  # if there is no file yet, keep the zeros
		best_score = file.get_value("high_score", "score", 0)
		best_time = file.get_value("high_score", "time", 0.0)
	if file.has_section("players"):
		for key in file.get_section_keys("players"):
			personal_best[key] = int(file.get_value("players", key, 0))


## Saves the records this run beat. Each one is checked on its own: a run can
## beat the best time without beating the best score (or the other way round).
func save_high_scores() -> void:
	best_score = maxi(best_score, score)
	best_time = maxf(best_time, time_survived)
	var file := ConfigFile.new()
	file.set_value("high_score", "score", best_score)
	file.set_value("high_score", "time", best_time)
	for id in range(1, Players.count + 1):
		var player_name := Players.name_of(id)
		personal_best[player_name] = maxi(int(personal_best.get(player_name, 0)), int(scores.get(id, 0)))
	for key in personal_best:
		file.set_value("players", key, personal_best[key])
	file.save(save_path)


## Also save if the game is closed (or the scene reloaded) in the middle of a run.
func _exit_tree() -> void:
	if running:
		save_high_scores()


## 125.4 seconds -> "02:05.4"
func format_time(seconds: float) -> String:
	var minutes := int(seconds / 60.0)
	var rest := fmod(seconds, 60.0)
	return "%02d:%04.1f" % [minutes, rest]
