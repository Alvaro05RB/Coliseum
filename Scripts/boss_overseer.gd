extends CharacterBody2D
## THE OVERSEER - boss. The RunManager brings it in at the end of a phase
## (it is also the stand-in for phases that have no boss yet).
##
## A giant Orbital Sentinel (same animations, 4x bigger) that floats above
## the player and repeats a cycle of attacks:
##   barrage  - long charge, then a fan of plasma bolts aimed at the player
##   beams    - a red warning line where the player is, then a big beam
##   orbs     - slow homing orbs
##   overheat - dives near the floor, smoking, for a few seconds: it takes
##              extra damage and its touch doesn't hurt (the Melee window)
## Touching it the rest of the time hurts.
## Below 50% HP (phase 2) it roars, turns red and gets faster and nastier.
##
## Its HP is CALCULATED from the player's own damage (see calculate_max_hp).
## It flies through tiles (no collision mask) but stays inside the arena.

@export_group("Health")
## How long the fight should last for an average player (seconds).
@export var target_fight_time: float = 50.0
## Part of the time the player is really attacking (the rest is dodging,
## moving, waiting for an opening).
@export var attack_uptime: float = 0.35
## Never less HP than this, even if the player's damage is very low.
@export var min_hp: int = 1500
## Damage taken is multiplied by this while it is overheated.
@export var overheat_damage_multiplier: float = 1.5
@export var score_value: int = 1000

@export_group("Movement")
@export var fly_speed: float = 140.0
## How quickly it changes direction (low = heavy, floaty).
@export var acceleration: float = 1.8
## How far above the player it likes to float.
@export var hover_height: float = 220.0
## Speed (pixels/second) of its entrance from the top of the arena, so it
## comes into view quickly instead of drifting down off-screen.
@export var intro_speed: float = 650.0
## The entrance ends this close (pixels) to its hover spot, or after
## intro_max_time seconds.
@export var intro_arrive_distance: float = 80.0
@export var intro_max_time: float = 4.0

@export_group("Attacks")
@export var bolt_scene: PackedScene = preload("res://Scenes/plasma_bolt.tscn")
@export var beam_scene: PackedScene = preload("res://Scenes/boss_beam.tscn")
@export var explosion_scene: PackedScene = preload("res://Scenes/projectile_impact.tscn")
@export var bolt_damage: int = 130
@export var bolt_speed: float = 300.0
@export var orb_damage: int = 100
@export var contact_damage: int = 80
## Seconds of floating between two attacks (shorter in phase 2).
@export var hover_time: float = 1.9
## Seconds it stays overheated near the floor.
@export var overheat_time: float = 3.0

## The attacks it does, in order, again and again.
const ATTACK_CYCLE := ["barrage", "beams", "orbs", "barrage", "overheat"]
const TINT := Color(0.85, 0.65, 1.0)          # phase 1: violet
const ENRAGED_TINT := Color(1.0, 0.45, 0.4)   # phase 2: red

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var muzzle: Marker2D = $Muzzle
@onready var smoke: CPUParticles2D = $Smoke
@onready var aura: Sprite2D = $Aura

var max_hp: int = 3000
var hp: int = 3000
var phase: int = 1
## What it is doing: intro, hover, barrage, beams, orbs, overheat, dying
var state: String = "intro"
var state_time_left: float = 0.0
var attack_index: int = 0
var is_dead: bool = false  # the player's attacks check this
var contact_cooldown: float = 0.0
var slammed: bool = false
var time_alive: float = 0.0
var muzzle_offset: Vector2 = Vector2.ZERO

## Set by the RunManager before it is added (the phase's boss name, and more
## or less HP in endless mode).
var boss_name: String = "THE OVERSEER"
var hp_multiplier: float = 1.0

var player: Node2D = null
## Which player it is after (takes turns in co-op).
var targeting := BossTarget.new()
var coliseum: Coliseum = null
var boss_bar: ProgressBar = null
var boss_panel: Control = null


