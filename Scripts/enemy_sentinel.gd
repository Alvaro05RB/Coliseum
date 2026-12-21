extends EnemyOrbitalSentinel
## Orbital Sentinel AI: a flying ranged enemy.
## The animations (attack, hit, death, fly...) are in enemy_orbital_sentinel.gd.
## This script adds what makes it an enemy:
##   - health, HP bar and going back to the spawner's pool after dying
##   - floating smoothly towards a spot next to and above the player, keeping
##     its distance. It flies through platforms and pillars, but never leaves
##     the coliseum.
##   - a slow, strong attack: a plasma bolt aimed at the player.

@export_group("Stats")
@export var max_hp: int = 50
@export var projectile_damage: int = 150
## Points the player gets for destroying it.
@export var score_value: int = 150

@export_group("Flying")
## Max flying speed (pixels/second).
@export var fly_speed: float = 165.0
## How quickly it changes direction. Low = smooth, floaty movement.
@export var acceleration: float = 2.5
## Horizontal distance it tries to keep from the player.
@export var keep_distance: float = 300.0
## How far above the player it likes to float.
@export var hover_height: float = 140.0
## Other flying enemies closer than this push each other apart.
@export var personal_space: float = 90.0

@export_group("Ranged attack")
@export var projectile_scene: PackedScene = preload("res://Scenes/plasma_bolt.tscn")
@export var projectile_speed: float = 260.0
## It shoots when the player is closer than this (pixels).
@export var attack_range: float = 520.0
## Seconds between shots (it attacks slowly but hits hard).
@export var attack_cooldown: float = 2.7

@onready var hp_bar: ProgressBar = $HPBar

var hp: int = 0
var is_attacking: bool = false
var cooldown_left: float = 0.0
var body_layer: int = 0
var player: Player = null
var coliseum: Coliseum = null
## Set by the spawner that created it (stays null if placed by hand).
var spawner: Node = null


func _ready() -> void:
	add_to_group("flying_enemies")
	body_layer = collision_layer
	attack_fired.connect(_on_attack_fired)
	attack_finished.connect(_on_attack_finished)
	death_finished.connect(_on_death_finished)
	super()  # the animation setup is in enemy_orbital_sentinel.gd
	reset_enemy()


## Back to full health. The spawner calls this every time it is reused.
func reset_enemy() -> void:
	super()  # resets the animations
	hp = max_hp
	is_attacking = false
	cooldown_left = attack_cooldown / 2.0  # don't shoot the moment it appears
	velocity = Vector2.ZERO
	collision_layer = body_layer
	hp_bar.visible = true
	update_hp_bar()


func _physics_process(delta: float) -> void:
	cooldown_left -= delta

	player = Players.nearest(get_tree(), global_position) as Player
	if coliseum == null:
		coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum

	# Where it wants to be (dead or no player: just slow down and stay)
	var wanted_velocity := Vector2.ZERO
	if not is_dead and player != null and not player.is_dead:
		wanted_velocity = (get_hover_target() - global_position).limit_length(fly_speed)
		wanted_velocity += get_flock_push() * fly_speed
		set_facing_direction(1 if player.global_position.x > global_position.x else -1)
		try_to_attack()

	# Smooth, floaty movement: change velocity a little each frame
	velocity = velocity.lerp(wanted_velocity, acceleration * delta)
	move_and_slide()  # no collision mask: it goes through tiles
	keep_inside_coliseum()
	update_animation()


# ---------------------------------------------------------------------------
# Flying
# ---------------------------------------------------------------------------

## A spot "keep_distance" to the side of the player (the side it is already
## on) and "hover_height" above him.
func get_hover_target() -> Vector2:
	var side := 1.0
	if global_position.x < player.global_position.x:
		side = -1.0
	return player.global_position + Vector2(side * keep_distance, -hover_height)


## Pushes it away from other flying enemies, so they don't overlap.
func get_flock_push() -> Vector2:
	var push := Vector2.ZERO
	for other in get_tree().get_nodes_in_group("flying_enemies"):
		if other == self or not other.visible:
			continue
		var away: Vector2 = global_position - other.global_position
		var distance := away.length()
		if distance < personal_space and distance > 0:
			push += away.normalized() * (1.0 - distance / personal_space)
	return push.limit_length(1.0)


## It flies through everything, so this keeps it inside the walls.
func keep_inside_coliseum() -> void:
	if coliseum == null:
		return
	var area := coliseum.get_inner_rect()
	var margin := Vector2(32, 32)
	global_position = global_position.clamp(area.position + margin, area.end - margin)


func update_animation() -> void:
	if is_dead or is_attacking or sprite.animation == &"hit":
		return  # those animations play until they finish
	if velocity.length() > 25:
		if sprite.animation != &"fly":
			play_fly()
	elif sprite.animation != &"idle":
		play_idle()


# ---------------------------------------------------------------------------
# Attack
# ---------------------------------------------------------------------------

func try_to_attack() -> void:
	if is_attacking or cooldown_left > 0 or sprite.animation == &"hit":
		return
	if global_position.distance_to(player.global_position) > attack_range:
		return
	# Don't waste a shot into a wall or a pillar
	if coliseum != null and not coliseum.has_line_of_sight(global_position, player.global_position):
		return
	is_attacking = true
	play_attack()


## The animation script emits this on the frame the cannon fires.
func _on_attack_fired(muzzle_position: Vector2, _facing_direction: int) -> void:
	Audio.play("plasma_shot")
	var direction := Vector2(facing_direction, 0)
	if player != null:
		direction = (player.global_position - muzzle_position).normalized()
	# IMPOSSIBLE: Triple bolt, a 3-bolt spread
	var angles: Array = [0.0]
	if Difficulty.is_impossible():
		angles = [0.0, deg_to_rad(-15.0), deg_to_rad(15.0)]
	for angle in angles:
		var bolt := projectile_scene.instantiate() as Node2D
		get_tree().current_scene.add_child(bolt)
		bolt.global_position = muzzle_position
		bolt.call("launch", direction.rotated(angle), projectile_speed, projectile_damage)


func _on_attack_finished() -> void:
	is_attacking = false
	cooldown_left = attack_cooldown


# ---------------------------------------------------------------------------
# Health
# ---------------------------------------------------------------------------

func take_damage(amount: int) -> void:
	if is_dead:
		return
	hp = maxi(hp - amount, 0)
	update_hp_bar()

	if is_attacking:
		# The hit cancels the shot; wait before trying again
		is_attacking = false
		cooldown_left = attack_cooldown

	if hp == 0:
		collision_layer = 0  # the player's attacks can't hit it anymore
		hp_bar.visible = false
		play_death()
		Audio.play("enemy_death")  # quiet and limited: many can die at once
		get_tree().call_group("run", "add_score", score_value, global_position)
	else:
		Audio.play("enemy_hit")
		play_hit()


## After the explosion animation, back to the pool.
func _on_death_finished() -> void:
	await get_tree().create_timer(0.5, false).timeout
	# Level reloaded, or wiped and reused from the pool while it waited
	if not is_inside_tree() or not is_dead:
		return
	if is_instance_valid(spawner):
		spawner.call("release", self)
	else:
		queue_free()  # no spawner (placed by hand, or it was removed)


func update_hp_bar() -> void:
	hp_bar.max_value = max_hp
	hp_bar.value = hp
