extends CharacterBody2D
## EnemyAegisDrone: Round 2 futuristic flying ranged artillery drone.
## Compatible with air_spawner.tscn (reset_enemy(), spawner pool, flying_enemies).
## Weaves gracefully above and beside the player and fires a 3-orb emerald
## plasma spread barrage (-14, 0, +14 degrees).

@export_group("Stats")
@export var max_hp: int = 85
@export var projectile_damage: int = 85
@export var score_value: int = 200

@export_group("Flying")
@export var fly_speed: float = 185.0
@export var acceleration: float = 3.0
@export var keep_distance: float = 320.0
@export var hover_height: float = 165.0
@export var weave_amplitude: float = 34.0
@export var weave_speed: float = 2.6
@export var personal_space: float = 95.0

@export_group("Ranged burst")
@export var projectile_scene: PackedScene = preload("res://Scenes/aegis_bolt.tscn")
@export var projectile_speed: float = 300.0
@export var spread_angle_deg: float = 14.0
@export var attack_range: float = 560.0
@export var attack_cooldown: float = 2.6
@export var attack_fire_frame: int = 3

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var muzzle: Marker2D = $Muzzle
@onready var hp_bar: ProgressBar = $HPBar

var hp: int = 0
var facing_direction: int = 1
var is_attacking: bool = false
var is_dead: bool = false
var cooldown_left: float = 0.0
var body_layer: int = 0
var player: Player = null
var coliseum: Coliseum = null
## Set by the spawner that created it (stays null if placed by hand).
var spawner: Node = null

var _base_muzzle_pos: Vector2 = Vector2.ZERO
var _attack_emitted: bool = false
var _weave_time: float = 0.0
var _hit_tween: Tween = null


func _ready() -> void:
	add_to_group("flying_enemies")
	body_layer = collision_layer
	_base_muzzle_pos = muzzle.position
	sprite.frame_changed.connect(_on_sprite_frame_changed)
	sprite.animation_finished.connect(_on_sprite_animation_finished)
	reset_enemy()


func reset_enemy() -> void:
	hp = max_hp
	is_dead = false
	is_attacking = false
	_attack_emitted = false
	cooldown_left = attack_cooldown * 0.5
	_weave_time = randf() * TAU
	velocity = Vector2.ZERO
	visible = true
	collision_layer = body_layer
	sprite.modulate = Color.WHITE
	hp_bar.visible = true
	update_hp_bar()
	sprite.play(&"idle")


func _physics_process(delta: float) -> void:
	cooldown_left -= delta
	_weave_time += delta * weave_speed

	if player == null:
		player = get_tree().get_first_node_in_group("player") as Player
	if coliseum == null:
		coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum

	var wanted_velocity := Vector2.ZERO
	if not is_dead and player != null and not player.is_dead:
		wanted_velocity = (get_hover_target() - global_position).limit_length(fly_speed)
		wanted_velocity += get_flock_push() * fly_speed
		set_facing_direction(1 if player.global_position.x > global_position.x else -1)
		try_to_attack()

	velocity = velocity.lerp(wanted_velocity, acceleration * delta)
	move_and_slide()
	keep_inside_coliseum()
	update_animation()


func get_hover_target() -> Vector2:
	var side := 1.0 if global_position.x >= player.global_position.x else -1.0
	var weave_y := sin(_weave_time) * weave_amplitude
	return player.global_position + Vector2(side * keep_distance, -hover_height + weave_y)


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
	var margin := Vector2(36, 36)
	global_position = global_position.clamp(area.position + margin, area.end - margin)


func set_facing_direction(dir: int) -> void:
	if dir == 0:
		return
	facing_direction = 1 if dir > 0 else -1
	sprite.flip_h = facing_direction < 0
	muzzle.position.x = absf(_base_muzzle_pos.x) * float(facing_direction)


func update_animation() -> void:
	if is_dead or is_attacking or sprite.animation == &"hit":
		return
	if velocity.length() > 25.0:
		if sprite.animation != &"fly":
			sprite.play(&"fly")
	elif sprite.animation != &"idle":
		sprite.play(&"idle")


func try_to_attack() -> void:
	if is_attacking or cooldown_left > 0.0 or sprite.animation == &"hit":
		return
	if global_position.distance_to(player.global_position) > attack_range:
		return
	if coliseum != null and not coliseum.has_line_of_sight(global_position, player.global_position):
		return
	is_attacking = true
	_attack_emitted = false
	sprite.stop()
	sprite.frame = 0
	sprite.play(&"attack")


func _on_sprite_frame_changed() -> void:
	if is_dead:
		return
	if sprite.animation == &"attack" and sprite.frame == attack_fire_frame and not _attack_emitted:
		_attack_emitted = true
		fire_spread_barrage()


func fire_spread_barrage() -> void:
	Audio.play("plasma_shot")
	var base_dir := Vector2(facing_direction, 0)
	if player != null:
		base_dir = (player.global_position - muzzle.global_position).normalized()

	var spread_rad := deg_to_rad(spread_angle_deg)
	for angle_offset in [-spread_rad, 0.0, spread_rad]:
		var orb := projectile_scene.instantiate() as Node2D
		get_tree().current_scene.add_child(orb)
		orb.global_position = muzzle.global_position
		orb.call("launch", base_dir.rotated(angle_offset), projectile_speed, projectile_damage)


func _on_sprite_animation_finished() -> void:
	if sprite.animation == &"attack" and not is_dead:
		is_attacking = false
		cooldown_left = attack_cooldown
		sprite.play(&"idle")
	elif sprite.animation == &"hit" and not is_dead:
		sprite.play(&"idle")
	elif sprite.animation == &"death":
		await get_tree().create_timer(0.4).timeout
		if not is_inside_tree():
			return
		if is_instance_valid(spawner):
			spawner.call("release", self)
		else:
			queue_free()


func take_damage(amount: int) -> void:
	if is_dead:
		return
	hp = maxi(hp - amount, 0)
	update_hp_bar()

	if is_attacking:
		is_attacking = false
		cooldown_left = attack_cooldown

	if hp == 0:
		is_dead = true
		collision_layer = 0
		hp_bar.visible = false
		Audio.play("explosion")
		Audio.play("enemy_death")
		sprite.stop()
		sprite.frame = 0
		sprite.play(&"death")
		get_tree().call_group("run", "add_score", score_value, global_position)
	else:
		Audio.play("enemy_hit")
		if _hit_tween and _hit_tween.is_valid():
			_hit_tween.kill()
		sprite.modulate = Color(1.0, 0.55, 0.55)
		_hit_tween = create_tween()
		_hit_tween.tween_property(sprite, "modulate", Color.WHITE, 0.16)
		sprite.stop()
		sprite.frame = 0
		sprite.play(&"hit")


func update_hp_bar() -> void:
	hp_bar.max_value = max_hp
	hp_bar.value = hp
