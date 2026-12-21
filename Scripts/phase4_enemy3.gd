extends CharacterBody2D

const HELIX_SHOT_SCRIPT := preload("res://Scripts/phase4_helix_shot.gd")
const IMPACT_SCENE := preload("res://Scenes/projectile_impact.tscn")

const COL_LIGHT := Color("#DCE5F0")
const COL_BASE := Color("#94A3B8")
const COL_DARK := Color("#2B3442")
const COL_NEON := Color("#00E5FF")
const COL_CORE := Color("#D0FCFF")
const COL_ALERT := Color("#FF3B5C")

enum State { HOVER, EVADE, WINDUP, SHOOT }

@export_group("Stats")
@export var max_hp: int = 55
@export var score_value: int = 140
@export var show_debug_state: bool = false

@export_group("Flight & Combat")
@export var fly_speed: float = 250.0
@export var patrol_height: float = 150.0
@export var preferred_dist_x: float = 240.0
@export var personal_space: float = 90.0
@export var evade_speed: float = 560.0
@export var evade_time: float = 0.20
@export var evade_cooldown: float = 1.6
@export var shoot_cooldown: float = 2.55
@export var windup_time: float = 0.40
@export var shot_speed: float = 310.0
@export var shot_damage: int = 65

@onready var visual_root: Node2D = $Visual
@onready var placeholder: Node2D = $Visual/PlaceholderVisual
@onready var sprite: AnimatedSprite2D = $Visual/AnimatedSprite2D
@onready var muzzle: Marker2D = $Muzzle
@onready var hp_bar: ProgressBar = $HPBar
@onready var state_label: Label = $StateLabel

var hp: int = 55
var facing: int = 1
var preferred_side: float = 1.0
var orbit_phase: float = 0.0
var locked_facing: bool = false
var is_dead: bool = false
var body_layer: int = 0
var spawner: Node = null
var player: Player = null
var coliseum: Coliseum = null

var state: State = State.HOVER
var state_timer: float = 0.0
var shoot_cd_left: float = 0.6
var evade_cd_left: float = 0.0
var evade_dir := Vector2.RIGHT
var afterimage_timer: float = 0.0
var aim_dir := Vector2.RIGHT
var flash_timer: float = 0.0
var current_anim: String = "hover"


func _ready() -> void:
	add_to_group("enemies")
	add_to_group("flying_enemies")
	body_layer = collision_layer
	if placeholder != null:
		placeholder.draw.connect(_draw_placeholder)
	if sprite != null:
		sprite.animation_finished.connect(_on_sprite_animation_finished)
	reset_enemy()


func reset_enemy() -> void:
	hp = max_hp
	is_dead = false
	locked_facing = false
	state = State.HOVER
	state_timer = 0.0
	preferred_side = -1.0 if randf() < 0.5 else 1.0
	orbit_phase = randf_range(0.0, TAU)
	shoot_cd_left = randf_range(0.45, 0.85)
	evade_cd_left = 0.0
	flash_timer = 0.0
	velocity = Vector2.ZERO
	collision_layer = body_layer
	if visual_root != null:
		visual_root.modulate = Color.WHITE
		visual_root.rotation = 0.0
	if hp_bar != null:
		hp_bar.visible = true
	if state_label != null:
		state_label.visible = show_debug_state
		state_label.text = "HOVER"
	update_hp_bar()
	_play_anim("hover")


func _has_sprite_art() -> bool:
	return sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation("hover")


func _play_anim(anim_name: String) -> void:
	current_anim = anim_name
	if _has_sprite_art():
		placeholder.visible = false
		sprite.visible = true
		if sprite.sprite_frames.has_animation(anim_name) and sprite.animation != anim_name:
			sprite.play(anim_name)
	else:
		placeholder.visible = true
		sprite.visible = false
		placeholder.queue_redraw()


func _set_state_label(text: String) -> void:
	if state_label != null:
		state_label.visible = show_debug_state
		if show_debug_state:
			state_label.text = text


func _raycast_world(from_pos: Vector2, to_pos: Vector2, mask: int = 1) -> Dictionary:
	var space_state := get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(from_pos, to_pos, mask)
	query.exclude = [get_rid()]
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return space_state.intersect_ray(query)


func _has_world_los(from_pos: Vector2, to_pos: Vector2, mask: int = 1) -> bool:
	return _raycast_world(from_pos, to_pos, mask).is_empty()


