class_name Phase4EnemyBase
extends Enemy

const COL_LIGHT := Color("#DCE5F0")
const COL_BASE := Color("#94A3B8")
const COL_DARK := Color("#2B3442")
const COL_NEON := Color("#00E5FF")
const COL_CORE := Color("#D0FCFF")
const COL_ALERT := Color("#FF3B5C")

@export var show_debug_state: bool = false

@onready var visual_root: Node2D = $Visual
@onready var placeholder: Node2D = $Visual/PlaceholderVisual
@onready var state_label: Label = $StateLabel

var locked_facing: bool = false
var current_anim: String = "idle"
var flash_timer: float = 0.0
var alert_active: bool = false
var squash_scale := Vector2.ONE


func _ready() -> void:
	add_to_group("enemies")
	body_layer = collision_layer
	if sprite != null:
		sprite.animation_finished.connect(_on_animation_finished)
		sprite.frame_changed.connect(_on_frame_changed)
	reset_enemy()


func reset_enemy() -> void:
	hp = max_hp
	is_dead = false
	is_attacking = false
	is_hurt = false
	has_air_target = false
	locked_facing = false
	alert_active = false
	cooldown_left = 0.0
	flinch_count = 0
	flinch_reset_left = 0.0
	flash_timer = 0.0
	squash_scale = Vector2.ONE
	velocity = Vector2.ZERO
	collision_layer = body_layer
	if sprite != null:
		sprite.modulate = Color.WHITE
		sprite.rotation = 0.0
		sprite.speed_scale = 1.0
	if visual_root != null:
		visual_root.modulate = Color.WHITE
		visual_root.scale = Vector2.ONE
		visual_root.rotation = 0.0
	if hp_bar != null:
		hp_bar.visible = true
	if state_label != null:
		state_label.visible = show_debug_state
	update_hp_bar()
	_sync_placeholder_visibility()
	_play_anim("idle")


func set_attack_state(active: bool, lock_face: bool = true) -> void:
	is_attacking = active
	locked_facing = active and lock_face


func step_phase4_physics(delta: float, apply_gravity: bool = true, apply_crowd: bool = true) -> void:
	if apply_gravity and not is_on_floor():
		velocity += get_gravity() * delta
	cooldown_left -= delta
	flinch_reset_left -= delta
	if flinch_reset_left <= 0.0:
		flinch_count = 0
	if apply_crowd and is_on_floor() and not is_dead and not is_attacking:
		velocity.x += get_crowd_push() * push_speed


func _on_animation_finished() -> void:
	if sprite == null:
		return
	if sprite.animation == "hit":
		is_hurt = false
	elif sprite.animation == "death":
		await get_tree().create_timer(1.0).timeout
		if not is_inside_tree():
			return
		if is_instance_valid(spawner):
			spawner.call("release", self)
		else:
			queue_free()


func _has_sprite_art() -> bool:
	return sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation("idle")


func _sync_placeholder_visibility() -> void:
	var has_art := _has_sprite_art()
	if placeholder != null:
		placeholder.visible = not has_art
	if sprite != null:
		sprite.visible = has_art


func _play_anim(anim_name: String) -> void:
	current_anim = anim_name
	if _has_sprite_art():
		if placeholder != null:
			placeholder.visible = false
		sprite.visible = true
		if sprite.sprite_frames.has_animation(anim_name):
			if sprite.animation != anim_name:
				sprite.play(anim_name)
		elif anim_name == "jump" or anim_name == "fall":
			var fallback := "leap_slam" if sprite.sprite_frames.has_animation("leap_slam") else "walk"
			if sprite.sprite_frames.has_animation(fallback) and sprite.animation != fallback:
				sprite.play(fallback)
		elif anim_name == "run" and sprite.sprite_frames.has_animation("walk"):
			if sprite.animation != "walk":
				sprite.play("walk")
	else:
		if placeholder != null:
			placeholder.visible = true
			placeholder.queue_redraw()


