extends Area2D

@export var damage: int = 90
@export var arm_time: float = 1.0
@export var lifetime: float = 18.0
@export var explosion_scene: PackedScene = preload("res://Scenes/projectile_impact.tscn")

@onready var crystal: Polygon2D = $Crystal
@onready var glow: Polygon2D = $Glow

var armed: bool = false
var time_alive: float = 0.0
var exploded: bool = false
var base_scale: Vector2 = Vector2.ONE


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	base_scale = crystal.scale
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.2)


func setup(new_damage: int) -> void:
	damage = new_damage


func _process(delta: float) -> void:
	time_alive += delta
	if time_alive >= lifetime:
		queue_free()
		return

	if not armed:
		if time_alive >= arm_time:
			arm()
		return

	var pulse := 0.5 + 0.5 * sin(time_alive * 14.0)
	glow.modulate.a = 0.3 + 0.4 * pulse
	crystal.scale = base_scale * (1.0 + 0.08 * pulse)
	check_overlaps()


func arm() -> void:
	armed = true
	crystal.color = Color(0.55, 1.0, 1.0, 1.0)
	glow.color = Color(0.35, 0.95, 1.0, 0.5)


func check_overlaps() -> void:
	for body in get_overlapping_bodies():
		if body.has_method("take_damage"):
			explode()
			return


func _on_body_entered(body: Node2D) -> void:
	if armed and body.has_method("take_damage"):
		explode()


func explode() -> void:
	if exploded:
		return
	exploded = true
	Audio.play("explosion")
	if explosion_scene != null:
		var effect := explosion_scene.instantiate() as Node2D
		get_tree().current_scene.add_child(effect)
		effect.global_position = global_position
		effect.modulate = Color(0.45, 1.0, 1.0)
		effect.scale = Vector2(2.4, 2.4)
	for body in get_overlapping_bodies():
		if body.has_method("take_damage"):
			body.call("take_damage", damage)
	queue_free()