func _spawn_spark_burst(world_pos: Vector2, count: int, color: Color = COL_NEON) -> void:
	var parent_node := get_tree().current_scene
	if parent_node == null:
		return
	var p := CPUParticles2D.new()
	p.global_position = world_pos
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = count
	p.lifetime = 0.24
	p.spread = 180.0
	p.initial_velocity_min = 90.0
	p.initial_velocity_max = 240.0
	p.gravity = Vector2(0.0, 320.0)
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.5
	p.color = color
	p.emitting = true
	parent_node.add_child(p)
	p.finished.connect(p.queue_free)


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	shoot_cd_left = maxf(shoot_cd_left - delta, 0.0)
	evade_cd_left = maxf(evade_cd_left - delta, 0.0)
	if flash_timer > 0.0:
		flash_timer = maxf(flash_timer - delta, 0.0)
		visual_root.modulate = Color(1.0, 0.4, 0.4) if flash_timer > 0.0 else Color.WHITE

	player = Players.nearest(get_tree(), global_position) as Player
	if coliseum == null:
		coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum

	if state == State.HOVER and evade_cd_left <= 0.0:
		_check_incoming_bolts()

	match state:
		State.HOVER:
			_process_hover(delta)
		State.EVADE:
			_process_evade(delta)
		State.WINDUP:
			_process_windup(delta)
		State.SHOOT:
			_process_shoot(delta)

	_clamp_to_arena()
	move_and_slide()
	if player != null and not player.is_dead:
		var aim_vec := player.global_position - global_position
		var pitch := atan2(aim_vec.y, maxf(absf(aim_vec.x), 32.0))
		visual_root.rotation = clampf(pitch, deg_to_rad(-20.0), deg_to_rad(35.0)) * float(facing)
	else:
		visual_root.rotation = clampf(velocity.x * 0.0014, deg_to_rad(-20.0), deg_to_rad(20.0))
	if muzzle != null:
		muzzle.position.x = 32.0 * facing
	queue_redraw()
	if placeholder.visible:
		placeholder.queue_redraw()


func _resolve_valid_hover_target(player_pos: Vector2, pref_side: float) -> Vector2:
	var candidates: Array[Vector2] = [
		player_pos + Vector2(pref_side * preferred_dist_x, -patrol_height),
		player_pos + Vector2(-pref_side * preferred_dist_x, -patrol_height),
		player_pos + Vector2(0.0, -patrol_height),
		player_pos + Vector2(pref_side * 140.0, -96.0),
	]
	for c in candidates:
		var solid := coliseum != null and coliseum.is_solid_at(c)
		if not solid and _has_world_los(c, player_pos, 1):
			return c
	var fallback: Vector2 = candidates[0]
	var hit := _raycast_world(player_pos, fallback, 1)
	if not hit.is_empty():
		return hit.position + hit.normal * 40.0
	return fallback


func _process_hover(delta: float) -> void:
	locked_facing = false
	if player == null or player.is_dead:
		velocity = velocity.lerp(Vector2.ZERO, delta * 4.0)
		return
	var dx := player.global_position.x - global_position.x
	facing = 1 if dx >= 0.0 else -1
	placeholder.scale.x = float(facing)
	sprite.flip_h = facing < 0

	var base_target := _resolve_valid_hover_target(player.global_position, preferred_side)
	orbit_phase += delta * 2.2
	var orbit_offset := Vector2(cos(orbit_phase) * 56.0, sin(orbit_phase * 2.0) * 30.0)
	var dynamic_target := base_target + orbit_offset
	if coliseum != null and coliseum.is_solid_at(dynamic_target):
		dynamic_target = base_target
	var desired := (dynamic_target - global_position).limit_length(fly_speed)
	desired += _get_air_separation() * 140.0
	velocity = velocity.lerp(desired, minf(delta * 5.0, 1.0))

	if shoot_cd_left <= 0.0 and global_position.distance_to(player.global_position) < 640.0:
		var m_pos := muzzle.global_position
		var in_solid := coliseum != null and coliseum.is_solid_at(m_pos)
		if not in_solid and _has_world_los(m_pos, player.global_position, 1):
			state = State.WINDUP
			state_timer = windup_time
			locked_facing = true
			aim_dir = (player.global_position - m_pos).normalized()
			_set_state_label("WINDUP")
			Audio.play("boss_charge")
			_play_anim("windup")
		else:
			preferred_side = -preferred_side


