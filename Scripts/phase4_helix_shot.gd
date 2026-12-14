extends Area2D

const IMPACT_SCENE := preload("res://Scenes/projectile_impact.tscn")

var origin_pos := Vector2.ZERO
var forward_dir := Vector2.RIGHT
var perp_dir := Vector2.DOWN
var speed: float = 310.0
var damage: int = 65
var phase_sign: float = 1.0
var wave_amp: float = 38.0
var wave_freq: float = 10.0
var lifetime: float = 4.0
var time_alive: float = 0.0
var trail_points: Array[Vector2] = []
var coliseum: Coliseum = null


func _ready() -> void:
	add_to_group("projectiles")
	collision_layer = 0
	collision_mask = 2
	monitorable = false
	var shape := CollisionShape2D.new()
	var circ := CircleShape2D.new()
	circ.radius = 14.0
	shape.shape = circ
	add_child(shape)
	body_entered.connect(_on_body_entered)
	coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum


func launch(start_pos: Vector2, dir: Vector2, sign_val: float, new_speed: float = 310.0, new_damage: int = 65) -> void:
	origin_pos = start_pos
	global_position = start_pos
	forward_dir = dir.normalized()
	perp_dir = Vector2(-forward_dir.y, forward_dir.x)
	phase_sign = sign_val
	speed = new_speed
	damage = new_damage
	trail_points.clear()


func _physics_process(delta: float) -> void:
	time_alive += delta
	if Phase4EnemyBase.is_cut_by_sword(get_tree(), global_position, 36.0):
		Audio.play("sword_hit")
		_spawn_cut_sparks()
		explode(Color("#D0FCFF"), 1.6)
		return
	var dist := speed * time_alive
	var lateral := sin(time_alive * wave_freq) * wave_amp * phase_sign
	global_position = origin_pos + forward_dir * dist + perp_dir * lateral
	trail_points.push_front(global_position)
	if trail_points.size() > 12:
		trail_points.pop_back()
	queue_redraw()
	if time_alive >= lifetime:
		queue_free()
	elif coliseum != null and coliseum.is_solid_at(global_position):
		explode(Color("#00E5FF"), 1.0)


func _spawn_cut_sparks() -> void:
	var parent_node := get_tree().current_scene
	if parent_node == null:
		return
	var p := CPUParticles2D.new()
	p.global_position = global_position
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 12
	p.lifetime = 0.25
	p.spread = 180.0
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 300.0
	p.gravity = Vector2(0, 260.0)
	p.scale_amount_min = 2.5
	p.scale_amount_max = 5.0
	p.color = Color("#D0FCFF")
	p.emitting = true
	parent_node.add_child(p)
	p.finished.connect(p.queue_free)


func _on_body_entered(body: Node2D) -> void:
	if is_queued_for_deletion():
		return
	if body.has_method("take_damage") and body.is_in_group("player"):
		body.call("take_damage", damage)
		explode(Color("#FF3B5C"), 1.0)


func explode(col: Color = Color("#00E5FF"), sc: float = 1.0) -> void:
	if is_queued_for_deletion():
		return
	if IMPACT_SCENE != null:
		var fx := IMPACT_SCENE.instantiate() as Node2D
		get_tree().current_scene.add_child(fx)
		fx.global_position = global_position
		fx.scale = Vector2(sc, sc)
		fx.modulate = col
	queue_free()


func _draw() -> void:
	for i in range(1, trail_points.size()):
		var a := 1.0 - float(i) / float(trail_points.size())
		var p0 := to_local(trail_points[i - 1])
		var p1 := to_local(trail_points[i])
		draw_line(p0, p1, Color(0, 0.898, 1, a * 0.7), 8.0 * a)
	var ang := time_alive * 8.0
	var r := 17.0
	var pts := PackedVector2Array([
		Vector2.from_angle(ang) * r,
		Vector2.from_angle(ang + PI * 0.5) * r,
		Vector2.from_angle(ang + PI) * r,
		Vector2.from_angle(ang + PI * 1.5) * r,
		Vector2.from_angle(ang) * r,
	])
	draw_polyline(pts, Color("#D0FCFF"), 2.8)
	draw_circle(Vector2.ZERO, 12.0, Color(0, 0.898, 1, 0.45))
	draw_circle(Vector2.ZERO, 7.5, Color("#00E5FF"))
	draw_circle(Vector2.ZERO, 4.0, Color("#FFFFFF"))
