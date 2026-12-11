class_name Enemy
extends CharacterBody2D
## Base script shared by all ground enemies (EnemyAdrian, EnemyLuis...).
## It has everything they do the same way:
##   - health, hit flash, hit / death animations and going back to the pool
##   - moving around the coliseum to reach the player:
##       player HIGHER:  walks to a good spot and jumps up to a platform
##                       (platforms are one-way, so he jumps through them)
##       player LOWER:   walks off the edge of the platform he is on
##                       (he can never go DOWN through a platform)
##       same level:     walks to the player, jumping over pillars and gaps
##
## Each enemy "extends Enemy" and writes its own think() (what to do each
## frame) and on_attack_frame() (what happens during its attack animation).
##
## Every enemy scene needs: an AnimatedSprite2D with the animations
## idle, run, jump, fall, attack, hit, death, and a ProgressBar called HPBar.
## Origin of the scene = the enemy's feet.

const TILE_SIZE_PX := 64.0

@export_group("Stats")
@export var max_hp: int = 100
@export var speed: float = 120.0
## Seconds to wait between attacks.
@export var attack_cooldown: float = 1.0

@export_group("Jump")
## Strongest jump, same as the player (reaches 3 tiles high).
@export var jump_velocity: float = -640.0
## Extra height (pixels) above the landing spot, so his feet clear the edge.
@export var jump_margin: float = 40.0
## Smallest jump (pixels high), used to cross gaps at the same height.
@export var min_jump_height: float = 80.0
## Max horizontal speed while in the air.
@export var air_speed: float = 360.0

@export_group("Navigation")
## Seconds between path recalculations (finding a jump is a bit expensive).
@export var replan_time: float = 0.4

@export_group("Reactions")
## How many hits in a row make him flinch. After that, hits still hurt but
## don't interrupt him (so spamming attacks can't stunlock him forever).
@export var max_flinches: int = 2
## Seconds without flinching before he can be stunned again.
@export var flinch_reset_time: float = 1.5
## Chance (0 to 1) of jumping when the player swings close to him: over the
## player to land behind him, or onto whatever is between them.
## 0 = never (ranged enemies don't want to get close).
@export var dodge_chance: float = 0.0
## He only reacts to swings closer than this (pixels).
@export var dodge_range: float = 200.0

@export_group("Crowd")
## Enemies closer than this (pixels) on the same level push each other apart.
@export var personal_space: float = 56.0
## Max speed (pixels/second) of that push.
@export var push_speed: float = 90.0

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hp_bar: ProgressBar = $HPBar

var hp: int = 0
var facing: int = 1  # 1 = right, -1 = left
var is_attacking: bool = false
var is_hurt: bool = false  # playing the hit animation
var is_dead: bool = false
var cooldown_left: float = 0.0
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

# Reactions
var flinch_count: int = 0       # hits in a row that made him flinch
var flinch_reset_left: float = 0.0
var last_swing_seen: int = 0    # player's attack_count he already reacted to


func _ready() -> void:
	add_to_group("enemies")  # so enemies can keep their distance from each other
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
	flinch_count = 0
	flinch_reset_left = 0.0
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
	flinch_reset_left -= delta
	if flinch_reset_left <= 0:
		flinch_count = 0

	if is_dead or is_attacking or is_hurt:
		velocity.x = 0
	elif is_on_floor():
		has_air_target = false
		velocity.x = 0
		if not try_dodge_player_attack():
			think()
	else:
		steer_in_air()

	# Slide away from enemies overlapping him (also while attacking)
	if is_on_floor() and not is_dead:
		velocity.x += get_crowd_push() * push_speed

	move_and_slide()
	update_animation()


# ---------------------------------------------------------------------------
# Things each enemy writes its own version of
# ---------------------------------------------------------------------------

## What to do this frame (only called while standing on something).
## By default: go towards the player.
func think() -> void:
	if find_player():
		move_towards_player()


## Called on every frame of the "attack" animation.
func on_attack_frame(_frame: int) -> void:
	pass


# ---------------------------------------------------------------------------
# Finding the player and moving towards him
# ---------------------------------------------------------------------------

