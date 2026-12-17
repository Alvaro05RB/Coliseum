extends Area2D

@export var warning_time: float = 2.4
@export var active_time: float = 0.9
@export var cooldown_time: float = 7.0
@export var damage: int = 20

var phase: String = "warning"
var phase_time_left: float = 0.0
var hit_ids: Dictionary = {}


func _ready() -> void:
	phase_time_left = warning_time
	body_entered.connect(_on_body_entered)
	queue_redraw()


func _process(delta: float) -> void:
	phase_time_left -= delta
	if phase_time_left <= 0.0:
		match phase:
			"warning":
				phase = "active"
				phase_time_left = active_time
				hit_ids.clear()
				apply_hits()
			"active":
				phase = "cooldown"
				phase_time_left = cooldown_time
			"cooldown":
				phase = "warning"
				phase_time_left = warning_time
	queue_redraw()
	if phase == "active":
		apply_hits()


func apply_hits() -> void:
	for body in get_overlapping_bodies():
		_on_body_entered(body)


func _on_body_entered(body: Node2D) -> void:
	if phase != "active" or not body.has_method("take_damage"):
		return
	var id := body.get_instance_id()
	if hit_ids.has(id) or body.get("is_dead") == true:
		return
	hit_ids[id] = true
	body.call("take_damage", damage)


func _draw() -> void:
	var pulse := 0.72 + sin(Time.get_ticks_msec() * 0.012) * 0.18
	var color := Color(1.0, 0.18, 0.22, pulse)
	if phase == "cooldown":
		color = Color(0.35, 0.3, 0.45, 0.35)
	elif phase == "active":
		color = Color(1.0, 0.75, 0.25, 0.95)
	draw_circle(Vector2.ZERO, 42.0, Color(color.r, color.g, color.b, 0.18))
	draw_arc(Vector2.ZERO, 40.0, 0.0, TAU, 32, color, 5.0, true)
	draw_line(Vector2(-18, 0), Vector2(18, 0), color, 4.0, true)
	if phase == "active":
		draw_line(Vector2(0, -18), Vector2(0, 18), Color.WHITE, 4.0, true)
