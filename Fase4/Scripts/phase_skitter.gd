extends EnemyOrbitalSentinel

@export_group("Stats")
@export var max_hp: int = 70
@export var projectile_damage: int = 55
@export var score_value: int = 220

@export_group("Flying")
@export var fly_speed: float = 210.0
@export var acceleration: float = 3.5
@export var keep_distance: float = 260.0
@export var hover_height: float = 110.0
@export var personal_space: float = 100.0

@export_group("Blink")
@export var blink_interval: float = 4.5
@export var blink_warning: float = 0.32
@export var blink_distance: float = 280.0
@export var close_blink_distance: float = 170.0
@export var blink_effect_scene: PackedScene = preload("res://Scenes/spawn_effect.tscn")

@export_group("Attack")
@export var projectile_scene: PackedScene = preload("res://Fase4/Scenes/crystal_shard.tscn")
@export var projectile_speed: float = 300.0
@export var attack_range: float = 560.0
@export var attack_cooldown: float = 2.6
@export var burst_shots: int = 3

@onready var hp_bar: ProgressBar = $HPBar

var hp: int = 0
var cooldown_left: float = 0.0
var blink_left: float = 0.0
var is_phasing: bool = false
var is_attacking: bool = false
var body_layer: int = 0
var player: Player = null
var coliseum: Coliseum = null
var spawner: Node = null


func _ready() -> void:
	add_to_group("flying_enemies")
	body_layer = collision_layer
	attack_fired.connect(_on_attack_fired)
	attack_finished.connect(_on_attack_finished)
	death_finished.connect(_on_death_finished)
	super()
	reset_enemy()


func reset_enemy() -> void:
	super()
	hp = max_hp
	cooldown_left = attack_cooldown * 0.5
	blink_left = blink_interval
	is_phasing = false
	velocity = Vector2.ZERO
	collision_layer = body_layer
	visible = true
	modulate = Color.WHITE
	hp_bar.visible = true
	update_hp_bar()


func _physics_process(delta: float) -> void:
	cooldown_left -= delta
	if not is_phasing:
		blink_left -= delta

	player = Players.nearest(get_tree(), global_position) as Player
	if coliseum == null:
		coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum

	var wanted_velocity := Vector2.ZERO
	if not is_dead and not is_phasing and player != null and not player.is_dead:
		wanted_velocity = (get_hover_target() - global_position).limit_length(fly_speed)
		wanted_velocity += get_flock_push() * fly_speed
		set_facing_direction(1 if player.global_position.x > global_position.x else -1)
		try_to_attack()
		if blink_left <= 0 or global_position.distance_to(player.global_position) < close_blink_distance:
			start_blink()

	velocity = velocity.lerp(wanted_velocity, acceleration * delta)
	move_and_slide()
	if not is_phasing:
		keep_inside_coliseum()
	update_animation()


func get_hover_target() -> Vector2:
	var side := 1.0
	if global_position.x < player.global_position.x:
		side = -1.0
	return player.global_position + Vector2(side * keep_distance, -hover_height)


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


func update_animation() -> void:
	if is_dead or is_phasing or is_attacking or sprite.animation == &"hit":
		return
	if velocity.length() > 25:
		if sprite.animation != &"fly":
			play_fly()
	elif sprite.animation != &"idle":
		play_idle()


func try_to_attack() -> void:
	if is_phasing or is_attacking or cooldown_left > 0 or sprite.animation == &"hit":
		return
	if global_position.distance_to(player.global_position) > attack_range:
		return
	if coliseum != null and not coliseum.has_line_of_sight(global_position, player.global_position):
		return
	is_attacking = true
	play_attack_burst(burst_shots, 0.12)


func start_blink() -> void:
	if is_phasing or is_dead or player == null:
		return
	is_phasing = true
	blink_left = blink_interval
	collision_layer = 0
	spawn_blink_effect(global_position)
	Audio.play("rewind")

	var fade_out := create_tween()
	fade_out.tween_property(self, "modulate:a", 0.0, blink_warning)
	await fade_out.finished
	if not is_inside_tree() or is_dead:
		return

	global_position = pick_blink_target()
	spawn_blink_effect(global_position)
	var fade_in := create_tween()
	fade_in.tween_property(self, "modulate:a", 1.0, blink_warning)
	await fade_in.finished
	if not is_inside_tree() or is_dead:
		return

	collision_layer = body_layer
	is_phasing = false
	cooldown_left = minf(cooldown_left, 0.2)


func pick_blink_target() -> Vector2:
	var side := 1.0
	if global_position.x < player.global_position.x:
		side = -1.0
	var target := player.global_position + Vector2(side * blink_distance, -hover_height)
	if coliseum == null:
		return target
	var area := coliseum.get_inner_rect()
	target = target.clamp(area.position + Vector2(60, 60), area.end - Vector2(60, 60))
	if coliseum.is_solid_at(target):
		target = player.global_position + Vector2(-side * blink_distance, -hover_height)
		target = target.clamp(area.position + Vector2(60, 60), area.end - Vector2(60, 60))
	return target


func spawn_blink_effect(where: Vector2) -> void:
	if blink_effect_scene == null:
		return
	var effect := blink_effect_scene.instantiate() as Node2D
	get_tree().current_scene.add_child(effect)
	effect.global_position = where


func _on_attack_fired(muzzle_position: Vector2, facing_direction: int) -> void:
	Audio.play("plasma_shot")
	if projectile_scene == null:
		return
	var shard := projectile_scene.instantiate() as Node2D
	get_tree().current_scene.add_child(shard)
	shard.global_position = muzzle_position
	var direction := Vector2(facing_direction, 0)
	if player != null:
		direction = (player.global_position - muzzle_position).normalized()
	direction = direction.rotated(randf_range(-0.08, 0.08))
	shard.call("launch", direction, projectile_speed, projectile_damage)


func _on_attack_finished() -> void:
	is_attacking = false
	cooldown_left = attack_cooldown


func take_damage(amount: int) -> void:
	if is_dead or is_phasing:
		return
	hp = maxi(hp - amount, 0)
	update_hp_bar()

	if is_attacking:
		is_attacking = false
		cooldown_left = attack_cooldown

	if hp == 0:
		collision_layer = 0
		hp_bar.visible = false
		play_death()
		Audio.play("enemy_death")
		get_tree().call_group("run", "add_score", score_value, global_position)
	else:
		Audio.play("enemy_hit")
		play_hit()


func _on_death_finished() -> void:
	await get_tree().create_timer(0.5).timeout
	if not is_inside_tree():
		return
	if is_instance_valid(spawner):
		spawner.call("release", self)
	else:
		queue_free()


func update_hp_bar() -> void:
	hp_bar.max_value = max_hp
	hp_bar.value = hp