## Finds the player and the coliseum. Returns false if there is no living player.
func find_player() -> bool:
	if player == null:
		player = get_tree().get_first_node_in_group("player") as Player
	if coliseum == null:
		coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum
	return player != null and not player.is_dead


## Centre of his body (his origin is at his feet).
func get_body_centre() -> Vector2:
	return global_position - Vector2(0, 45)


func face_player() -> void:
	set_facing(1 if player.global_position.x > global_position.x else -1)


func move_towards_player() -> void:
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


## Reaction to the player's sword: if the player swings close to him, he
## may ("dodge_chance") jump instead of walking into the sword:
##   1. over the player, landing behind him, or
##   2. if something solid is between them, onto it, towards the player.
## He decides once per swing. Returns true if he jumped.
func try_dodge_player_attack() -> bool:
	if dodge_chance <= 0 or not find_player() or coliseum == null:
		return false
	if not player.is_attacking or player.attack_count == last_swing_seen:
		return false
	last_swing_seen = player.attack_count  # don't roll again for this swing
	if global_position.distance_to(player.get_feet_position()) > dodge_range:
		return false
	if randf() > dodge_chance:
		return false

	var my_cell := coliseum.get_standing_cell(global_position)
	var landing := find_dodge_landing(my_cell)
	if landing.x == -1:
		return false
	jump(coliseum.cell_to_world(landing).x, (my_cell.y - landing.y) * TILE_SIZE_PX)
	return true


## Picks where to jump when dodging, from every cell he can reach with one
## move (the coliseum's get_moves: walks, falls and jumps with a clear path).
## Returns (-1, -1) if there is no good spot.
func find_dodge_landing(my_cell: Vector2i) -> Vector2i:
	var target := coliseum.get_standing_cell(player.get_feet_position())
	var my_side := signi(my_cell.x - target.x)
	if my_side == 0:
		my_side = -facing  # standing on the player: "my side" is behind me
	var wall_between := not coliseum.has_line_of_sight(get_body_centre(), player.global_position)
	var my_distance := absi(my_cell.x - target.x)

	var best := Vector2i(-1, -1)
	var best_score := 999
	for move in coliseum.get_moves(my_cell):
		var cell: Vector2i = move
		var distance := absi(cell.x - target.x)
		var score := 999
		if signi(cell.x - target.x) == -my_side and distance >= 1 and distance <= 3:
			# 1. Behind the player, close to him (best option)
			score = distance + absi(cell.y - target.y)
		elif wall_between and cell.y < my_cell.y and distance < my_distance:
			# 2. Up onto the obstacle, closer to the player
			score = 10 + distance
		if score < best_score:
			best_score = score
			best = cell
	return best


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
			# Take off from the very edge of the platform, like the player would
			var edge_x := coliseum.cell_to_world(my_cell).x + dir * 16
			if (edge_x - global_position.x) * dir > 2:
				walk(dir)  # not at the edge yet
			else:
				jump(coliseum.cell_to_world(landing).x, 0.0)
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
	if is_blocked_by_ally(dir):
		return  # wait in line behind him
	velocity.x = dir * speed


# ---------------------------------------------------------------------------
# Crowd: not standing on top of other enemies
# ---------------------------------------------------------------------------

## True if "other" is another enemy that is alive and in the arena
## (enemies waiting in a spawner's pool are hidden).
func is_active_ally(other: Node) -> bool:
	var ally := other as Enemy
	return ally != null and ally != self and ally.visible and not ally.is_dead


## True if they stand at about the same height (same floor or platform).
func is_on_my_level(other: Enemy) -> bool:
	return absf(other.global_position.y - global_position.y) < 32