func _ready() -> void:
	# In this group the rewind explosion hurts it, like the other flyers
	add_to_group("flying_enemies")
	player = Players.nearest(get_tree(), global_position)
	coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum
	muzzle_offset = muzzle.position

	calculate_max_hp()
	hp = max_hp

	# Boss HP bar at the top of the screen (the RunManager hands out a free one)
	var run := get_tree().get_first_node_in_group("run")
	if run != null:
		boss_panel = run.call("claim_boss_panel", self)
	if boss_panel != null:
		boss_bar = boss_panel.get_node("Bar") as ProgressBar
	update_boss_bar()

	sprite.modulate = TINT
	sprite.animation_finished.connect(_on_animation_finished)
	sprite.frame_changed.connect(_on_frame_changed)
	sprite.play("fly")
	state = "intro"
	state_time_left = intro_max_time  # flies down into the arena first


# ---------------------------------------------------------------------------
# HP from the player's damage
# ---------------------------------------------------------------------------

## Calculated from the player's damage (see boss_hp.gd).
func calculate_max_hp() -> void:
	max_hp = BossHP.calculate(player, target_fight_time, attack_uptime, min_hp, hp_multiplier, boss_name)


# ---------------------------------------------------------------------------
# Every frame
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	time_alive += delta
	contact_cooldown -= delta
	state_time_left -= delta
	player = targeting.update(get_tree(), global_position, delta)
	if is_dead or player == null or player.get("is_dead"):
		velocity = velocity.lerp(Vector2.ZERO, 3.0 * delta)
		move_and_slide()
		return

	match state:
		"intro":
			var target := get_hover_target()
			float_towards(target, delta, intro_speed, acceleration * 2.5)
			if global_position.distance_to(target) < intro_arrive_distance or state_time_left <= 0:
				start_hover()
		"hover":
			float_towards(get_hover_target(), delta)
			if state_time_left <= 0:
				start_next_attack()
		"overheat":
			update_overheat(delta)
		_:
			# Attacking: it moves slowly so the attacks are readable
			float_towards(get_hover_target(), delta * 0.3)

	move_and_slide()  # no collision mask: it goes through tiles
	if state != "intro":
		keep_inside_coliseum()
	face_player()
	check_contact_damage()

	# Soft pulsing aura
	aura.modulate.a = 0.35 + sin(time_alive * 3.0) * 0.12


## Above the player, swaying left and right a bit.
func get_hover_target() -> Vector2:
	var sway := sin(time_alive * 0.8) * 120.0
	return player.global_position + Vector2(sway, -hover_height)


## Smooth, heavy movement: changes its velocity a little each frame.
## "speed" and "accel" default to fly_speed and acceleration.
func float_towards(target: Vector2, delta: float, speed: float = -1.0, accel: float = -1.0) -> void:
	if speed < 0.0:
		speed = fly_speed
	if accel < 0.0:
		accel = acceleration
	var wanted := (target - global_position).limit_length(speed)
	velocity = velocity.lerp(wanted, accel * delta)


func keep_inside_coliseum() -> void:
	if coliseum == null:
		return
	var area := coliseum.get_inner_rect()
	var margin := Vector2(90, 90)
	global_position = global_position.clamp(area.position + margin, area.end - margin)


func face_player() -> void:
	var dir := 1 if player.global_position.x > global_position.x else -1
	sprite.flip_h = dir < 0  # the sprite sheet looks to the right
	muzzle.position = Vector2(absf(muzzle_offset.x) * dir, muzzle_offset.y)


## Touching it hurts (except while it is overheated near the floor).
func check_contact_damage() -> void:
	if state == "overheat" or contact_cooldown > 0:
		return
	for target in Players.alive(get_tree()):
		if global_position.distance_to(target.global_position) < 75 \
				and Coliseum.reaches(self, global_position, target):
			contact_cooldown = 1.0
			target.call("take_damage", contact_damage)


# ---------------------------------------------------------------------------
# Attack cycle
# ---------------------------------------------------------------------------

func start_hover() -> void:
	state = "hover"
	state_time_left = hover_time if phase == 1 else hover_time * 0.6
	sprite.play("fly")


