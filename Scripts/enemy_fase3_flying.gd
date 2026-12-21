extends CharacterBody2D
## Phase 3 flying bug.
## Hovers above and to one side of the player with a small figure-eight
## drift, and every few seconds (with a clear line of sight) plays its attack
## and spits one projectile at the player. Fragile: a couple of hits kill it.
## Pooled by the air spawners (reset_enemy / spawner.release).

@export_group("Stats")
@export var max_hp: int = 60
@export var score_value: int = 140

@export_group("Flight")
@export var fly_speed: float = 230.0
## Where it hovers, from the player: this high above...
@export var hover_height: float = 170.0
## ...and this far to one side.
@export var hover_side: float = 260.0
## Other flyers closer than this push it away.
@export var personal_space: float = 90.0

@export_group("Shot")
@export var projectile_scene: PackedScene = preload("res://Scenes/plasma_bolt.tscn")
@export var shot_damage: int = 70
@export var shot_speed: float = 380.0
## Seconds between shots.
@export var shoot_cooldown: float = 2.0
## It only shoots at players closer than this (pixels).
@export var shoot_range: float = 620.0
## Frame of the "attack" animation where the projectile comes out.
@export var shoot_frame: int = 3
@export var shot_color: Color = Color(1.3, 0.4, 0.9)

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var muzzle: Marker2D = $Muzzle
@onready var hp_bar: ProgressBar = $HPBar

var hp: int = 60
var facing: int = 1
var is_dead: bool = false
var is_attacking: bool = false
var body_layer: int = 0
var spawner: Node = null
var player: Node2D = null
var coliseum: Coliseum = null
var muzzle_offset: float = 0.0

var side: float = 1.0
var drift: float = 0.0
var cooldown_left: float = 0.0


func _ready() -> void:
	add_to_group("enemies")
	add_to_group("flying_enemies")  # the rewind explosion hurts flyers
	body_layer = collision_layer
	muzzle_offset = muzzle.position.x
	sprite.animation_finished.connect(_on_animation_finished)
	sprite.frame_changed.connect(_on_frame_changed)
	reset_enemy()


## Back to full health. The spawner calls this every time it is reused.
func reset_enemy() -> void:
	hp = max_hp
	is_dead = false
	is_attacking = false
	side = -1.0 if randf() < 0.5 else 1.0
	drift = randf_range(0.0, TAU)
	cooldown_left = randf_range(0.8, 1.6)  # don't shoot the moment it appears
	velocity = Vector2.ZERO
	collision_layer = body_layer
	sprite.modulate = Color.WHITE
	hp_bar.visible = true
	update_hp_bar()
	sprite.play("idle")


func _physics_process(delta: float) -> void:
	if is_dead:
		velocity = velocity.lerp(Vector2(0, 220), delta * 3.0)  # drops as it dies
		move_and_slide()
		return
	cooldown_left -= delta
	player = Players.nearest(get_tree(), global_position)
	if coliseum == null:
		coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum
	if player == null or player.get("is_dead"):
		velocity = velocity.lerp(Vector2.ZERO, delta * 4.0)
		move_and_slide()
		return

	set_facing(1 if player.global_position.x >= global_position.x else -1)
	var speed_factor := 0.35 if is_attacking else 1.0  # slows down to shoot
	var target := get_hover_target() + Vector2(cos(drift) * 50.0, sin(drift * 2.0) * 26.0)
	drift += delta * 2.0
	var desired := (target - global_position).limit_length(fly_speed * speed_factor)
	desired += get_air_separation() * 140.0
	velocity = velocity.lerp(desired, minf(delta * 5.0, 1.0))
	move_and_slide()
	clamp_to_arena()

	if not is_attacking:
		sprite.play("run" if velocity.length() > 60.0 else "idle")
		if cooldown_left <= 0 and can_shoot():
			is_attacking = true
			sprite.play("attack")
			sprite.frame = 0


## Above the player, on its side; the other side (or straight above) if a
## wall or pillar is in the way.
func get_hover_target() -> Vector2:
	var at := player.global_position
	var options: Array = [
		at + Vector2(side * hover_side, -hover_height),
		at + Vector2(-side * hover_side, -hover_height),
		at + Vector2(0, -hover_height),
	]
	for spot in options:
		if coliseum == null or (not coliseum.is_solid_at(spot) and coliseum.has_line_of_sight(spot, at)):
			return spot
	return options[0]


func can_shoot() -> bool:
	if global_position.distance_to(player.global_position) > shoot_range:
		return false
	return coliseum == null or coliseum.has_line_of_sight(muzzle.global_position, player.global_position)


func shoot() -> void:
	if projectile_scene == null or player == null:
		return
	Audio.play("plasma_shot")
	var direction := (player.global_position - muzzle.global_position).normalized()
	# IMPOSSIBLE: Spread spit, 3 projectiles in a fan
	var angles: Array = [0.0]
	if Difficulty.is_impossible():
		angles = [0.0, deg_to_rad(-20.0), deg_to_rad(20.0)]
	for angle in angles:
		var shot := projectile_scene.instantiate() as Node2D
		get_tree().current_scene.add_child(shot)
		shot.global_position = muzzle.global_position
		shot.modulate = shot_color
		shot.call("launch", direction.rotated(angle), shot_speed, shot_damage)


func _on_frame_changed() -> void:
	if sprite.animation == "attack" and sprite.frame == shoot_frame and not is_dead:
		shoot()


func _on_animation_finished() -> void:
	match sprite.animation:
		"attack":
			is_attacking = false
			cooldown_left = shoot_cooldown
		"hit":
			if not is_dead:
				sprite.play("idle")
		"death":
			await get_tree().create_timer(0.4, false).timeout
			# Wiped and reused from the pool while it waited: it's alive now
			if not is_inside_tree() or not is_dead:
				return
			if is_instance_valid(spawner):
				spawner.call("release", self)
			else:
				queue_free()


func set_facing(dir: int) -> void:
	facing = dir
	sprite.flip_h = dir < 0  # the sheet looks to the right
	muzzle.position.x = absf(muzzle_offset) * dir


## Flyers push each other apart so they don't stack in one spot.
func get_air_separation() -> Vector2:
	var push := Vector2.ZERO
	for other in get_tree().get_nodes_in_group("flying_enemies"):
		if other == self or not (other is Node2D) or not other.visible or other.get("is_dead"):
			continue
		var away: Vector2 = global_position - (other as Node2D).global_position
		var distance := away.length()
		if distance > 0.01 and distance < personal_space:
			push += away / distance * (1.0 - distance / personal_space)
	return push.limit_length(1.0)


func clamp_to_arena() -> void:
	if coliseum == null:
		return
	var area := coliseum.get_inner_rect().grow(-36.0)
	global_position = global_position.clamp(area.position, area.end)


func take_damage(amount: int) -> void:
	if is_dead:
		return
	hp = maxi(hp - amount, 0)
	update_hp_bar()
	sprite.modulate = Color(1, 0.4, 0.4)
	create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.2)
	if hp == 0:
		die()
		return
	Audio.play("enemy_hit")
	if not is_attacking:  # a hit doesn't cancel a shot already started
		sprite.play("hit")


func die() -> void:
	is_dead = true
	is_attacking = false
	Audio.play("enemy_death")
	collision_layer = 0
	hp_bar.visible = false
	sprite.play("death")
	get_tree().call_group("run", "add_score", score_value, global_position)


func update_hp_bar() -> void:
	hp_bar.max_value = max_hp
	hp_bar.value = hp
