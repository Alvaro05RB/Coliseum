extends CharacterBody2D
## EnemyAdrian: melee demon.
## Chases the player across the coliseum:
##   - player HIGHER:  walks to a good spot and jumps up to a platform
##                     (platforms are one-way, so he jumps through them).
##   - player LOWER:   walks off the edge of the platform he is on.
##                     He can never go DOWN through a platform.
##   - same level:     walks to the player, jumping over pillars and gaps.
## When close enough he swings his blades. After dying he goes back to the
## pool of the spawner that created him.
##
## Origin of the scene = his feet (so spawners can place him on the floor).

const TILE_SIZE_PX := 64.0

@export_group("Stats")
@export var max_hp: int = 100
## Damage of EACH hit. The attack animation has 2 slashes: 2 x 50 = 100.
@export var damage_per_hit: int = 50
@export var speed: float = 120.0

@export_group("Jump")
## Strongest jump, same as the player (reaches 3 tiles high).
@export var jump_velocity: float = -640.0
## Extra height (pixels) above the landing spot, so his feet clear the edge.
@export var jump_margin: float = 40.0
## Smallest jump (pixels high), used to cross gaps at the same height.
@export var min_jump_height: float = 80.0
## Max horizontal speed while in the air.
@export var air_speed: float = 360.0

@export_group("AI")
## He attacks when the player is closer than this (pixels).
@export var attack_range: float = 90.0
## Max height difference (pixels) to attack.
@export var max_attack_height: float = 120.0
## Seconds to wait between attacks.
@export var attack_cooldown: float = 1.0
## Frames of the "attack" animation where a blade hits (the two slashes).
@export var attack_hit_frames: Array[int] = [2, 5]
## Seconds between path recalculations (finding a jump is a bit expensive).
@export var replan_time: float = 0.4

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var hp_bar: ProgressBar = $HPBar

var hp: int = 0
var facing: int = 1  # 1 = right, -1 = left
var is_attacking: bool = false
var is_hurt: bool = false  # playing the hit animation
var is_dead: bool = false
var cooldown_left: float = 0.0
var hitbox_offset: float = 0.0
var body_layer: int = 0

var player: Player = null
var coliseum: Coliseum = null
## Set by the spawner that created him (stays null if placed by hand).
var spawner: Node = null

# Where to steer while in the air (after a jump or walking off an edge)
var has_air_target: bool = false
var air_target_x: float = 0.0

# Plan for jumping up: [takeoff_cell, landing_cell] or []
var up_plan: Array = []
var replan_left: float = 0.0
var player_cell := Vector2i(-1, -1)  # last cell where the player was standing


func _ready() -> void:
	hitbox_offset = attack_hitbox.position.x
	body_layer = collision_layer
	sprite.animation_finished.connect(_on_animation_finished)
	sprite.frame_changed.connect(_on_frame_changed)
	reset_enemy()


## Back to full health. The spawner calls this every time he is reused.
func reset_enemy() -> void:
	hp = max_hp
	is_dead = false
	is_attacking = false
	is_hurt = false
	has_air_target = false
	cooldown_left = 0.0
	replan_left = 0.0
	up_plan = []
	velocity = Vector2.ZERO
	collision_layer = body_layer
	sprite.modulate = Color.WHITE
	hp_bar.visible = true
	update_hp_bar()
	sprite.play("idle")


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta
	cooldown_left -= delta
	replan_left -= delta

	if is_dead or is_attacking or is_hurt:
		velocity.x = 0
	elif is_on_floor():
		has_air_target = false
		think()
	else:
		steer_in_air()

	move_and_slide()
	update_animation()


# ---------------------------------------------------------------------------
# Decisions (only while standing on something)
# ---------------------------------------------------------------------------

