extends Node2D

const IMPACT_SCENE := preload("res://Scenes/projectile_impact.tscn")
const DRONE_TEX := preload("res://Sprites/Phase4_MissileDrone.png")

var target_pos := Vector2.ZERO
var warn_time: float = 1.1
var drop_speed: float = 1350.0
var explosion_radius: float = 105.0
var explosion_damage: int = 120

var timer: float = 0.0
var phase: String = "warn"
var drone_pos := Vector2.ZERO


func _ready() -> void:
	add_to_group("projectiles")  # the RunManager clears it when a boss comes


## Called by the RunManager's wipe: vanishes without detonating.
func explode() -> void:
	queue_free()


func setup(anchor_pos: Vector2, start_y: float) -> void:
	target_pos = anchor_pos
	global_position = anchor_pos
	drone_pos = Vector2(0.0, start_y - anchor_pos.y)
	phase = "warn"
	timer = warn_time
	Audio.play("boss_beam_warn")


func _physics_process(delta: float) -> void:
	if phase == "warn":
		timer -= delta
		if timer <= 0.0:
			phase = "drop"
			Audio.play("dash")
	elif phase == "drop":
		drone_pos.y = move_toward(drone_pos.y, 0.0, drop_speed * delta)
		if drone_pos.y >= -4.0:
			_detonate()
			return
	queue_redraw()


func _trigger_shake() -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	if cam.has_method("add_trauma"):
		cam.call("add_trauma", 0.25)
	elif cam.has_method("shake"):
		cam.call("shake", 5.0, 0.16)
	elif cam.has_method("start_shake"):
		cam.call("start_shake", 5.0, 0.16)


func _spawn_burst(col: Color) -> void:
	var parent_node := get_tree().current_scene
	if parent_node == null:
		return
	var p := CPUParticles2D.new()
	p.global_position = target_pos
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 10
	p.lifetime = 0.28
	p.spread = 180.0
	p.initial_velocity_min = 110.0
	p.initial_velocity_max = 290.0
	p.gravity = Vector2(0, 380.0)
	p.scale_amount_min = 2.5
	p.scale_amount_max = 5.0
	p.color = col
	p.emitting = true
	parent_node.add_child(p)
	p.finished.connect(p.queue_free)


func _detonate() -> void:
	Audio.play("explosion")
	_trigger_shake()
	_spawn_burst(Color("#00E5FF"))
	_spawn_burst(Color("#FF3B5C"))
	for node in get_tree().get_nodes_in_group("player"):
		var p := node as Node2D
		if p != null and p.has_method("take_damage") and not p.get("is_dead"):
			if p.global_position.distance_to(target_pos) <= explosion_radius \
					and Coliseum.reaches(self, target_pos, p):
				p.call("take_damage", explosion_damage)
	if IMPACT_SCENE != null:
		var fx := IMPACT_SCENE.instantiate() as Node2D
		get_tree().current_scene.add_child(fx)
		fx.global_position = target_pos
		fx.scale = Vector2(2.6, 2.6)
		fx.modulate = Color("#FF3B5C")
	queue_free()


func _draw() -> void:
	var progress := clampf(1.0 - maxf(timer, 0.0) / maxf(warn_time, 0.01), 0.0, 1.0)
	var urgent := phase == "drop" or timer < 0.35
	var base_col := Color("#FF3B5C") if urgent else Color("#00E5FF")
	var beam_t := clampf((0.35 - maxf(timer, 0.0)) / 0.35, 0.0, 1.0) if urgent else 0.0
	var beam_col := Color("#00E5FF").lerp(Color("#FF3B5C"), beam_t)
	beam_col.a = lerpf(0.25, 0.78, beam_t)
	var beam_w := lerpf(28.0, 4.0, progress)
	draw_line(Vector2(0.0, -680.0), Vector2.ZERO, beam_col, beam_w)

	var fill_r := explosion_radius * progress
	draw_circle(Vector2.ZERO, fill_r, Color(base_col.r, base_col.g, base_col.b, 0.22 + 0.18 * progress))
	draw_arc(Vector2.ZERO, explosion_radius, 0.0, TAU, 36, Color(base_col.r, base_col.g, base_col.b, 0.85), 3.0)
	draw_line(Vector2(-18.0, 0.0), Vector2(18.0, 0.0), base_col, 2.5)
	draw_line(Vector2(0.0, -18.0), Vector2(0.0, 18.0), base_col, 2.5)

	if phase == "drop":
		if DRONE_TEX != null:
			var sz := Vector2(68.0, 68.0)
			draw_texture_rect(DRONE_TEX, Rect2(drone_pos - sz * 0.5, sz), false)
		else:
			var pts := PackedVector2Array([
				drone_pos + Vector2(0, 22),
				drone_pos + Vector2(-14, -14),
				drone_pos + Vector2(0, -6),
				drone_pos + Vector2(14, -14),
			])
			draw_colored_polygon(pts, Color("#94A3B8"))
			draw_circle(drone_pos + Vector2(0, 6), 6.0, Color("#FF3B5C"))
