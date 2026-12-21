extends CharacterBody2D
## EnemyAegisDrone (phase 2): flying SUPPORT drone.
## It doesn't hunt the player: it protects the other enemies.
##   1. "seek":   picks the closest ground enemy without a shield and flies
##                to a spot above him.
##   2. "cast":   stops and projects a green beam on him for a moment
##                (the warning: the shield is coming).
##   3. "guard":  the ally now has an Aegis shield (aegis_shield.gd) that
##                soaks up damage. A green tether links the drone to him while
##                it lasts. Meanwhile it takes potshots at the player.
## Killing the drone POPS every shield it made: it is the priority target.
## With no ally around it hovers near the player and shoots slow green orbs.
## Compatible with the air spawner pool (reset_enemy(), "spawner").
## It flies through platforms (no collision mask) but stays in the arena.

const SHEET := preload("res://Sprites/Phase2_Enemy3.png")
const SHIELD_SCRIPT := preload("res://Scripts/aegis_shield.gd")
const BEAM_COLOR := Color(0.35, 1.0, 0.55)

@export_group("Stats")
@export var max_hp: int = 60
@export var score_value: int = 150

@export_group("Flying")
@export var fly_speed: float = 200.0
## How quickly it changes direction (low = floaty).
@export var acceleration: float = 3.0
## How far above its ally (or the player) it hovers.
@export var hover_height: float = 150.0
## With no ally: how far to the side of the player it stays.
@export var keep_distance: float = 300.0
@export var personal_space: float = 90.0

@export_group("Shield")
## Damage the shield soaks up before breaking.
@export var shield_hp: int = 75
## Seconds the shield lasts.
@export var shield_time: float = 6.0
## Seconds of beam before the shield appears.
@export var cast_time: float = 0.7
## Seconds between two shields.
@export var shield_cooldown: float = 3.2
## It only shields allies closer than this (pixels).
@export var ally_range: float = 700.0

@export_group("Orb")
@export var orb_scene: PackedScene = preload("res://Scenes/plasma_bolt.tscn")
@export var orb_damage: int = 80
@export var orb_speed: float = 250.0
@export var orb_cooldown: float = 2.7
@export var attack_range: float = 600.0

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hp_bar: ProgressBar = $HPBar

var hp: int = 0
var is_dead: bool = false
## "seek", "cast", "guard" or "dead"
var state: String = "seek"
var state_left: float = 0.0
var shield_cd: float = 0.0
var orb_cd: float = 0.0
var ally: Node2D = null
var shields: Array = []  # shields it made that may still be up
var body_layer: int = 0
var time: float = 0.0

var player: Node2D = null
var coliseum: Coliseum = null
## Set by the spawner that created it (stays null if placed by hand).
var spawner: Node = null


func _ready() -> void:
	sprite.sprite_frames = SheetFrames.build("phase2_enemy3", SHEET, Vector2i(64, 64), {
		&"fly": [SheetFrames.row(0, 0, 5), 8.0, true],
		&"cast": [SheetFrames.row(3, 0, 5), 10.0, true],
		&"attack": [SheetFrames.row(2, 0, 5), 12.0, false],
		&"hit": [[Vector2i(3, 3), Vector2i(0, 0)], 12.0, false],
		&"death": [SheetFrames.row(4, 0, 5), 11.0, false],
	})
	add_to_group("flying_enemies")
	body_layer = collision_layer
	sprite.animation_finished.connect(_on_animation_finished)
	sprite.frame_changed.connect(_on_frame_changed)
	reset_enemy()


## Back to full health. The spawner calls this every time it is reused.
func reset_enemy() -> void:
	hp = max_hp
	is_dead = false
	state = "seek"
	state_left = 0.0
	shield_cd = 1.0
	orb_cd = 1.5
	ally = null
	shields.clear()
	velocity = Vector2.ZERO
	collision_layer = body_layer
	sprite.modulate = Color.WHITE
	hp_bar.visible = true
	update_hp_bar()
	sprite.play("fly")


func _physics_process(delta: float) -> void:
	time += delta
	state_left -= delta
	shield_cd -= delta
	orb_cd -= delta
	player = Players.nearest(get_tree(), global_position)
	if coliseum == null:
		coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum
	queue_redraw()
	if state == "dead":
		velocity = Vector2.ZERO
		return
	if player == null or player.get("is_dead"):
		velocity = velocity.lerp(Vector2.ZERO, 3.0 * delta)
		move_and_slide()
		return

	if not is_ally_ok(ally):
		ally = null
		if state != "seek":
			state = "seek"
			sprite.play("fly")

	match state:
		"seek":
			if ally == null and shield_cd <= 0:
				ally = find_ally()
			var spot := get_hover_spot()
			fly_to(spot, delta)
			if ally != null and shield_cd <= 0 and global_position.distance_to(spot) < 50.0:
				start_cast()
			else:
				try_shoot()
		"cast":
			fly_to(get_hover_spot(), delta, 0.3)
			if state_left <= 0:
				give_shield()
		"guard":
			fly_to(get_hover_spot(), delta)
			if not (ally as Enemy).has_shield():
				state = "seek"  # the shield broke or ran out
				ally = null
			else:
				try_shoot()

	move_and_slide()
	keep_inside_coliseum()


# ---------------------------------------------------------------------------
# Shield
# ---------------------------------------------------------------------------

