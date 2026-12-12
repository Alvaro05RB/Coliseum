extends Area2D

@export var damage: int = 70
@export var speed: float = 320.0
@export var lifetime: float = 2.2
@export var impact_scene: PackedScene = preload("res://Scenes/projectile_impact.tscn")

@onready var crystal: Polygon2D = $Crystal
@onready var glow: Polygon2D = $Glow

var direction: float = 1.0
var time_alive: float = 0.0
var has_hit: bool = false
var coliseum: Coliseum = null
var player: Node2D = null
var base_scale: Vector2 = Vector2.ONE


func _ready() -> void:
	coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum
	player = get_tree().get_first_node_in_group("player") as Node2D
	body_entered.connect(_on_body_entered)
	base_scale = crystal.scale


func setup(dir: int, new_speed: float, new_damage: int) -> void:
	direction = 1.0 if dir >= 0 else -1.0
	speed = new_speed
	damage = new_damage
	crystal.scale.x = absf(base_scale.x) * -direction
	glow.scale.x = direction


func _physics_process(delta: float) -> void:
	time_alive += delta
	position.x += direction * speed * delta
	glow.modulate.a = 0.35 + 0.25 * sin(time_alive * 18.0)

	check_player_contact()

	if time_alive >= lifetime:
		queue_free()
		return
	if coliseum != null and coliseum.is_solid_at(global_position + Vector2(direction * 22.0, 0)):
		shatter()


func check_player_contact() -> void:
	if has_hit:
		return
	for target in Players.alive(get_tree()):
		if absf(target.global_position.x - global_position.x) < 42.0 and absf(target.global_position.y - global_position.y) < 80.0:
			has_hit = true
			target.call("take_damage", damage)
			shatter()
			return


func _on_body_entered(body: Node2D) -> void:
	if has_hit or not body.has_method("take_damage"):
		return
	has_hit = true
	body.call("take_damage", damage)
	shatter()


func shatter() -> void:
	if impact_scene != null:
		var effect := impact_scene.instantiate() as Node2D
		get_tree().current_scene.add_child(effect)
		effect.global_position = global_position
		effect.modulate = Color(0.5, 1.0, 1.0)
	queue_free()