func think() -> void:
	velocity.x = 0
	if player == null:
		player = get_tree().get_first_node_in_group("player") as Player
	if coliseum == null:
		coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum
	if player == null or player.is_dead:
		return

	# Close enough: attack
	var to_player := player.global_position.x - global_position.x
	var height_difference := absf(player.global_position.y - (global_position.y - 45))
	if absf(to_player) <= attack_range and height_difference <= max_attack_height:
		set_facing(1 if to_player > 0 else -1)
		if cooldown_left <= 0:
			start_attack()
		return

	# Without a coliseum (e.g. testing him in another scene): just walk
	if coliseum == null:
		walk_towards(player.global_position.x)
		return

	# Remember where the player stands (ignore him while he is jumping)
	if player.is_on_floor():
		player_cell = coliseum.get_standing_cell(player.get_feet_position())
	if player_cell.x == -1:
		return

	var my_cell := coliseum.get_standing_cell(global_position)
	if player_cell.y < my_cell.y:
		chase_up(my_cell)
	elif player_cell.y > my_cell.y:
		chase_down(my_cell)
	else:
		chase_same_level(my_cell)


## Player is higher: walk to the takeoff cell, then jump to the landing cell.
func chase_up(my_cell: Vector2i) -> void:
	if replan_left <= 0:
		replan_left = replan_time
		up_plan = coliseum.find_up_jump(my_cell, player_cell)

	if up_plan.is_empty():
		walk_towards(player.global_position.x)  # nothing to jump to: get closer
		return

	var takeoff: Vector2i = up_plan[0]
	var landing: Vector2i = up_plan[1]
	var takeoff_x := coliseum.cell_to_world(takeoff).x
	if absf(takeoff_x - global_position.x) <= 6:
		# Only as high as needed, so he doesn't pass through the landing
		# platform and end up on another one above it
		jump(coliseum.cell_to_world(landing).x, (takeoff.y - landing.y) * TILE_SIZE_PX)
		up_plan = []  # make a new plan after landing
		replan_left = 0
	else:
		walk_towards(takeoff_x)


## Player is lower: leave this platform by walking off one of its edges.
## (He can't drop through a platform, only walk off it.)
func chase_down(my_cell: Vector2i) -> void:
	var segment := coliseum.get_segment(my_cell)
	var dir := 0
	if player_cell.x < segment.x:
		dir = -1  # the player is past the left edge
	elif player_cell.x > segment.y:
		dir = 1   # the player is past the right edge
	elif my_cell.x - segment.x <= segment.y - my_cell.x:
		dir = -1  # the player is below the platform: use the nearest edge
	else:
		dir = 1

	# The empty cell just past that edge
	var edge_x := segment.x - 1
	if dir == 1:
		edge_x = segment.y + 1
	drop_into(Vector2i(edge_x, my_cell.y))


## Same height: walk to the player, jumping over obstacles and gaps.
func chase_same_level(my_cell: Vector2i) -> void:
	var dir := 1 if player.global_position.x > global_position.x else -1
	var next_x := my_cell.x + dir

	if coliseum.is_standable(next_x, my_cell.y):
		walk(dir)
	elif coliseum.body_fits(next_x, my_cell.y):
		# A gap: jump over it if there is ground close enough, otherwise walk off
		var landing := coliseum.find_gap_landing(my_cell, dir)
		if landing.x != -1:
			jump(coliseum.cell_to_world(landing).x, 0.0)  # same height: small hop
		else:
			drop_into(Vector2i(next_x, my_cell.y))
	else:
		# A pillar in the way: jump just high enough to get on top of it
		var obstacle_height := max_jump_tiles()
		for h in range(1, max_jump_tiles() + 1):
			if coliseum.is_standable(next_x, my_cell.y - h):
				obstacle_height = h
				break
		jump(global_position.x + dir * TILE_SIZE_PX * 2, obstacle_height * TILE_SIZE_PX)


# ---------------------------------------------------------------------------
# Movement
# ---------------------------------------------------------------------------

func walk(dir: int) -> void:
	set_facing(dir)
	velocity.x = dir * speed


func walk_towards(target_x: float) -> void:
	if absf(target_x - global_position.x) > 4:
		walk(1 if target_x > global_position.x else -1)