## True if an enemy of the SAME type is right in front of him, standing still
## or walking the same way. Then he waits behind instead of walking into him,
## so melee enemies form a line instead of a pile. An ally walking towards
## him never blocks (otherwise two of them could block each other forever).
## Different enemy types don't block each other (an Adrian can walk past a Luis).
func is_blocked_by_ally(dir: int) -> bool:
	for other in get_tree().get_nodes_in_group("enemies"):
		if not is_active_ally(other) or other.scene_file_path != scene_file_path:
			continue
		var ally: Enemy = other
		var ahead := (ally.global_position.x - global_position.x) * dir
		var ally_coming_towards_me := ally.velocity.x * dir < 0
		if is_on_my_level(ally) and ahead > 0 and ahead < personal_space * 1.5 and not ally_coming_towards_me:
			return true
	return false


## How strongly (from -1 to 1) other enemies push him left or right.
## The closer they are, the stronger the push.
func get_crowd_push() -> float:
	var push := 0.0
	for other in get_tree().get_nodes_in_group("enemies"):
		if not is_active_ally(other):
			continue
		var ally: Enemy = other
		if not is_on_my_level(ally):
			continue
		var dx := global_position.x - ally.global_position.x
		if absf(dx) >= personal_space:
			continue
		var side := signf(dx)
		if side == 0:
			# Exactly on top of each other: use their ids to pick opposite sides
			side = 1.0 if get_instance_id() > ally.get_instance_id() else -1.0
		push += side * (1.0 - absf(dx) / personal_space)
	return clampf(push, -1.0, 1.0)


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


## Jumps towards target_x, landing "rise" pixels higher than now.
## Like the player's short hop, the jump is only as strong as needed:
##   1. high enough to climb "rise" (plus a margin), and
##   2. long enough in the air to travel the horizontal distance.
## It is never stronger than the player's jump.
func jump(target_x: float, rise: float) -> void:
	var gravity := get_gravity().y

	# 1. Height: to go up "height" pixels you need a speed of sqrt(2 * g * height)
	var height := maxf(rise + jump_margin, min_jump_height)
	var speed_for_height := sqrt(2.0 * gravity * height)

	# 2. Air time: crossing "distance" at air_speed takes distance / air_speed
	#    seconds. To land "rise" pixels higher after that time you need a
	#    speed of (rise + g * t * t / 2) / t
	var distance := absf(target_x - global_position.x)
	var time_needed := distance / (air_speed * 0.9)  # 0.9: a bit of spare time
	var speed_for_distance := 0.0
	if time_needed > 0:
		speed_for_distance = (rise + gravity * time_needed * time_needed / 2.0) / time_needed

	var jump_speed := maxf(speed_for_height, speed_for_distance)
	velocity.y = maxf(-jump_speed, jump_velocity)  # never stronger than the max jump

	has_air_target = true
	air_target_x = target_x
	if absf(target_x - global_position.x) > 4:
		set_facing(1 if target_x > global_position.x else -1)


## How many tiles high his strongest jump reaches.
func max_jump_tiles() -> int:
	var max_height := jump_velocity * jump_velocity / (2.0 * get_gravity().y)
	return int(max_height / TILE_SIZE_PX)


## In the air: move towards the target at full speed, only slowing down in
## the last few pixels so he doesn't overshoot.
## Without a target he keeps the speed he had.
func steer_in_air() -> void:
	if has_air_target:
		var dx := air_target_x - global_position.x
		velocity.x = clampf(dx * 10.0, -air_speed, air_speed)


## Turns the enemy. Enemies with hitboxes or muzzles also move them here.
func set_facing(new_facing: int) -> void:
	facing = new_facing
	sprite.flip_h = facing < 0  # the sprite sheets look to the right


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
	if sprite.animation == "attack" and not is_dead:
		on_attack_frame(sprite.frame)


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
	elif flinch_count < max_flinches:
		play_hit()
	# else: he has flinched too many times in a row, so this hit doesn't
	# interrupt him (he can finish his attack even if the player spams)


## Short flinch. It interrupts his attack (so the player can stop an attack
## by hitting first), and he waits a moment before attacking again.
func play_hit() -> void:
	flinch_count += 1
	flinch_reset_left = flinch_reset_time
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
	collision_layer = 0  # the player's attacks can't hit him anymore
	hp_bar.visible = false
	sprite.play("death")


func update_hp_bar() -> void:
	hp_bar.max_value = max_hp
	hp_bar.value = hp
