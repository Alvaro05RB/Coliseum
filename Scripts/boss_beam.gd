extends Node2D
## Orbital beam of the Overseer (boss).
## 1. A thin red warning line shows where it will strike ("warning_time").
## 2. A big beam fills the whole column for "active_time" and hurts the
##    player once if he is inside it.
## The boss calls setup() right after creating it.

@export var warning_time: float = 0.9
@export var active_time: float = 0.35
@export var width: float = 70.0
@export var damage: int = 150

@onready var warning: Sprite2D = $Warning
@onready var beam: Sprite2D = $Beam
@onready var sparks: CPUParticles2D = $Sparks

const TEXTURE_SIZE := 64.0  # size of the gradient texture both sprites use

var time_alive: float = 0.0
var fired: bool = false
var has_hit: bool = false
var height: float = 800.0
var player: Node2D = null
var hit_ids: Array = []


## Places the beam as a column from "top" to "bottom" at x.
func setup(x: float, top: float, bottom: float) -> void:
	height = bottom - top
	global_position = Vector2(x, (top + bottom) / 2.0)


func _ready() -> void:
	player = get_tree().get_first_node_in_group("player") as Node2D
	beam.visible = false
	warning.scale = Vector2(6.0 / TEXTURE_SIZE, height / TEXTURE_SIZE)
	sparks.emission_rect_extents = Vector2(width / 2.0, height / 2.0)
	Audio.play("boss_beam_warn")


func _process(delta: float) -> void:
	time_alive += delta

	if not fired:
		# Warning line: blinks faster and faster
		warning.scale.y = height / TEXTURE_SIZE
		warning.modulate.a = 0.35 + 0.3 * sin(time_alive * (10.0 + time_alive * 25.0))
		if time_alive >= warning_time:
			fire()
		return

	# Beam active: hurt the player once if he is inside the column
	if time_alive < warning_time + active_time:
		check_player_hit()
	if time_alive >= warning_time + active_time + 0.3:
		queue_free()


func fire() -> void:
	fired = true
	warning.visible = false
	beam.visible = true
	sparks.emitting = true
	Audio.play("boss_beam")
	# The beam opens wide, then fades out
	beam.scale = Vector2(0.2 * width / TEXTURE_SIZE, height / TEXTURE_SIZE)
	var tween := create_tween()
	tween.tween_property(beam, "scale:x", width / TEXTURE_SIZE, 0.06)
	tween.tween_interval(active_time - 0.06)
	tween.tween_property(beam, "modulate:a", 0.0, 0.3)


func check_player_hit() -> void:
	for target in Players.alive(get_tree()):
		if hit_ids.has(target.get_instance_id()):
			continue
		var dx := absf(target.global_position.x - global_position.x)
		var dy := absf(target.global_position.y - global_position.y)
		if dx < width / 2.0 + 16.0 and dy < height / 2.0:
			hit_ids.append(target.get_instance_id())
			target.call("take_damage", damage)