func _set_state_label(text: String) -> void:
	if state_label != null:
		state_label.visible = show_debug_state
		if show_debug_state:
			state_label.text = text


func set_facing(new_facing: int) -> void:
	if locked_facing:
		return
	force_facing(new_facing)


func force_facing(new_facing: int) -> void:
	facing = 1 if new_facing >= 0 else -1
	if sprite != null:
		sprite.flip_h = facing < 0
	if placeholder != null:
		placeholder.scale.x = float(facing)


func update_animation() -> void:
	if is_dead or is_attacking or is_hurt:
		return
	if not is_on_floor():
		if velocity.y < 0.0:
			_play_anim("jump")
		else:
			_play_anim("fall")
	elif absf(velocity.x) > 5.0:
		_play_anim("walk")
	else:
		_play_anim("idle")


func _update_visual_fx(delta: float) -> void:
	if flash_timer > 0.0:
		flash_timer = maxf(flash_timer - delta, 0.0)
		if visual_root != null and not _has_sprite_art():
			visual_root.modulate = Color(1.0, 0.45, 0.45) if flash_timer > 0.0 else Color.WHITE
	squash_scale = squash_scale.lerp(Vector2.ONE, minf(delta * 12.0, 1.0))
	if visual_root != null:
		visual_root.scale = squash_scale


func take_damage(amount: int) -> void:
	if is_dead:
		return
	amount = absorb_with_shield(amount)  # Aegis Drone shield (endless mix)
	if amount <= 0:
		return
	hp = maxi(hp - amount, 0)
	update_hp_bar()
	flash_timer = 0.16
	if sprite != null and sprite.visible:
		sprite.modulate = Color(1.0, 0.35, 0.35)
		create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.18)
	elif visual_root != null:
		visual_root.modulate = Color(1.0, 0.45, 0.45)
	if hp == 0:
		die()
	elif flinch_count < get_effective_flinch_limit() and not _has_hyper_armor():
		Audio.play("enemy_hit")
		play_hit()
	else:
		Audio.play("enemy_hit")


func _has_hyper_armor() -> bool:
	return false


func get_effective_flinch_limit() -> int:
	var run := get_tree().get_first_node_in_group("run")
	if run != null and int(run.get("phase_index")) < 4:
		return maxi(int(ceil(float(max_flinches) * 0.5)), 1)
	return max_flinches


func play_hit() -> void:
	flinch_count += 1
	flinch_reset_left = flinch_reset_time
	if is_attacking:
		cooldown_left = attack_cooldown
	set_attack_state(false, false)
	is_hurt = true
	velocity.x = 0.0
	if _has_sprite_art() and sprite.sprite_frames.has_animation("hit"):
		sprite.play("hit")
	else:
		_end_hit_after_delay()


func _end_hit_after_delay() -> void:
	await get_tree().create_timer(0.16).timeout
	if is_inside_tree() and not is_dead:
		is_hurt = false


func die() -> void:
	is_dead = true
	Audio.play("enemy_death")
	set_attack_state(false, false)
	is_hurt = false
	collision_layer = 0
	if hp_bar != null:
		hp_bar.visible = false
	if state_label != null:
		state_label.visible = false
	get_tree().call_group("run", "add_score", score_value, global_position)
	if _has_sprite_art() and sprite.sprite_frames.has_animation("death"):
		sprite.play("death")
	else:
		_release_after_delay()


func _release_after_delay() -> void:
	var target_node: CanvasItem = sprite if _has_sprite_art() else visual_root
	if target_node != null:
		var tw := create_tween()
		tw.tween_property(target_node, "modulate:a", 0.0, 0.3)
	await get_tree().create_timer(0.35).timeout
	if not is_inside_tree():
		return
	if target_node != null:
		target_node.modulate.a = 1.0
	if is_instance_valid(spawner):
		spawner.call("release", self)
	else:
		queue_free()


func can_step_dir(dir: int) -> bool:
	if coliseum == null:
		return true
	var my_cell := coliseum.get_standing_cell(global_position)
	if my_cell.x == -1:
		return false
	return coliseum.is_standable(my_cell.x + dir, my_cell.y)


