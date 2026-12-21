class_name Enemy
extends CharacterBody2D
## Base script shared by all ground enemies (EnemyAdrian, EnemyLuis...).
## It has everything they do the same way:
##   - health, hit flash, hit / death animations and going back to the pool
##   - moving around the coliseum to reach the player, using the coliseum's
##     pathfinding: each step is a walk, a fall off an edge or a jump.
##     (Platforms are one-way: he jumps up through them, but can only go
##     down by walking off an edge.)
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
## Points the player gets for killing him.
@export var score_value: int = 100

@export_group("Jump")
## Strongest jump, same as the player (reaches 3 tiles high).
@export var jump_velocity: float = -640.0
## Extra height (pixels) above the landing spot, so his feet clear the edge.
@export var jump_margin: float = 40.0
## Smallest jump (pixels high), used to cross gaps at the same height.
@export var min_jump_height: float = 80.0
## Max horizontal speed while in the air.
@export var air_speed: float = 360.0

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
## Longest wait (seconds) behind an ally of the same type before walking
## past him (enemies don't collide with each other).
@export var max_wait_in_line: float = 1.0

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

# Pathfinding
var player_cell := Vector2i(-1, -1)  # last cell where the player was standing

# Reactions
var flinch_count: int = 0       # hits in a row that made him flinch
var flinch_reset_left: float = 0.0
var last_swing_seen: int = 0    # player's attack_count he already reacted to

# Crowd
var walk_dir: int = 0           # direction he chose to walk (see get_walk_dir)
var walk_frame: int = -10       # physics frame of that choice
var blocked_time: float = 0.0   # how long he has been waiting in line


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
	flinch_count = 0
	flinch_reset_left = 0.0
	walk_dir = 0
	blocked_time = 0.0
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
	flinch_reset_left -= delta
	if flinch_reset_left <= 0:
		flinch_count = 0

	if is_dead or is_hurt:
		velocity.x = 0
	elif is_attacking:
		velocity.x = get_attack_velocity_x()  # 0 unless the attack moves him
	elif is_on_floor():
		has_air_target = false
		velocity.x = 0
		if not try_dodge_player_attack():
			think()
	else:
		steer_in_air()

	# Slide away from enemies overlapping him (also while attacking), but
	# not while he walks somewhere on purpose: the push would move him off
	# his path (or his jump's takeoff) and he would keep walking back
	if is_on_floor() and not is_dead and get_attack_velocity_x() == 0.0 and get_walk_dir() == 0:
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


## Horizontal speed while attacking (most enemies stand still: 0).
## Enemies whose attack moves them (like the Ninja's dash) return it here.
func get_attack_velocity_x() -> float:
	return 0.0


# ---------------------------------------------------------------------------
# Finding the player and moving towards him
# ---------------------------------------------------------------------------

## Finds the player and the coliseum. Returns false if there is no living player.
func find_player() -> bool:
	player = Players.nearest(get_tree(), global_position) as Player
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

	# Ask the coliseum for the next step of the shortest path to the player
	var my_cell := coliseum.get_standing_cell(global_position)
	var next := coliseum.get_next_move(my_cell, player_cell)
	if next.x == -1:
		# Same cell as the player, or no path: just get closer. Close enough
		# is half his personal space, or right behind an ally already
		# waiting there, so a crowd under the player settles side by side
		# instead of shuffling against the crowd push
		var dx := player.global_position.x - global_position.x
		if absf(dx) > personal_space * 0.5 and not is_crowd_ahead(1 if dx > 0 else -1):
			walk_towards(player.global_position.x)
		return
	follow_move(my_cell, next)


## Does ONE move of the path: walk to the next cell, walk off an edge to fall
## onto it, or jump to it.
func follow_move(from: Vector2i, to: Vector2i) -> void:
	var to_x := coliseum.cell_to_world(to).x

	# 1. Walk: the cell right beside, on the same floor
	if to.y == from.y and absi(to.x - from.x) == 1 and coliseum.is_standable(to.x, to.y):
		walk_towards(to_x)
		return

	# 2. Fall: step off the edge into the cell beside, and land on "to"
	if to.y > from.y and absi(to.x - from.x) == 1 and coliseum.fall_from(to.x, from.y) == to:
		drop_into(Vector2i(to.x, from.y))
		return

	# 3. Jump: line up with the middle of this cell first (that's where the
	#    coliseum checked the jump from), then jump just as high as needed
	var takeoff_x := coliseum.cell_to_world(from).x
	if absf(takeoff_x - global_position.x) > 10:
		walk_towards(takeoff_x)
		return
	jump(to_x, (from.y - to.y) * TILE_SIZE_PX)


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


