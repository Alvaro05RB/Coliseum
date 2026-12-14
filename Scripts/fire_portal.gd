extends Node2D
## Fire portal: INFERNO RIDER opens these to ride through (phase 2 boss).
## Only looks (the boss does the teleport): an upright ring of fire standing
## on the floor. Its origin is on the floor, at the middle of the ring.
##
##   - "warning": thin and flickering. It is where the boss WILL come out.
##   - open():    grows to full size and burns brightly.
##   - close():   shrinks and deletes itself.

const OUTER := Color(1.0, 0.35, 0.05)
const INNER := Color(1.0, 0.85, 0.3)

## Half the ring's height and width (pixels) when fully open.
@export var half_height: float = 95.0
@export var half_width: float = 48.0

var openness: float = 0.0   # 0 = closed, 1 = fully open
var is_warning: bool = true
var time: float = 0.0
var sparks: CPUParticles2D = null


func _ready() -> void:
	z_index = 1
	sparks = CPUParticles2D.new()
	sparks.amount = 28
	sparks.lifetime = 0.7
	sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	sparks.emission_rect_extents = Vector2(half_width, half_height * 0.8)
	sparks.position = Vector2(0, -half_height * 0.8)
	sparks.direction = Vector2(0, -1)
	sparks.spread = 30.0
	sparks.gravity = Vector2(0, -120)
	sparks.initial_velocity_min = 20.0
	sparks.initial_velocity_max = 70.0
	sparks.scale_amount_min = 2.0
	sparks.scale_amount_max = 4.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 0.9, 0.4, 1))
	ramp.set_color(1, Color(1, 0.2, 0, 0))
	sparks.color_ramp = ramp
	add_child(sparks)
	openness = 0.65
	Audio.play("boss_beam_warn")


## From warning to a real, open portal.
func open() -> void:
	is_warning = false
	create_tween().tween_property(self, "openness", 1.0, 0.2)
	sparks.amount = 40
	Audio.play("boss_charge")


func close() -> void:
	sparks.emitting = false
	var tween := create_tween()
	tween.tween_property(self, "openness", 0.0, 0.3)
	tween.tween_callback(queue_free)


func _process(delta: float) -> void:
	time += delta
	queue_redraw()


func _draw() -> void:
	if openness <= 0.01:
		return
	var flicker := 1.0 + sin(time * 23.0) * 0.05 + sin(time * 9.0) * 0.04
	var h := half_height * openness * flicker
	var w := half_width * openness
	var centre := Vector2(0, -h)  # standing on the floor
	var alpha := 0.45 + 0.3 * sin(time * 14.0) if is_warning else 1.0
	# Dark heart, then rings of flame from the outside in
	draw_set_transform(centre, 0.0, Vector2(w / h, 1.0))
	draw_circle(Vector2.ZERO, h, Color(0.15, 0.02, 0.0, 0.55 * alpha))
	draw_arc(Vector2.ZERO, h, 0, TAU, 48, Color(OUTER, 0.9 * alpha), 10.0 if not is_warning else 6.0, true)
	draw_arc(Vector2.ZERO, h * 0.82, 0, TAU, 48, Color(INNER, 0.7 * alpha), 4.0, true)
	draw_arc(Vector2.ZERO, h * 0.6, time * 3.0, time * 3.0 + PI * 1.2, 24, Color(OUTER, 0.5 * alpha), 3.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# A burning mark on the floor
	draw_line(Vector2(-w * 1.2, 0), Vector2(w * 1.2, 0), Color(OUTER, 0.8 * alpha), 4.0)
