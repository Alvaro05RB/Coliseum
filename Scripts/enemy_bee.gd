extends CharacterBody2D
## EnemyBee (phase 5): flying kamikaze that attacks on a diagonal.
##   1. "approach": flies to a spot on a 45 degree diagonal above the player
##      (left or right, whichever has nothing solid in between).
##   2. "charge":   stops there and sparks for a moment (the warning).
##   3. "dive":     dives along the diagonal, fast, and explodes when it
##      reaches a player, hits something solid or flies too far.
## The explosion hurts every player around it, and the bee dies with it.
## If the player kills it first it still explodes, but harmlessly.
## It flies through platforms (no collision mask) but stays in the arena.

@export_group("Stats")
@export var max_hp: int = 60
## Points for killing it (none if it blows itself up).
@export var score_value: int = 140

@export_group("Flying")
@export var fly_speed: float = 230.0
## How quickly it changes direction (low = floaty).
@export var acceleration: float = 3.0
## Size of the diagonal: it waits this far left/right AND above the player.
@export var dive_distance: float = 260.0
## Other flying enemies closer than this push it away.
@export var personal_space: float = 90.0

@export_group("Dive")
@export var charge_time: float = 0.5
@export var dive_speed: float = 720.0
## The dive ends (it explodes) after this many times dive_distance.
@export var max_dive_factor: float = 2.2
## It explodes when this close (pixels) to a player.
@export var trigger_distance: float = 55.0
@export var explosion_damage: int = 200
@export var explosion_radius: float = 110.0
## Seconds after appearing before it can charge.
@export var first_attack_delay: float = 1.0

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hp_bar: ProgressBar = $HPBar

var hp: int = 0
var is_dead: bool = false
## "approach", "charge", "dive" or "dead"
var state: String = "approach"
var state_time_left: float = 0.0
var side: float = 1.0           # which side of the player it dives from
var side_check_left: float = 0.0
var dive_dir := Vector2.ZERO
var dive_travelled: float = 0.0
var body_layer: int = 0

var player: Node2D = null
var coliseum: Coliseum = null
## Set by the spawner that created it (stays null if placed by hand).
var spawner: Node = null


func _ready() -> void:
	add_to_group("flying_enemies")
	body_layer = collision_layer
	sprite.animation_finished.connect(_on_animation_finished)
	reset_enemy()


## Back to full health. The spawner calls this every time it is reused.
func reset_enemy() -> void:
	hp = max_hp
	is_dead = false
	state = "approach"
	state_time_left = first_attack_delay
	velocity = Vector2.ZERO
	collision_layer = body_layer
	sprite.modulate = Color.WHITE
	hp_bar.visible = true
	update_hp_bar()
	sprite.play("fly")




func _physics_process(delta: float) -> void:
	state_time_left -= delta
	player = Players.nearest(get_tree(), global_position)
	if coliseum == null:
		coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum
	if state == "dead":
		velocity = Vector2.ZERO
		return
	if player == null or player.get("is_dead"):
		velocity = velocity.lerp(Vector2.ZERO, 3.0 * delta)
		move_and_slide()
		return

	match state:
		"approach":
			update_approach(delta)
		"charge":
			velocity = velocity.lerp(Vector2.ZERO, 10.0 * delta)
			if state_time_left <= 0:
				start_dive()
		"dive":
			update_dive(delta)
	move_and_slide()
	if state != "dive":
		keep_inside_coliseum()


# ---------------------------------------------------------------------------
# Approach: get onto the diagonal
# ---------------------------------------------------------------------------

func update_approach(delta: float) -> void:
	side_check_left -= delta
	if side_check_left <= 0:
		side_check_left = 0.5
		choose_side()
	var spot := get_dive_spot()
	var wanted := (spot - global_position).limit_length(fly_speed)
	wanted += get_flock_push() * fly_speed * 0.6
	velocity = velocity.lerp(wanted, acceleration * delta)
	set_facing(-side)  # look at the player

	if global_position.distance_to(spot) < 40.0 and state_time_left <= 0:
		start_charge()


## The spot on the diagonal above the player, on the chosen side.
func get_dive_spot() -> Vector2:
	var spot := player.global_position + Vector2(side * dive_distance, -dive_distance)
	if coliseum != null:
		var area := coliseum.get_inner_rect().grow(-40)
		spot = spot.clamp(area.position, area.end)
	return spot


## Stays on its side, unless something solid blocks the dive from there
## and the other side is clear (or the spot is out of the arena).
func choose_side() -> void:
	side = 1.0 if global_position.x >= player.global_position.x else -1.0
	if not side_is_clear(side) and side_is_clear(-side):
		side = -side