# ---------------------------------------------------------------------------
# Movement
# ---------------------------------------------------------------------------

func walk(dir: int) -> void:
	set_facing(dir)
	if is_blocked_by_ally(dir):
		blocked_time += get_physics_process_delta_time()
		if blocked_time < max_wait_in_line:
			return  # wait in line behind him
		# Waited long enough (he may be standing on the spot this one needs):
		# walk past him
	else:
		# Counts down slowly, so a block that flickers on and off still
		# reaches max_wait_in_line
		blocked_time = maxf(blocked_time - get_physics_process_delta_time() * 0.5, 0.0)
	walk_dir = dir
	walk_frame = Engine.get_physics_frames()
	velocity.x = dir * speed


## The direction he walked this physics frame or the last one (0: he
## didn't walk). Unlike velocity, the crowd push doesn't change it.
func get_walk_dir() -> int:
	return walk_dir if Engine.get_physics_frames() - walk_frame <= 1 else 0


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
## him never blocks (otherwise two of them could block each other forever);
## "walking" is the direction the ally chose (get_walk_dir), not his
## velocity, which the crowd push can turn around. He never waits longer
## than max_wait_in_line (see walk).
## Different enemy types don't block each other (an Adrian can walk past a Luis).
func is_blocked_by_ally(dir: int) -> bool:
	for other in get_tree().get_nodes_in_group("enemies"):
		if not is_active_ally(other) or other.scene_file_path != scene_file_path:
			continue
		var ally: Enemy = other
		var ahead := (ally.global_position.x - global_position.x) * dir
		var ally_coming_towards_me := ally.get_walk_dir() * dir < 0
		if is_on_my_level(ally) and ahead > 0 and ahead < personal_space * 1.5 and not ally_coming_towards_me:
			return true
	return false


## True if an ally of any type stands (not walking) right in front of him on
## his level. A little beyond personal_space, so once he stops there the
## crowd push (which ends at personal_space) doesn't move him again.
func is_crowd_ahead(dir: int) -> bool:
	for other in get_tree().get_nodes_in_group("enemies"):
		if not is_active_ally(other):
			continue
		var ally: Enemy = other
		var ahead := (ally.global_position.x - global_position.x) * dir
		if is_on_my_level(ally) and ahead >= 0 and ahead < personal_space * 1.1 and ally.get_walk_dir() == 0:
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
		# Sheets without a "fall" animation use "jump" for the whole air time
		if velocity.y < 0 or not sprite.sprite_frames.has_animation("fall"):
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
		await get_tree().create_timer(1.0, false).timeout
		# Level reloaded, or wiped and reused from the pool while it waited
		if not is_inside_tree() or not is_dead:
			return
		if is_instance_valid(spawner):
			spawner.call("release", self)
		else:
			queue_free()  # no spawner (placed by hand, or it was removed)


# ---------------------------------------------------------------------------
# Health
# ---------------------------------------------------------------------------

func take_damage(amount: int) -> void:
	if is_dead:
		return
	amount = absorb_with_shield(amount)
	if amount <= 0:
		return  # an Aegis shield took the whole hit
	hp = maxi(hp - amount, 0)
	update_hp_bar()

	# Quick red flash
	sprite.modulate = Color(1, 0.4, 0.4)
	create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.2)

	if hp == 0:
		die()
	elif flinch_count < max_flinches:
		Audio.play("enemy_hit")
		play_hit()
	# else: he has flinched too many times in a row, so this hit doesn't
	# interrupt him (he can finish his attack even if the player spams)


## Aegis shield (put on him by an Aegis Drone, phase 2): it soaks up damage
## first. Returns the damage that gets through (all of it without a shield).
func absorb_with_shield(amount: int) -> int:
	var shield := get_node_or_null("AegisShield")
	if shield == null or shield.is_queued_for_deletion():
		return amount
	return shield.call("absorb", amount)


## True if he already has a working Aegis shield.
func has_shield() -> bool:
	var shield := get_node_or_null("AegisShield")
	return shield != null and not shield.is_queued_for_deletion() and shield.call("is_active")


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
	Audio.play("enemy_death")  # quiet and limited: many can die at once
	is_attacking = false
	is_hurt = false
	collision_layer = 0  # the player's attacks can't hit him anymore
	hp_bar.visible = false
	sprite.play("death")
	# Tell the RunManager (in the "run" group) to give the player points
	get_tree().call_group("run", "add_score", score_value, global_position)


func update_hp_bar() -> void:
	hp_bar.max_value = max_hp
	hp_bar.value = hp
