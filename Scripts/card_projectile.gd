extends Area2D
## Projectile. Used by EnemyLuis (cards, homing), the Orbital Sentinel
## (plasma bolt) and the player's Ranged form (energy bolt). The last two have
## homing_time = 0 so they fly straight.
##
## Movement: for the first "homing_time" seconds it curves towards the player.
## The turning is strongest at the start and fades out smoothly, then it flies
## straight (so it can still be dodged).
## It damages the player on contact, goes through one-way platforms (they're
## thin) but breaks on solid blocks (walls, floor, pillars).
##
## Looks (all made with Godot nodes, set up in each projectile's scene):
##   Glow   - soft halo behind it that pulses
##   Trail  - Line2D that follows its path and fades out
##   Sparks - particles it leaves behind
##   Sprite - rocks back and forth ("wobble") and pulses
## When it hits something it spawns a small impact effect.

@export_group("Homing")
## Seconds it follows the player.
@export var homing_time: float = 1.5
## How quickly it eases towards the player at the start (higher = sharper
## turns, lower = wider, smoother curves).
@export var turn_speed: float = 2.5
## Seconds before it disappears.
@export var lifetime: float = 5.0
## How many targets it can hit before breaking (more than 1 = it pierces
## through them). Each target is only hit once.
@export var max_hits: int = 1

@export_group("Looks")
## How far (radians) the sprite rocks back and forth. 0 = no wobble.
@export var wobble_angle: float = 0.25
@export var wobble_speed: float = 10.0
## How much the glow grows and shrinks (0.2 = 20%).
@export var pulse_amount: float = 0.15
@export var pulse_speed: float = 12.0
## How many points the trail keeps (longer = longer trail).
@export var trail_length: int = 10
## Effect spawned where it hits, and its colour.
@export var impact_scene: PackedScene = preload("res://Scenes/projectile_impact.tscn")
@export var impact_color: Color = Color(1, 0.4, 0.6)

@onready var sprite: Sprite2D = $Sprite2D
@onready var glow: Sprite2D = $Glow
@onready var trail: Line2D = $Trail

var direction := Vector2.RIGHT
var speed: float = 400.0
var damage: int = 100
var time_alive: float = 0.0
var hit_targets: Array = []  # who it already hit (each one only once)
var coliseum: Coliseum = null
# Homing target. Typed as Node2D (not Player) on purpose: the Player script
# loads the player's bolt, which uses this script, so naming the Player class
# here would make the two scripts need each other while loading.
var player: Node2D = null
var owner_id: int = 0
## The player who shot it, only while Explosive hits is on (then each hit
## calls the player's explosive_hit()). Node2D for the same reason as "player".
var shooter: Node2D = null
var sprite_scale := Vector2.ONE
var glow_scale := Vector2.ONE


func _ready() -> void:
	add_to_group("projectiles")  # the RunManager clears enemy ones when a boss comes
	body_entered.connect(_on_body_entered)
	coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum
	player = Players.nearest(get_tree(), global_position)

	sprite_scale = sprite.scale
	glow_scale = glow.scale
	# The trail stays in the world (it doesn't move or turn with the
	# projectile), so its points are simply world positions
	trail.top_level = true
	trail.global_transform = Transform2D.IDENTITY
	trail.clear_points()

	# Pop in: start tiny and grow quickly
	scale = Vector2(0.3, 0.3)
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.12)


## Called by the enemy right after creating the projectile.
func launch(new_direction: Vector2, new_speed: float, new_damage: int) -> void:
	direction = new_direction
	speed = new_speed
	damage = new_damage
	update_rotation()