func raycast_world(from_pos: Vector2, to_pos: Vector2, mask: int = 1) -> Dictionary:
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(from_pos, to_pos, mask)
	query.exclude = [get_rid()]
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return space_state.intersect_ray(query)


func has_world_los(from_pos: Vector2, to_pos: Vector2, mask: int = 1) -> bool:
	return raycast_world(from_pos, to_pos, mask).is_empty()


func has_los_to_player(from_pos: Vector2) -> bool:
	if player == null:
		return true
	return has_world_los(from_pos, player.global_position, 1)


func trigger_camera_shake(intensity: float, duration: float) -> void:
	var cam: Camera2D = get_viewport().get_camera_2d()
	if cam == null:
		return
	if cam.has_method("add_trauma"):
		cam.call("add_trauma", clampf(intensity / 20.0, 0.05, 1.0))
	elif cam.has_method("shake"):
		cam.call("shake", intensity, duration)
	elif cam.has_method("start_shake"):
		cam.call("start_shake", intensity, duration)


func spawn_spark_burst(world_pos: Vector2, count: int, color: Color = Color("#00E5FF"), speed_range: Vector2 = Vector2(90.0, 240.0)) -> void:
	var parent_node: Node = get_tree().current_scene if get_tree() != null else get_parent()
	if parent_node == null:
		return
	var particles := CPUParticles2D.new()
	particles.global_position = world_pos
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.amount = count
	particles.lifetime = 0.24
	particles.spread = 180.0
	particles.initial_velocity_min = speed_range.x
	particles.initial_velocity_max = speed_range.y
	particles.gravity = Vector2(0.0, 380.0)
	particles.scale_amount_min = 2.0
	particles.scale_amount_max = 4.5
	particles.color = color
	particles.emitting = true
	parent_node.add_child(particles)
	particles.finished.connect(particles.queue_free)


func trigger_impact_juice(world_pos: Vector2, shake_intensity: float, shake_duration: float, spark_count: int = 8, spark_color: Color = Color("#00E5FF"), squash: Vector2 = Vector2(1.16, 0.84)) -> void:
	squash_scale = squash
	spawn_spark_burst(world_pos, spark_count, spark_color)
	if shake_intensity > 0.0:
		trigger_camera_shake(shake_intensity, shake_duration)


static func is_cut_by_sword(tree: SceneTree, point: Vector2, extra_radius: float = 36.0) -> bool:
	if tree == null:
		return false
	for node in tree.get_nodes_in_group("player"):
		var p := node as Player
		if p == null or p.is_dead or p.form != "Melee":
			continue
		var slashing := p.slash_time_left > 0.0
		var melee_dash := p.is_dashing
		if not slashing and not melee_dash:
			continue
		var center := p.global_position + (Vector2(p.facing * 48.0, 0.0) if slashing else Vector2.ZERO)
		var rad := (p.slash_radius + extra_radius) if slashing else (75.0 + extra_radius)
		if point.distance_to(center) <= rad:
			return true
	return false


static func deflect_bolt(bolt: Node2D, away_dir_x: float) -> bool:
	if bolt == null or not is_instance_valid(bolt):
		return false
	if bolt.get_meta("phase4_deflected", false):
		return false
	var hits_val = bolt.get("max_hits")
	if hits_val != null and int(hits_val) >= 999:
		return false
	bolt.set_meta("phase4_deflected", true)
	bolt.set("collision_mask", 0)
	var deg := randf_range(35.0, 75.0)
	var rad := deg_to_rad(deg)
	var sx := 1.0 if away_dir_x >= 0.0 else -1.0
	var new_dir := Vector2(sx * cos(rad), -sin(rad)).normalized()
	bolt.set("direction", new_dir)
	if bolt.has_method("update_rotation"):
		bolt.call("update_rotation")
	if bolt.has_method("show_impact"):
		bolt.call("show_impact", bolt.global_position)
	Audio.play("sword_hit")
	return true