func side_is_clear(test_side: float) -> bool:
	var spot := player.global_position + Vector2(test_side * dive_distance, -dive_distance)
	if coliseum == null:
		return true
	if not coliseum.get_inner_rect().grow(-40).has_point(spot):
		return false
	return coliseum.has_line_of_sight(spot, player.global_position)


# ---------------------------------------------------------------------------
# Charge and dive
# ---------------------------------------------------------------------------

func start_charge() -> void:
	state = "charge"
	state_time_left = charge_time
	sprite.play("charge")
	sprite.modulate = Color(1.8, 1.6, 0.6)  # flashes yellow: the warning
	create_tween().tween_property(sprite, "modulate", Color.WHITE, charge_time)
	Audio.play("boss_charge")


func start_dive() -> void:
	state = "dive"
	# Straight down the diagonal, towards the side the player is on
	dive_dir = Vector2(-side, 1.0).normalized()
	dive_travelled = 0.0
	set_facing(int(signf(dive_dir.x)))
	sprite.play("dive")
	Audio.play("dash")


func update_dive(delta: float) -> void:
	velocity = dive_dir * dive_speed
	dive_travelled += dive_speed * delta

	var reached_player := false
	for target in Players.alive(get_tree()):
		if global_position.distance_to(target.global_position) <= trigger_distance:
			reached_player = true
	var hit_wall := coliseum != null and coliseum.is_solid_at(global_position + dive_dir * 20.0)
	var outside := coliseum != null and not coliseum.get_inner_rect().has_point(global_position)
	if reached_player or hit_wall or outside or dive_travelled >= dive_distance * max_dive_factor:
		explode(true)


# ---------------------------------------------------------------------------
# Explosion and health
# ---------------------------------------------------------------------------

## The bee dies in an explosion. "harmful" = it hurts the players around.
func explode(harmful: bool) -> void:
	if is_dead:
		return
	is_dead = true
	state = "dead"
	velocity = Vector2.ZERO
	collision_layer = 0  # the player's attacks can't hit it anymore
	hp_bar.visible = false
	sprite.modulate = Color.WHITE
	sprite.play("death")  # the death animation IS the explosion
	Audio.play("explosion")
	if harmful:
		for target in Players.alive(get_tree()):
			if global_position.distance_to(target.global_position) <= explosion_radius \
					and Coliseum.reaches(self, global_position, target):
				target.call("take_damage", explosion_damage)
		if Difficulty.is_impossible():
			throw_shrapnel()


## IMPOSSIBLE: Shrapnel. A real explosion also throws 4 bolts in an X.
const SHRAPNEL_SCENE := preload("res://Scenes/plasma_bolt.tscn")

func throw_shrapnel() -> void:
	for i in 4:
		var bolt := SHRAPNEL_SCENE.instantiate() as Node2D
		bolt.modulate = Color(1.4, 1.1, 0.3)
		get_tree().current_scene.add_child(bolt)
		bolt.global_position = global_position
		bolt.call("launch", Vector2.from_angle(PI / 4.0 + i * PI / 2.0), 340.0, 60)


func take_damage(amount: int) -> void:
	if is_dead:
		return
	hp = maxi(hp - amount, 0)
	update_hp_bar()
	if hp == 0:
		Audio.play("enemy_death")
		get_tree().call_group("run", "add_score", score_value, global_position)
		explode(false)
		return
	Audio.play("enemy_hit")
	sprite.modulate = Color(1, 0.4, 0.4)
	create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.2)
	# A hit while flying around knocks it back a bit (not during the dive)
	if state == "approach" and player != null:
		velocity += (global_position - player.global_position).normalized() * 250.0
		sprite.play("hit")


func _on_animation_finished() -> void:
	if sprite.animation == "hit" and state == "approach":
		sprite.play("fly")
	elif sprite.animation == "death":
		await get_tree().create_timer(0.2, false).timeout
		# Level reloaded, or wiped and reused from the pool while it waited
		if not is_inside_tree() or not is_dead:
			return
		if is_instance_valid(spawner):
			spawner.call("release", self)
		else:
			queue_free()


func update_hp_bar() -> void:
	hp_bar.max_value = max_hp
	hp_bar.value = hp


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func set_facing(dir: int) -> void:
	if dir != 0:
		sprite.flip_h = dir < 0  # the sprite sheet looks to the right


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


func keep_inside_coliseum() -> void:
	if coliseum == null:
		return
	var area := coliseum.get_inner_rect()
	var margin := Vector2(32, 32)
	global_position = global_position.clamp(area.position + margin, area.end - margin)