## In duel mode a melee swing sends an opponent's energy bolt back at them.
func parry(by_player: Node2D) -> void:
	if is_queued_for_deletion() or not Players.duel_mode:
		return
	var defender_id := int(by_player.get("player_id"))
	var opponent: Node2D = null
	for target in Players.alive(get_tree()):
		if target != by_player:
			opponent = target as Node2D
			break
	if opponent == null:
		return
	remove_from_group("parryable")
	remove_from_group("player_projectiles")
	owner_id = defender_id
	direction = (opponent.global_position - global_position).normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT if by_player.get("facing") == 1 else Vector2.LEFT
	speed = maxf(speed, 650.0)
	homing_time = 0.0
	max_hits = 1
	time_alive = 0.0
	hit_targets.clear()
	set_deferred("collision_mask", 2)
	update_rotation()
	Players.last_hitter = defender_id
	Players.last_hit_melee = true
	show_impact(global_position)


func _physics_process(delta: float) -> void:
	time_alive += delta

	# Homing: turn the direction a little towards the player
	if time_alive < homing_time:
		player = Players.nearest(get_tree(), global_position)
	if time_alive < homing_time and player != null and not player.get("is_dead"):
		var wanted_angle := (player.global_position - global_position).angle()
		# Turning fades smoothly from 100% at launch to 0% at homing_time
		var strength := 1.0 - smoothstep(0.0, homing_time, time_alive)
		# lerp_angle eases in: it turns a part of the remaining angle each frame,
		# so big corrections are faster and small ones gentle (a smooth curve)
		var new_angle := lerp_angle(direction.angle(), wanted_angle, turn_speed * strength * delta)
		direction = Vector2.from_angle(new_angle)
		update_rotation()

	position += direction * speed * delta

	if time_alive >= lifetime:
		queue_free()  # just vanishes, no impact
	elif coliseum != null and coliseum.is_solid_at(global_position):
		explode()  # hit a wall, the floor or a pillar


## Animations that are only for looks.
func _process(_delta: float) -> void:
	# Rock back and forth, and pulse
	sprite.rotation = sin(time_alive * wobble_speed) * wobble_angle
	var pulse := sin(time_alive * pulse_speed) * pulse_amount
	glow.scale = glow_scale * (1.0 + pulse)
	sprite.scale = sprite_scale * (1.0 + pulse * 0.3)

	# Trail: add the current position at the front, remove the oldest one
	trail.add_point(global_position, 0)
	while trail.get_point_count() > trail_length:
		trail.remove_point(trail.get_point_count() - 1)


func update_rotation() -> void:
	rotation = direction.angle()
	sprite.flip_v = direction.x < 0  # keep the sprite upright when flying left


## Shows the impact effect and removes the projectile.
func explode() -> void:
	if is_queued_for_deletion():
		return  # already exploded this frame (e.g. hit the player and a wall)
	show_impact(global_position)
	queue_free()


## Shows the impact effect at a spot without removing the projectile
## (used when it pierces through a target).
func show_impact(where: Vector2) -> void:
	if impact_scene == null:
		return
	var impact := impact_scene.instantiate() as Node2D
	get_tree().current_scene.add_child(impact)
	impact.global_position = where
	impact.modulate = impact_color


## The collision mask decides who can be hit: the player (enemy projectiles)
## or enemies (the player's bolt). It damages up to "max_hits" different
## targets, then explodes.
func _on_body_entered(body: Node2D) -> void:
	if is_queued_for_deletion() or hit_targets.has(body):
		return  # already broken, or already hit this one
	if Players.duel_mode and body.is_in_group("player") and int(body.get("player_id")) == owner_id:
		return
	if Players.duel_mode and not body.is_in_group("player"):
		return
	if Players.duel_mode and body.is_in_group("player") and body.has_method("try_block_projectile") \
			and body.call("try_block_projectile", self, true):
		return
	if not Players.duel_mode and body.is_in_group("player") and owner_id > 0:
		return
	if not body.has_method("take_damage"):
		return
	hit_targets.append(body)
	Players.last_hit_melee = false  # a bolt is a ranged hit
	if owner_id > 0:
		Players.last_hitter = owner_id
	body.call("take_damage", damage)
	if shooter != null and is_instance_valid(shooter):
		shooter.call("explosive_hit", body, damage)

	if hit_targets.size() >= max_hits:
		explode()  # that was the last target it could hit
	else:
		show_impact(global_position)  # keeps flying through
