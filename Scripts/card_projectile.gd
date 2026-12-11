extends Area2D
## Cards thrown by EnemyLuis.
## For the first "homing_time" seconds they curve towards the player. The
## turning is strongest at the start and fades out smoothly, then they fly
## straight (so they can still be dodged).
## They damage the player on contact, go through one-way platforms (they're
## thin) but break on solid blocks (walls, floor, pillars).

## Seconds the cards follow the player.
@export var homing_time: float = 1.5
## How fast they can turn at the start (radians per second).
@export var turn_speed: float = 2.0
## Seconds before they disappear.
@export var lifetime: float = 5.0

@onready var sprite: Sprite2D = $Sprite2D

var direction := Vector2.RIGHT
var speed: float = 400.0
var damage: int = 100
var time_alive: float = 0.0
var coliseum: Coliseum = null
var player: Player = null


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum
	player = get_tree().get_first_node_in_group("player") as Player


## Called by the enemy right after creating the cards.
func launch(new_direction: Vector2, new_speed: float, new_damage: int) -> void:
	direction = new_direction
	speed = new_speed
	damage = new_damage
	update_rotation()


func _physics_process(delta: float) -> void:
	time_alive += delta

	# Homing: turn the direction a little towards the player
	if time_alive < homing_time and player != null and not player.is_dead:
		var wanted_angle := (player.global_position - global_position).angle()
		# Turning fades from 100% at launch to 0% at homing_time (no sudden stop)
		var strength := 1.0 - time_alive / homing_time
		var new_angle := rotate_toward(direction.angle(), wanted_angle, turn_speed * strength * delta)
		direction = Vector2.from_angle(new_angle)
		update_rotation()

	position += direction * speed * delta

	if time_alive >= lifetime:
		queue_free()
	elif coliseum != null and coliseum.is_solid_at(global_position):
		queue_free()  # hit a wall, the floor or a pillar


func update_rotation() -> void:
	rotation = direction.angle()
	sprite.flip_v = direction.x < 0  # keep the cards upright when flying left


## Only the player is in this Area2D's collision mask.
func _on_body_entered(body: Node2D) -> void:
	if body.has_method("take_damage"):
		body.call("take_damage", damage)
	queue_free()
