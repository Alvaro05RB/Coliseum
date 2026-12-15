extends Node2D
## OMEGA-X's force field (phase 3 boss): a bubble that grows around the boss,
## peaks, then fades. Only looks: the boss reads get_radius() to hurt players
## inside it and fires the projectile ring when "peaked" is emitted.
##
## The sheet has 15 frames: 0-11 grow to full size, 12-14 fade at full size.

signal peaked

## The bubble drawn at frame 11 (full size) has this radius in sheet pixels.
const SHEET_RADIUS := 92.0
const PEAK_FRAME := 11
const LAST_FRAME := 14

## Seconds from nothing to full size.
@export var grow_time: float = 1.1
## Seconds it fades out after peaking.
@export var fade_time: float = 0.35

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

var max_radius: float = 230.0
var time: float = 0.0
var has_peaked: bool = false


func _ready() -> void:
	z_index = 2  # in front of the boss
	sprite.stop()  # the frames follow the growth (see _process)
	sprite.frame = 0


## Starts growing towards "radius" pixels.
func start(radius: float, grow_seconds: float) -> void:
	max_radius = radius
	grow_time = grow_seconds
	sprite.scale = Vector2.ONE * (max_radius / SHEET_RADIUS)


## Current radius in pixels (0 at the start, max_radius once it peaks).
func get_radius() -> float:
	return max_radius * clampf(time / grow_time, 0.0, 1.0)


func _process(delta: float) -> void:
	time += delta
	if time < grow_time:
		sprite.frame = int(time / grow_time * PEAK_FRAME)
		return
	if not has_peaked:
		has_peaked = true
		peaked.emit()
	var fade := (time - grow_time) / fade_time
	sprite.frame = mini(PEAK_FRAME + int(fade * (LAST_FRAME - PEAK_FRAME + 1)), LAST_FRAME)
	if fade >= 1.0:
		queue_free()