func _check_incoming_bolts() -> void:
	if player == null or player.is_dead:
		return
	for node in get_tree().get_nodes_in_group("projectiles"):
		var proj := node as Node2D
		if proj == null or proj.is_queued_for_deletion():
			continue
		var mask_val = proj.get("collision_mask")
		if mask_val == null or (int(mask_val) & 4) == 0:
			continue
		var to_me := global_position - proj.global_position
		if to_me.length() > 165.0:
			continue
		var dir_val = proj.get("direction")
		if dir_val is Vector2 and dir_val.dot(to_me.normalized()) > 0.65:
			var cand_a := Vector2(-dir_val.y, dir_val.x).normalized()
			var cand_b := -cand_a
			var best_dir := Vector2.ZERO
			var best_score := -999.0
			var cur_dist := global_position.distance_to(player.global_position)
			for cand in [cand_a, cand_b]:
				if coliseum != null and coliseum.is_solid_at(global_position + cand * 48.0):
					continue
				var hit := _raycast_world(global_position, global_position + cand * 115.0, 1)
				if not hit.is_empty() and global_position.distance_to(hit.position) < 52.0:
					continue
				var score := 0.0
				if hit.is_empty():
					score += 2.0
				if (global_position + cand * 80.0).distance_to(player.global_position) > cur_dist:
					score += 1.0
				if score > best_score:
					best_score = score
					best_dir = cand
			if best_dir != Vector2.ZERO:
				evade_dir = best_dir
				state = State.EVADE
				state_timer = evade_time
				evade_cd_left = evade_cooldown
				afterimage_timer = 0.0
				_set_state_label("EVADE")
				Audio.play("dash")
				return


func _process_evade(delta: float) -> void:
	velocity = evade_dir * evade_speed
	state_timer -= delta
	afterimage_timer -= delta
	if afterimage_timer <= 0.0:
		afterimage_timer = 0.06
		_spawn_afterimage()
	if state_timer <= 0.0:
		shoot_cd_left = minf(shoot_cd_left, 0.85)
		state = State.HOVER
		_set_state_label("HOVER")
		_play_anim("hover")


func _process_windup(delta: float) -> void:
	velocity = velocity.lerp(Vector2.ZERO, delta * 8.0)
	state_timer -= delta
	if state_timer <= 0.0:
		_fire_helix_pair()
		if Difficulty.is_impossible():
			_fire_second_helix()
		state = State.SHOOT
		state_timer = 0.20
		_set_state_label("SHOOT")
		_play_anim("shoot")


func _process_shoot(delta: float) -> void:
	velocity = velocity.lerp(Vector2.ZERO, delta * 6.0)
	state_timer -= delta
	if state_timer <= 0.0:
		locked_facing = false
		shoot_cd_left = shoot_cooldown
		state = State.HOVER
		_set_state_label("HOVER")
		_play_anim("hover")


func _fire_helix_pair() -> void:
	Audio.play("bolt_shoot")
	for sign_val in [-1.0, 1.0]:
		var shot := Area2D.new()
		shot.set_script(HELIX_SHOT_SCRIPT)
		get_tree().current_scene.add_child(shot)
		shot.call("launch", muzzle.global_position, aim_dir, sign_val, shot_speed, shot_damage)


func _get_air_separation() -> Vector2:
	var push := Vector2.ZERO
	for other in get_tree().get_nodes_in_group("flying_enemies"):
		if other == self or not (other is Node2D):
			continue
		var n := other as Node2D
		if not n.visible or n.get("is_dead"):
			continue
		var diff := global_position - n.global_position
		var d := diff.length()
		if d > 0.01 and d < personal_space:
			push += diff.normalized() * (1.0 - d / personal_space)
	return push.limit_length(1.0)


func _clamp_to_arena() -> void:
	if coliseum == null:
		return
	var r := coliseum.get_inner_rect().grow(-36.0)
	global_position.x = clampf(global_position.x, r.position.x, r.end.x)
	global_position.y = clampf(global_position.y, r.position.y, r.end.y)


func _spawn_afterimage() -> void:
	if sprite != null and sprite.visible and sprite.sprite_frames != null:
		var g := Sprite2D.new()
		g.texture = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
		g.flip_h = sprite.flip_h
		g.scale = sprite.scale
		g.global_position = sprite.global_position
		g.rotation = visual_root.rotation
		g.modulate = Color(0, 0.898, 1, 0.45)
		get_tree().current_scene.add_child(g)
		var tw_s := g.create_tween()
		tw_s.tween_property(g, "modulate:a", 0.0, 0.2)
		tw_s.tween_callback(g.queue_free)
		return
	var ghost := Polygon2D.new()
	ghost.polygon = PackedVector2Array([
		Vector2(24, 0), Vector2(0, -18), Vector2(-22, 0), Vector2(0, 18)
	])
	ghost.color = Color(0, 0.898, 1, 0.45)
	ghost.global_position = global_position
	ghost.rotation = visual_root.rotation
	get_tree().current_scene.add_child(ghost)
	var tw := ghost.create_tween()
	tw.tween_property(ghost, "modulate:a", 0.0, 0.2)
	tw.tween_callback(ghost.queue_free)


