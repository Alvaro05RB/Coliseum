extends Enemy

@export_group("Shield")
@export var shield_damage_multiplier: float = 0.35
@export var guard_break_damage: int = 140
@export var guard_break_time: float = 2.2

@export_group("Slam")
@export var slam_damage: int = 120
@export var attack_range: float = 170.0
@export var max_attack_height: float = 110.0
@export var hit_frames: Array[int] = [4]
@export var shockwave_scene: PackedScene = preload("res://Fase4/Scenes/crystal_shockwave.tscn")
@export var shockwave_speed: float = 340.0
@export var shockwave_damage: int = 70

@onready var shield: Polygon2D = $Shield
@onready var attack_hitbox: Area2D = $AttackHitbox

var shield_offset: float = 0.0
var shield_home: Vector2 = Vector2.ZERO
var guard_up: bool = true
var guard_break_left: float = 0.0
var blocked_damage: int = 0
var base_speed: float = 0.0


func _ready() -> void:
	shield_offset = shield.position.x
	shield_home = shield.position
	base_speed = speed
	super()


func reset_enemy() -> void:
	super()
	guard_up = true
	guard_break_left = 0.0
	blocked_damage = 0
	speed = base_speed
	shield.visible = true
	shield.position = shield_home
	shield.rotation = 0.0
	shield.modulate = Color(0.55, 0.95, 1.0, 0.85)


func _physics_process(delta: float) -> void:
	if not guard_up:
		guard_break_left -= delta
		if guard_break_left <= 0:
			restore_guard()
	super(delta)


func think() -> void:
	if not find_player():
		return
	var to_player := player.global_position - get_body_centre()
	if absf(to_player.x) <= attack_range and absf(to_player.y) <= max_attack_height:
		face_player()
		if cooldown_left <= 0 and guard_up:
			start_attack()
		return
	move_towards_player()


func set_facing(new_facing: int) -> void:
	super(new_facing)
	shield.position.x = shield_offset * facing
	shield.scale.x = float(facing)


func is_blocking() -> bool:
	return guard_up and not is_attacking and not is_hurt


func is_hit_from_front() -> bool:
	if player == null:
		return true
	if absf(player.global_position.y - global_position.y) > 70:
		return false
	var dx := player.global_position.x - global_position.x
	return signi(dx) == facing or absf(dx) < 10


func take_damage(amount: int) -> void:
	if is_dead:
		return
	if is_blocking() and is_hit_from_front():
		var reduced := maxi(1, int(round(amount * shield_damage_multiplier)))
		blocked_damage += amount
		hp = maxi(hp - reduced, 0)
		update_hp_bar()
		Audio.play("shield_block")
		flash_shield()
		if blocked_damage >= guard_break_damage:
			break_guard()
		if hp == 0:
			die()
		return
	super(amount)


func flash_shield() -> void:
	shield.modulate = Color(1.0, 1.0, 1.0, 1.0)
	create_tween().tween_property(shield, "modulate", Color(0.55, 0.95, 1.0, 0.85), 0.25)


func break_guard() -> void:
	guard_up = false
	guard_break_left = guard_break_time
	blocked_damage = 0
	speed = base_speed * 1.2
	Audio.play("enemy_hit")
	var tween := create_tween()
	tween.tween_property(shield, "rotation", 1.1 * facing, 0.2)
	tween.parallel().tween_property(shield, "modulate:a", 0.0, 0.2)
	tween.tween_callback(shield.hide)


func restore_guard() -> void:
	guard_up = true
	speed = base_speed
	shield.show()
	shield.rotation = 0.0
	shield.modulate = Color(0.55, 0.95, 1.0, 0.85)


func on_attack_frame(frame: int) -> void:
	if not hit_frames.has(frame):
		return
	Audio.play("enemy_slash")
	for body in attack_hitbox.get_overlapping_bodies():
		if body.has_method("take_damage"):
			body.call("take_damage", slam_damage)
	spawn_shockwave(-1)
	spawn_shockwave(1)


func spawn_shockwave(dir: int) -> void:
	if shockwave_scene == null:
		return
	var wave := shockwave_scene.instantiate() as Node2D
	get_tree().current_scene.add_child(wave)
	wave.global_position = global_position + Vector2(0, -20)
	wave.call("setup", dir, shockwave_speed, shockwave_damage)