func start_next_attack() -> void:
	var attack: String = ATTACK_CYCLE[attack_index % ATTACK_CYCLE.size()]
	attack_index += 1
	match attack:
		"barrage":
			state = "barrage"
			Audio.play("boss_charge")
			sprite.play("boss_attack")  # long charge; fires on frame 7 (see below)
			sprite.frame = 0
		"beams":
			state = "beams"
			attack_beams()
		"orbs":
			state = "orbs"
			attack_orbs()
		"overheat":
			start_overheat()


func _on_frame_changed() -> void:
	# Frame 7 of "boss_attack" is the big muzzle flash
	if sprite.animation == "boss_attack" and sprite.frame == 7 and not is_dead:
		fire_barrage()


func _on_animation_finished() -> void:
	if sprite.animation == "boss_attack" and state == "barrage":
		start_hover()


## A fan of plasma bolts aimed at the player (wider and more in phase 2).
func fire_barrage() -> void:
	var count := 5 if phase == 1 else 8
	var spread := deg_to_rad(50.0 if phase == 1 else 80.0)
	var aim := (player.global_position - muzzle.global_position).angle()
	Audio.play("plasma_shot")
	for i in count:
		var angle := aim - spread / 2.0 + spread * float(i) / (count - 1)
		spawn_bolt(Vector2.from_angle(angle), bolt_speed, bolt_damage, false)


## Beams that strike where the player is (three at a time in phase 2).
func attack_beams() -> void:
	var offsets := [0.0] if phase == 1 else [0.0, -220.0, 220.0]
	for offset in offsets:
		spawn_beam(player.global_position.x + offset)
		if Difficulty.is_impossible() and phase == 2:
			# IMPOSSIBLE: each beam is followed by one where the player went
			get_tree().create_timer(0.4, false).timeout.connect(spawn_follow_beam)
		await get_tree().create_timer(0.35, false).timeout
		if not is_inside_tree() or is_dead:
			return
	await get_tree().create_timer(1.0, false).timeout
	if is_inside_tree() and not is_dead and state == "beams":
		start_hover()


## Slow homing orbs, one after another.
func attack_orbs() -> void:
	var count := 3 if phase == 1 else 5
	for i in count:
		sprite.play("attack")
		sprite.frame = 0
		var aim := (player.global_position - muzzle.global_position).normalized()
		spawn_bolt(aim.rotated(randf_range(-0.6, 0.6)), 190.0, orb_damage, true)
		Audio.play("plasma_shot")
		await get_tree().create_timer(0.35, false).timeout
		if not is_inside_tree() or is_dead:
			return
	if state == "orbs":
		start_hover()


func spawn_bolt(direction: Vector2, speed: float, damage: int, homing: bool) -> void:
	var bolt := bolt_scene.instantiate() as Node2D
	if homing:
		bolt.set("homing_time", 2.5)
		bolt.set("turn_speed", 2.2)
		bolt.set("lifetime", 6.0)
		bolt.modulate = Color(1.0, 0.55, 1.0)  # purple orbs
	get_tree().current_scene.add_child(bolt)
	bolt.global_position = muzzle.global_position
	bolt.call("launch", direction, speed, damage)


func spawn_follow_beam() -> void:
	if is_inside_tree() and not is_dead and is_instance_valid(player):
		spawn_beam(player.global_position.x)


func spawn_beam(x: float) -> void:
	if coliseum == null:
		return
	var area := coliseum.get_inner_rect()
	var beam := beam_scene.instantiate() as Node2D
	beam.call("setup", clampf(x, area.position.x + 40, area.end.x - 40), area.position.y, area.end.y)
	get_tree().current_scene.add_child(beam)


# ---------------------------------------------------------------------------
# Overheat (the opening for the player)
# ---------------------------------------------------------------------------

func start_overheat() -> void:
	state = "overheat"
	state_time_left = overheat_time + 1.2  # +1.2 s to get down there
	slammed = false
	smoke.emitting = true
	sprite.play("idle")


