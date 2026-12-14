extends Area2D

const IMPACT_SCENE := preload("res://Scenes/projectile_impact.tscn")

@export var bounces_left: int = 1
@export var speed: float = 540.0
@export var damage: int = 80
@export var max_lifetime: float = 2.6

var direction := Vector2.RIGHT
var time_alive: float = 0.0


func _ready() -> void:
	add_to_group("projectiles")
	collision_layer = 0
	collision_mask = 2
	monitorable = false
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(36, 12)
	shape.shape = rect
	add_child(shape)
	body_entered.connect(_on_body_entered)


func launch(new_dir: Vector2, new_speed: float = 540.0, new_damage: int = 80, new_bounces: int = 1) -> void:
	direction = new_dir.normalized()
	speed = new_speed
	damage = new_damage
	bounces_left = new_bounces
	rotation = direction.angle()


func _physics_process(delta: float) -> void:
	time_alive += delta
	if time_alive >= max_lifetime:
		queue_free()
		return
	if Phase4EnemyBase.is_cut_by_sword(get_tree(), global_position, 14.0):
		Audio.play("sword_hit")
		explode(Color("#D0FCFF"))
		return
	var step: Vector2 = direction * speed * delta
	var next_pos: Vector2 = global_position + step
	var query := PhysicsRayQueryParameters2D.create(global_position, next_pos, 1)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		if bounces_left > 0:
			bounces_left -= 1
			var n: Vector2 = hit.normal
			global_position = hit.position + n * 3.0
			direction = direction.bounce(n).normalized()
			rotation = direction.angle()
			Audio.play("sword_hit")
			_spawn_bounce_sparks(hit.position)
		else:
			global_position = hit.position
			explode(Color("#00E5FF"))
			return
	else:
		global_position = next_pos
	queue_redraw()


func _on_body_entered(body: Node2D) -> void:
	if is_queued_for_deletion():
		return
	if body.has_method("take_damage") and body.is_in_group("player"):
		body.call("take_damage", damage)
		explode(Color("#FF3B5C"))


func _spawn_bounce_sparks(where: Vector2) -> void:
	var parent_node := get_tree().current_scene
	if parent_node == null:
		return
	var p := CPUParticles2D.new()
	p.global_position = where
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = 6
	p.lifetime = 0.2
	p.spread = 180.0
	p.initial_velocity_min = 80.0
	p.initial_velocity_max = 200.0
	p.gravity = Vector2(0, 320.0)
	p.scale_amount_min = 2.0
	p.scale_amount_max = 3.5
	p.color = Color("#00E5FF")
	p.emitting = true
	parent_node.add_child(p)
	p.finished.connect(p.queue_free)


func explode(col: Color = Color("#00E5FF")) -> void:
	if is_queued_for_deletion():
		return
	if IMPACT_SCENE != null:
		var fx := IMPACT_SCENE.instantiate() as Node2D
		get_tree().current_scene.add_child(fx)
		fx.global_position = global_position
		fx.modulate = col
	queue_free()


func _draw() -> void:
	draw_line(Vector2(-34, 0), Vector2(18, 0), Color(0, 0.898, 1, 0.35), 10.0)
	draw_line(Vector2(-24, 0), Vector2(18, 0), Color("#00E5FF"), 5.0)
	draw_line(Vector2(-10, 0), Vector2(18, 0), Color("#D0FCFF"), 2.5)
