class_name EnemyOrbitalSentinel
extends CharacterBody2D

signal animation_changed(anim_name: StringName)
signal attack_fired(muzzle_position: Vector2, facing_direction: int)
signal attack_finished()
signal death_finished()

@export var attack_fire_frame: int = 3
@export var boss_fire_frames: Array[int] = [7]
@export var hit_flash_duration: float = 0.14
@export var hover_bob_amplitude: float = 0.0
@export var hover_bob_speed: float = 3.0

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var muzzle: Marker2D = $Muzzle

var facing_direction: int = 1
var is_dead: bool = false

var _base_sprite_pos: Vector2 = Vector2.ZERO
var _base_muzzle_pos: Vector2 = Vector2.ZERO
var _hover_time: float = 0.0
var _attack_emitted: bool = false
var _last_boss_fire_frame: int = -1
var _hit_tween: Tween = null
var _burst_token: int = 0
var _in_burst: bool = false


func _ready() -> void:
	_base_sprite_pos = sprite.position
	_base_muzzle_pos = muzzle.position
	sprite.frame_changed.connect(_on_sprite_frame_changed)
	sprite.animation_finished.connect(_on_sprite_animation_finished)
	play_idle()


func _process(delta: float) -> void:
	if is_dead:
		sprite.position = _base_sprite_pos
		return
	if sprite.animation == &"idle":
		_hover_time += delta * hover_bob_speed
		sprite.position.y = _base_sprite_pos.y + sin(_hover_time) * hover_bob_amplitude
	else:
		sprite.position.y = lerpf(sprite.position.y, _base_sprite_pos.y, minf(1.0, delta * 12.0))


func play_anim(anim_name: StringName) -> void:
	if anim_name == &"hit":
		play_hit()
		return
	if anim_name == &"death":
		play_death()
		return
	if is_dead:
		return
	_cancel_burst()
	var resolved: StringName = &"fly" if anim_name == &"run" else anim_name
	if resolved == &"attack":
		_attack_emitted = false
	elif resolved == &"boss_attack":
		_last_boss_fire_frame = -1
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(resolved):
		if resolved == &"attack" or resolved == &"boss_attack":
			sprite.stop()
			sprite.frame = 0
		sprite.play(resolved)
		animation_changed.emit(resolved)


func play_idle() -> void:
	play_anim(&"idle")


func play_fly() -> void:
	play_anim(&"fly")


func play_run() -> void:
	play_anim(&"fly")


func play_attack() -> void:
	play_anim(&"attack")


func play_boss_attack() -> void:
	play_anim(&"boss_attack")


func play_attack_burst(shots: int = 3, shot_interval: float = 0.14) -> void:
	if is_dead or shots <= 0:
		return
	if not sprite.sprite_frames or not sprite.sprite_frames.has_animation(&"attack"):
		return
	if shots == 1:
		play_attack()
		return
	_cancel_burst()
	_burst_token += 1
	var token: int = _burst_token
	_in_burst = true
	sprite.stop()
	sprite.animation = &"attack"
	animation_changed.emit(&"attack")
	var pre_steps: Array = [[0, 0.08], [1, 0.14], [2, 0.14]]
	for step in pre_steps:
		if not _is_burst_active(token):
			return
		sprite.frame = step[0]
		await get_tree().create_timer(step[1], false).timeout
	for i in range(shots):
		if not _is_burst_active(token):
			return
		sprite.frame = attack_fire_frame
		_apply_fire_recoil()
		attack_fired.emit(muzzle.global_position, facing_direction)
		await get_tree().create_timer(0.16, false).timeout
		if i < shots - 1:
			if not _is_burst_active(token):
				return
			sprite.frame = 2
			await get_tree().create_timer(maxf(0.05, shot_interval), false).timeout
	var post_steps: Array = [[4, 0.16], [5, 0.10]]
	for step in post_steps:
		if not _is_burst_active(token):
			return
		sprite.frame = step[0]
		await get_tree().create_timer(step[1], false).timeout
	if not _is_burst_active(token):
		return
	_in_burst = false
	attack_finished.emit()
	play_idle()


func play_hit() -> void:
	if is_dead:
		return
	_cancel_burst()
	if _hit_tween and _hit_tween.is_valid():
		_hit_tween.kill()
	sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)
	sprite.position.x = _base_sprite_pos.x - float(facing_direction) * 2.5
	_hit_tween = create_tween()
	_hit_tween.tween_property(sprite, "position:x", _base_sprite_pos.x, hit_flash_duration)
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(&"hit"):
		sprite.stop()
		sprite.frame = 0
		sprite.play(&"hit")
	animation_changed.emit(&"hit")


func play_death() -> void:
	if is_dead:
		return
	_cancel_burst()
	is_dead = true
	if _hit_tween and _hit_tween.is_valid():
		_hit_tween.kill()
	sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)
	sprite.position = _base_sprite_pos
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(&"death"):
		sprite.stop()
		sprite.frame = 0
		sprite.play(&"death")
		animation_changed.emit(&"death")


func reset_enemy() -> void:
	_cancel_burst()
	is_dead = false
	visible = true
	_attack_emitted = false
	sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)
	sprite.position = _base_sprite_pos
	sprite.rotation = 0.0
	play_idle()


func set_facing_direction(dir: int) -> void:
	if dir == 0:
		return
	facing_direction = 1 if dir > 0 else -1
	sprite.flip_h = facing_direction < 0
	muzzle.position.x = absf(_base_muzzle_pos.x) * float(facing_direction)


func get_muzzle_global_position() -> Vector2:
	return muzzle.global_position


func _cancel_burst() -> void:
	_burst_token += 1
	_in_burst = false


func _is_burst_active(token: int) -> bool:
	return is_inside_tree() and not is_dead and _in_burst and _burst_token == token


func _on_sprite_frame_changed() -> void:
	if _in_burst:
		return
	if sprite.animation == &"attack" and sprite.frame == attack_fire_frame and not _attack_emitted:
		_attack_emitted = true
		_apply_fire_recoil()
		attack_fired.emit(muzzle.global_position, facing_direction)
	elif sprite.animation == &"boss_attack" and sprite.frame in boss_fire_frames and sprite.frame != _last_boss_fire_frame:
		_last_boss_fire_frame = sprite.frame
		_apply_fire_recoil()
		attack_fired.emit(muzzle.global_position, facing_direction)


func _apply_fire_recoil() -> void:
	if _hit_tween and _hit_tween.is_valid():
		_hit_tween.kill()
	sprite.position.x = _base_sprite_pos.x - float(facing_direction) * 2.0
	_hit_tween = create_tween()
	_hit_tween.tween_property(sprite, "position:x", _base_sprite_pos.x, 0.16)


func _on_sprite_animation_finished() -> void:
	if _in_burst:
		return
	if (sprite.animation == &"attack" or sprite.animation == &"boss_attack") and not is_dead:
		attack_finished.emit()
		play_idle()
	elif sprite.animation == &"hit" and not is_dead:
		play_idle()
	elif sprite.animation == &"death":
		death_finished.emit()