## Goes down near the floor, smokes and flashes orange, then goes back up.
func update_overheat(delta: float) -> void:
	var floor_y := global_position.y
	if coliseum != null:
		floor_y = coliseum.get_inner_rect().end.y - 110.0
	var target := Vector2(global_position.x, floor_y)
	velocity = velocity.lerp((target - global_position).limit_length(fly_speed * 2.5), 4.0 * delta)

	if not slammed and absf(global_position.y - floor_y) < 20.0:
		slammed = true
		Audio.play("boss_slam")
	# Orange flashing while it is weak
	var flash := 0.5 + 0.5 * sin(time_alive * 12.0)
	sprite.self_modulate = Color(1.0, 0.7 + 0.3 * flash, 0.4 + 0.6 * flash)

	# IMPOSSIBLE: Meltdown, it glows white just before venting a ring of bolts
	if Difficulty.is_impossible() and state_time_left < 0.45:
		sprite.self_modulate = Color(1.6, 1.6, 1.6)

	if state_time_left <= 0:
		smoke.emitting = false
		sprite.self_modulate = Color.WHITE
		if Difficulty.is_impossible():
			vent_meltdown_ring()
		start_hover()


## IMPOSSIBLE: a ring of 12 bolts when an overheat ends (step back from it).
func vent_meltdown_ring() -> void:
	Audio.play("plasma_shot")
	var offset := randf() * TAU
	for i in 12:
		spawn_bolt(Vector2.from_angle(offset + TAU * i / 12.0), bolt_speed * 0.8, bolt_damage, false)


# ---------------------------------------------------------------------------
# Health
# ---------------------------------------------------------------------------

func take_damage(amount: int) -> void:
	if is_dead or state == "intro":
		return
	var damage := amount
	if state == "overheat":
		damage = int(amount * overheat_damage_multiplier)
	hp = maxi(hp - damage, 0)
	update_boss_bar()
	Audio.play("enemy_hit")

	# Quick white flash (only when not already flashing orange)
	if state != "overheat":
		sprite.self_modulate = Color(2.0, 2.0, 2.0)
		create_tween().tween_property(sprite, "self_modulate", Color.WHITE, 0.15)

	if phase == 1 and hp <= max_hp * 0.5:
		enter_phase_two()
	if hp == 0:
		die()


## Below half HP: roars, turns red and gets faster.
func enter_phase_two() -> void:
	phase = 2
	Audio.play("boss_roar")
	sprite.modulate = ENRAGED_TINT
	aura.self_modulate = Color(1.0, 0.4, 0.4)
	fly_speed *= 1.3
	if boss_bar != null:
		boss_bar.modulate = Color(1.0, 0.55, 0.55)
	# Shake a bit
	var tween := create_tween()
	for i in 6:
		tween.tween_property(sprite, "position:x", 8.0 * (1 if i % 2 == 0 else -1), 0.05)
	tween.tween_property(sprite, "position:x", 0.0, 0.05)


func update_boss_bar() -> void:
	if boss_bar != null:
		boss_bar.max_value = max_hp
		boss_bar.value = hp


## A chain of explosions, then gone. Gives the player a lot of points.
func die() -> void:
	is_dead = true
	state = "dying"
	collision_layer = 0  # can't be hit anymore
	smoke.emitting = false
	Audio.play("boss_death")
	sprite.play("death")
	get_tree().call_group("run", "boss_defeated", score_value, global_position)

	for i in 7:
		spawn_explosion(global_position + Vector2(randf_range(-90, 90), randf_range(-70, 70)), 2.5)
		await get_tree().create_timer(0.25, false).timeout
		if not is_inside_tree():
			return
	spawn_explosion(global_position, 6.0)  # the final big one
	if boss_panel != null:
		boss_panel.create_tween().tween_property(boss_panel, "modulate:a", 0.0, 0.6)
	await get_tree().create_timer(0.6, false).timeout
	queue_free()


func _exit_tree() -> void:
	# Give the HP bar back (also when the debug skip key removes it)
	var run := get_tree().get_first_node_in_group("run") if is_inside_tree() else null
	if run != null and boss_panel != null:
		run.call("release_boss_panel", boss_panel)


func spawn_explosion(where: Vector2, size: float) -> void:
	if explosion_scene == null:
		return
	var explosion := explosion_scene.instantiate() as Node2D
	get_tree().current_scene.add_child(explosion)
	explosion.global_position = where
	explosion.modulate = Color(1.0, 0.6, 0.3)
	explosion.scale = Vector2(size, size)