## Walks off an edge into "drop_cell" (the empty cell next to the platform).
## He aims for the CENTRE of that cell and keeps aiming at it while falling.
## Otherwise, with a hole only 1 tile wide, he would walk over it onto the
## next platform without ever falling (his body is almost 1 tile wide).
func drop_into(drop_cell: Vector2i) -> void:
	var drop_x := coliseum.cell_to_world(drop_cell).x
	walk_towards(drop_x)
	has_air_target = true
	air_target_x = drop_x


## Jumps towards target_x, high enough to climb "rise" pixels (plus a margin).
## Like the player's short hop: a small rise gives a small jump.
func jump(target_x: float, rise: float) -> void:
	var height := maxf(rise + jump_margin, min_jump_height)
	# Physics: to go up "height" pixels you need a speed of sqrt(2 * gravity * height)
	var speed_needed := sqrt(2.0 * get_gravity().y * height)
	velocity.y = maxf(-speed_needed, jump_velocity)  # never stronger than the max jump

	has_air_target = true
	air_target_x = target_x
	if absf(target_x - global_position.x) > 4:
		set_facing(1 if target_x > global_position.x else -1)


## How many tiles high his strongest jump reaches.
func max_jump_tiles() -> int:
	var max_height := jump_velocity * jump_velocity / (2.0 * get_gravity().y)
	return int(max_height / TILE_SIZE_PX)


## In the air: move towards the target (slowing down when close).
## Without a target he keeps the speed he had.
func steer_in_air() -> void:
	if has_air_target:
		var dx := air_target_x - global_position.x
		velocity.x = clampf(dx * 4.0, -air_speed, air_speed)


func set_facing(new_facing: int) -> void:
	facing = new_facing
	sprite.flip_h = facing < 0  # the sprite sheet looks to the right
	attack_hitbox.position.x = hitbox_offset * facing


func update_animation() -> void:
	if is_dead or is_attacking or is_hurt:
		return  # those animations play until they finish
	if not is_on_floor():
		if velocity.y < 0:
			sprite.play("jump")
		else:
			sprite.play("fall")
	elif velocity.x != 0:
		sprite.play("run")
	else:
		sprite.play("idle")


# ---------------------------------------------------------------------------
# Attack
# ---------------------------------------------------------------------------

func start_attack() -> void:
	is_attacking = true
	sprite.play("attack")
	sprite.frame = 0


func _on_frame_changed() -> void:
	if sprite.animation == "attack" and attack_hit_frames.has(sprite.frame) and not is_dead:
		for body in attack_hitbox.get_overlapping_bodies():
			if body.has_method("take_damage"):
				body.call("take_damage", damage_per_hit)


func _on_animation_finished() -> void:
	if sprite.animation == "attack":
		is_attacking = false
		cooldown_left = attack_cooldown
	elif sprite.animation == "hit":
		is_hurt = false
	elif sprite.animation == "death":
		# Leave the body on the floor for a moment, then back to the pool
		await get_tree().create_timer(1.0).timeout
		if spawner != null:
			spawner.call("release", self)
		else:
			queue_free()


# ---------------------------------------------------------------------------
# Health
# ---------------------------------------------------------------------------

func take_damage(amount: int) -> void:
	if is_dead:
		return
	hp = maxi(hp - amount, 0)
	update_hp_bar()

	# Quick red flash
	sprite.modulate = Color(1, 0.4, 0.4)
	create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.2)

	if hp == 0:
		die()
	else:
		play_hit()


## Short flinch. It interrupts his attack (so the player can stop a swing
## by hitting first), and he waits a moment before attacking again.
func play_hit() -> void:
	if is_attacking:
		cooldown_left = attack_cooldown
	is_attacking = false
	is_hurt = true
	velocity.x = 0
	sprite.play("hit")
	sprite.frame = 0


func die() -> void:
	is_dead = true
	is_attacking = false
	is_hurt = false
	collision_layer = 0  # the player's sword can't hit him anymore
	hp_bar.visible = false
	sprite.play("death")


func update_hp_bar() -> void:
	hp_bar.max_value = max_hp
	hp_bar.value = hp