func take_damage(amount: int) -> void:
	if is_dead:
		return
	hp = maxi(hp - amount, 0)
	update_hp_bar()
	flash_timer = 0.16
	visual_root.modulate = Color(1.0, 0.4, 0.4)
	if hp == 0:
		die()
	else:
		Audio.play("enemy_hit")
		if _has_sprite_art() and sprite.sprite_frames.has_animation("hit") and state != State.WINDUP:
			sprite.play("hit")


func _on_sprite_animation_finished() -> void:
	if not is_dead and sprite != null and sprite.animation == "hit":
		_play_anim("hover")


func die() -> void:
	is_dead = true
	Audio.play("enemy_death")
	collision_layer = 0
	hp_bar.visible = false
	state_label.visible = false
	visual_root.modulate = Color(1.8, 1.8, 1.8)
	get_tree().call_group("run", "add_score", score_value, global_position)
	_spawn_spark_burst(global_position, 8, COL_NEON)
	if IMPACT_SCENE != null:
		var fx := IMPACT_SCENE.instantiate() as Node2D
		get_tree().current_scene.add_child(fx)
		fx.global_position = global_position
		fx.scale = Vector2(1.8, 1.8)
		fx.modulate = COL_NEON
	if _has_sprite_art() and sprite.sprite_frames.has_animation("death"):
		sprite.play("death")
	_release_after_delay()


func _release_after_delay() -> void:
	var tw := create_tween()
	tw.tween_property(visual_root, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.08)
	tw.tween_property(visual_root, "modulate:a", 0.0, 0.24)
	await get_tree().create_timer(0.35, false).timeout
	if not is_inside_tree():
		return
	visual_root.modulate = Color.WHITE
	if not is_dead:
		return  # wiped and reused from the pool while it waited
	if is_instance_valid(spawner):
		spawner.call("release", self)
	else:
		queue_free()


func update_hp_bar() -> void:
	if hp_bar != null:
		hp_bar.max_value = max_hp
		hp_bar.value = hp


func _draw() -> void:
	if state == State.WINDUP:
		var t := clampf(state_timer / maxf(windup_time, 0.01), 0.0, 1.0)
		var core := muzzle.position
		var p_top := core + Vector2(facing * 12.0 * t, -20.0 * t)
		var p_bot := core + Vector2(facing * 12.0 * t, 20.0 * t)
		var col := COL_NEON.lerp(COL_CORE, 1.0 - t)
		draw_circle(p_top, 4.5, col)
		draw_circle(p_bot, 4.5, col)
		draw_circle(core, 3.0 + (1.0 - t) * 5.0, Color(COL_ALERT.r, COL_ALERT.g, COL_ALERT.b, 0.85))


func _draw_placeholder() -> void:
	var wing_pts_top := PackedVector2Array([Vector2(-6, -12), Vector2(-26, -26), Vector2(-14, -4)])
	var wing_pts_bot := PackedVector2Array([Vector2(-6, 12), Vector2(-26, 26), Vector2(-14, 4)])
	placeholder.draw_colored_polygon(wing_pts_top, COL_DARK)
	placeholder.draw_colored_polygon(wing_pts_bot, COL_DARK)
	var body_pts := PackedVector2Array([Vector2(26, 0), Vector2(0, -18), Vector2(-20, 0), Vector2(0, 18)])
	placeholder.draw_colored_polygon(body_pts, COL_BASE)
	var inner_pts := PackedVector2Array([Vector2(18, 0), Vector2(0, -10), Vector2(-10, 0), Vector2(0, 10)])
	placeholder.draw_colored_polygon(inner_pts, COL_LIGHT)
	var core_col := COL_ALERT if state == State.WINDUP else COL_NEON
	placeholder.draw_circle(Vector2(6, 0), 7.5, core_col)
	placeholder.draw_circle(Vector2(6, 0), 3.5, COL_CORE)


## IMPOSSIBLE: Double helix. A second pair 0.25 s after the first.
func _fire_second_helix() -> void:
	await get_tree().create_timer(0.25, false).timeout
	if is_inside_tree() and visible and not is_dead:
		_fire_helix_pair()
