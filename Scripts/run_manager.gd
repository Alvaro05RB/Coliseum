extends Node
## Keeps track of the run: time survived, score and difficulty.
##
## - Enemies call add_score() when they die. They reach this node through
##   the "run" group: get_tree().call_group("run", "add_score", ...).
## - Spawners ask get_spawn_speed() and get_extra_enemies() to know how much
##   faster to summon and how many more enemies to allow as time passes.
## - The timer stops when the player dies.

@export_group("Difficulty")
## Spawning gets this much faster every minute (0.5 = +50% per minute).
@export var spawn_speedup_per_minute: float = 0.5
## Spawning is never more than this many times faster than at the start.
@export var max_spawn_speed: float = 4.0
## Every this many seconds, each spawner can have one more enemy alive.
@export var seconds_per_extra_enemy: float = 45.0
@export var max_extra_enemies: int = 6

@export_group("UI")
@export var score_label: Label
@export var time_label: Label

var score: int = 0
var time_survived: float = 0.0
var running: bool = true
var player: Node = null


func _ready() -> void:
	add_to_group("run")
	if score_label == null:
		score_label = get_node_or_null("../HUD/ScoreLabel") as Label
	if time_label == null:
		time_label = get_node_or_null("../HUD/TimeLabel") as Label
	update_labels()


func _process(delta: float) -> void:
	if not running:
		return
	if player == null:
		player = get_tree().get_first_node_in_group("player")
	if player != null and player.get("is_dead"):
		running = false  # the run is over: stop the timer
		return
	time_survived += delta
	update_labels()


# ---------------------------------------------------------------------------
# Difficulty
# ---------------------------------------------------------------------------

## How many times faster spawners summon (1.0 at the start).
func get_spawn_speed() -> float:
	var speed := 1.0 + time_survived / 60.0 * spawn_speedup_per_minute
	return minf(speed, max_spawn_speed)


## How many more enemies each spawner can have alive (0 at the start).
func get_extra_enemies() -> int:
	return mini(int(time_survived / seconds_per_extra_enemy), max_extra_enemies)


# ---------------------------------------------------------------------------
# Score
# ---------------------------------------------------------------------------

## Adds points and shows "+points" floating up where the enemy died.
func add_score(points: int, where: Vector2) -> void:
	if not running:
		return
	score += points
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
	if score_label != null:
		score_label.text = "SCORE  %d" % score
	if time_label != null:
		time_label.text = format_time(time_survived)


## 125.4 seconds -> "02:05.4"
func format_time(seconds: float) -> String:
	var minutes := int(seconds / 60.0)
	var rest := fmod(seconds, 60.0)
	return "%02d:%04.1f" % [minutes, rest]