## The closest ground enemy in the arena that has no shield yet.
func find_ally() -> Node2D:
	var best: Node2D = null
	var best_distance := ally_range
	for other in get_tree().get_nodes_in_group("enemies"):
		if not is_ally_ok(other) or (other as Enemy).has_shield():
			continue
		var distance := global_position.distance_to(other.global_position)
		if distance < best_distance:
			best_distance = distance
			best = other
	return best


func is_ally_ok(other: Node) -> bool:
	return other != null and is_instance_valid(other) and other is Enemy \
		and other.visible and not other.get("is_dead") and other.is_inside_tree()


func start_cast() -> void:
	state = "cast"
	state_left = cast_time
	sprite.play("cast")
	Audio.play("summon")


func give_shield() -> void:
	if not is_ally_ok(ally):
		state = "seek"
		return
	var old := ally.get_node_or_null("AegisShield")
	if old != null:
		old.name = "OldAegisShield"
		old.queue_free()
	var shield := Node2D.new()
	shield.set_script(SHIELD_SCRIPT)
	shield.name = "AegisShield"
	ally.add_child(shield)
	shield.call("setup", shield_hp, shield_time, 62.0, Vector2(0, -48))
	shields.append(shield)
	shield_cd = shield_cooldown
	state = "guard"
	sprite.play("fly")


## When it dies, every shield it made breaks.
func pop_shields() -> void:
	for shield in shields:
		if is_instance_valid(shield) and not shield.is_queued_for_deletion():
			shield.call("pop")
	shields.clear()


# ---------------------------------------------------------------------------
# Moving and shooting
# ---------------------------------------------------------------------------

## Above its ally, or (without one) beside and above the player.
func get_hover_spot() -> Vector2:
	var spot: Vector2
	if ally != null:
		spot = ally.global_position + Vector2(0, -hover_height)
	else:
		var side := 1.0 if global_position.x >= player.global_position.x else -1.0
		spot = player.global_position + Vector2(side * keep_distance, -hover_height)
	spot.y += sin(time * 2.2) * 12.0  # gentle bob
	if coliseum != null:
		var area := coliseum.get_inner_rect().grow(-40)
		spot = spot.clamp(area.position, area.end)
	return spot


func fly_to(spot: Vector2, delta: float, speed_factor: float = 1.0) -> void:
	var wanted := (spot - global_position).limit_length(fly_speed * speed_factor)
	wanted += get_flock_push() * fly_speed * 0.6
	velocity = velocity.lerp(wanted, acceleration * delta)
	set_facing(1 if player.global_position.x > global_position.x else -1)


func try_shoot() -> void:
	if orb_cd > 0 or sprite.animation == "attack":
		return
	if global_position.distance_to(player.global_position) > attack_range:
		return
	if coliseum != null and not coliseum.has_line_of_sight(global_position, player.global_position):
		return
	orb_cd = orb_cooldown
	sprite.play("attack")


func _on_frame_changed() -> void:
	if sprite.animation == "attack" and sprite.frame == 3 and not is_dead:
		fire_orb()


func fire_orb() -> void:
	if orb_scene == null or player == null:
		return
	Audio.play("plasma_shot")
	var orb := orb_scene.instantiate() as Node2D
	get_tree().current_scene.add_child(orb)
	orb.global_position = global_position + Vector2(24 * (-1 if sprite.flip_h else 1), 0)
	orb.modulate = Color(0.5, 1.4, 0.7)  # green plasma
	orb.call("launch", (player.global_position - orb.global_position).normalized(), orb_speed, orb_damage)


# ---------------------------------------------------------------------------
# Health
# ---------------------------------------------------------------------------

func take_damage(amount: int) -> void:
	if is_dead:
		return
	hp = maxi(hp - amount, 0)
	update_hp_bar()
	if hp == 0:
		die()
		return
	Audio.play("enemy_hit")
	sprite.modulate = Color(1, 0.4, 0.4)
	create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.2)
	# A hit knocks it back a bit
	if player != null:
		velocity += (global_position - player.global_position).normalized() * 200.0


func die() -> void:
	is_dead = true
	state = "dead"
	velocity = Vector2.ZERO
	collision_layer = 0  # the player's attacks can't hit it anymore
	hp_bar.visible = false
	sprite.modulate = Color.WHITE
	pop_shields()
	Audio.play("enemy_death")
	sprite.play("death")
	get_tree().call_group("run", "add_score", score_value, global_position)


func _on_animation_finished() -> void:
	if sprite.animation == "attack" and not is_dead:
		sprite.play("cast" if state == "cast" else "fly")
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
# Looks: the beam while casting, the tether while guarding
# ---------------------------------------------------------------------------

func _draw() -> void:
	if is_dead or not is_ally_ok(ally):
		return
	var target := to_local(ally.global_position + Vector2(0, -48))
	if state == "cast":
		var grow := 1.0 - clampf(state_left / cast_time, 0.0, 1.0)
		draw_line(Vector2.ZERO, target, Color(BEAM_COLOR, 0.35 + 0.4 * grow), 3.0 + 8.0 * grow)
		draw_line(Vector2.ZERO, target, Color(1, 1, 1, 0.6 * grow), 2.0)
	elif state == "guard":
		# Thin pulsing tether
		var alpha := 0.25 + 0.15 * sin(time * 8.0)
		var steps := 10
		for i in steps:
			if i % 2 == 0:
				draw_line(target * (float(i) / steps), target * (float(i + 1) / steps), Color(BEAM_COLOR, alpha), 2.0)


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
