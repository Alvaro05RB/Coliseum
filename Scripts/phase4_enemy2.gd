extends Phase4EnemyBase

enum State { REPOSITION, AIM_TRACK, AIM_LOCK, FIRE_RECOIL, EVADE_ROLL, POST_ROLL, CALL_DRONE }

const SNIPER_SHOT_SCRIPT := preload("res://Scripts/phase4_sniper_shot.gd")
const MISSILE_DRONE_SCRIPT := preload("res://Scripts/phase4_missile_drone.gd")

@export_group("Tactical Sniper")
@export var min_range: float = 240.0
@export var max_range: float = 480.0
@export var close_roll_range: float = 190.0
@export var aim_track_time: float = 0.65
@export var aim_lock_time: float = 0.25
@export var fire_anim_hold: float = 0.18
@export var shot_cooldown: float = 1.60
@export var shot_speed: float = 540.0
@export var shot_damage: int = 80
@export var shot_bounces: int = 1
@export var roll_speed: float = 360.0
@export var roll_time_min: float = 0.46
@export var roll_time_max: float = 0.68
@export var post_roll_pause: float = 0.30
@export var roll_cooldown: float = 3.2
@export var drone_chance: float = 0.35
@export var drone_cooldown: float = 8.5
@export var global_drone_cooldown: float = 10.0

static var global_drone_ready_ms: int = 0

@onready var muzzle: Marker2D = $Muzzle
@onready var floor_ray: RayCast2D = $DroneFloorRay
@onready var laser_line: Line2D = $LaserLine
@onready var bounce_line: Line2D = $BounceLine

var state: State = State.REPOSITION
var state_timer: float = 0.0
var roll_cd_left: float = 0.0
var drone_cd_left: float = 0.0
var roll_dir: int = 1
var afterimage_timer: float = 0.0
var aim_angle: float = 0.0


func _ready() -> void:
	super._ready()
	if placeholder != null:
		placeholder.draw.connect(_draw_placeholder)
	if laser_line != null:
		laser_line.top_level = true
		laser_line.visible = false
	if bounce_line != null:
		bounce_line.top_level = true
		bounce_line.visible = false


func reset_enemy() -> void:
	state = State.REPOSITION
	state_timer = 0.0
	roll_cd_left = 0.0
	drone_cd_left = 0.0
	aim_angle = 0.0
	_hide_lasers()
	super.reset_enemy()
	_set_state_label("REPOSITION")


func _hide_lasers() -> void:
	if laser_line != null:
		laser_line.visible = false
	if bounce_line != null:
		bounce_line.visible = false


func _physics_process(delta: float) -> void:
	step_phase4_physics(delta, true, state == State.REPOSITION)
	roll_cd_left = maxf(roll_cd_left - delta, 0.0)
	drone_cd_left = maxf(drone_cd_left - delta, 0.0)

	if is_dead:
		velocity.x = 0.0
		_hide_lasers()
		move_and_slide()
		_update_visual_fx(delta)
		return

	if is_hurt:
		velocity.x = 0.0
		if state == State.AIM_TRACK or state == State.AIM_LOCK or state == State.CALL_DRONE:
			state = State.REPOSITION
			set_attack_state(false, false)
			alert_active = false
			_hide_lasers()
			if sprite != null:
				sprite.speed_scale = 1.0
			_set_state_label("REPOSITION")
	else:
		match state:
			State.REPOSITION:
				_process_reposition()
			State.AIM_TRACK:
				_process_aim_track(delta)
			State.AIM_LOCK:
				_process_aim_lock(delta)
			State.FIRE_RECOIL:
				_process_fire_recoil(delta)
			State.EVADE_ROLL:
				_process_roll(delta)
			State.POST_ROLL:
				_process_post_roll(delta)
			State.CALL_DRONE:
				_process_call_drone(delta)

	move_and_slide()
	if muzzle != null:
		muzzle.position.x = 34.0 * facing
	_update_visual_fx(delta)
	queue_redraw()
	if placeholder != null and placeholder.visible:
		placeholder.queue_redraw()


func _process_reposition() -> void:
	set_attack_state(false, false)
	alert_active = false
	_hide_lasers()
	if sprite != null:
		sprite.speed_scale = 1.0
	if visual_root != null:
		visual_root.rotation = 0.0
	if not is_on_floor():
		steer_in_air()
		update_animation()
		return
	has_air_target = false
	velocity.x = 0.0
	if not find_player():
		update_animation()
		return

	var dx := player.global_position.x - global_position.x
	var dist := global_position.distance_to(player.global_position)
	var player_dir := 1 if dx >= 0.0 else -1
	var origin := muzzle.global_position if muzzle != null else get_body_centre()
	var clear_shot := has_world_los(origin, player.global_position, 1)

	if dist < close_roll_range and roll_cd_left <= 0.0:
		force_facing(player_dir)
		if can_step_dir(-player_dir):
			_start_roll(-player_dir)
			return
		if can_step_dir(player_dir):
			_start_roll(player_dir)
			return

	if cooldown_left <= 0.0:
		var now_ms := Time.get_ticks_msec()
		if drone_cd_left <= 0.0 and now_ms >= global_drone_ready_ms and randf() <= drone_chance:
			force_facing(player_dir)
			_enter_call_drone()
			return
		if clear_shot and dist <= max_range * 1.25:
			force_facing(player_dir)
			_enter_aim_track()
			return

	if not clear_shot or dist > max_range:
		move_towards_player()
		update_animation()
		return

	if dist < min_range and cooldown_left > 0.0 and can_step_dir(-player_dir):
		walk(-player_dir)
		update_animation()
		return

	force_facing(player_dir)
	update_animation()


func _enter_call_drone() -> void:
	drone_cd_left = drone_cooldown
	global_drone_ready_ms = Time.get_ticks_msec() + int(global_drone_cooldown * 1000.0)
	state = State.CALL_DRONE
	state_timer = 0.95
	set_attack_state(true, true)
	alert_active = true
	velocity.x = 0.0
	Audio.play("boss_charge")
	_set_state_label("CALL_DRONE")
	_play_anim("call_drone")
	_spawn_missile_drone()


func _enter_aim_track() -> void:
	state = State.AIM_TRACK
	state_timer = aim_track_time
	set_attack_state(true, false)
	alert_active = false
	velocity.x = 0.0
	if find_player():
		var origin := muzzle.global_position if muzzle != null else (global_position + Vector2(facing * 34.0, -56.0))
		aim_angle = (player.global_position - origin).angle()
		force_facing(1 if cos(aim_angle) >= 0.0 else -1)
	Audio.play("boss_beam_warn")
	_set_state_label("AIM_TRACK")
	if sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation("aim_shoot"):
		var fc := maxi(sprite.sprite_frames.get_frame_count("aim_shoot"), 1)
		var base_fps := maxf(sprite.sprite_frames.get_animation_speed("aim_shoot"), 1.0)
		sprite.speed_scale = (float(fc) / maxf(aim_track_time, 0.1)) / base_fps
	_play_anim("aim_shoot")
	_update_laser(false)


func _process_aim_track(delta: float) -> void:
	velocity.x = 0.0
	state_timer -= delta
	if find_player():
		var origin := muzzle.global_position if muzzle != null else (global_position + Vector2(0, -56))
		aim_angle = (player.global_position - origin).angle()
		force_facing(1 if cos(aim_angle) >= 0.0 else -1)
	_update_laser(false)
	if state_timer <= 0.0:
		state = State.AIM_LOCK
		state_timer = aim_lock_time
		set_attack_state(true, true)
		alert_active = true
		if sprite != null:
			sprite.speed_scale = 1.0
		_set_state_label("AIM_LOCK")


func _process_aim_lock(delta: float) -> void:
	velocity.x = 0.0
	state_timer -= delta
	_update_laser(true)
	if state_timer <= 0.0:
		_hide_lasers()
		_fire_sniper()
		if Difficulty.is_impossible():
			_fire_burst_follow_up()
		alert_active = false
		state = State.FIRE_RECOIL
		state_timer = fire_anim_hold
		_set_state_label("FIRE_RECOIL")
		_play_anim("shoot_fire")


func _process_fire_recoil(delta: float) -> void:
	velocity.x = 0.0
	state_timer -= delta
	if state_timer <= 0.0:
		if roll_cd_left <= 0.0 and is_on_floor():
			if can_step_dir(-facing):
				_start_roll(-facing)
				return
			if can_step_dir(facing):
				_start_roll(facing)
				return
		set_attack_state(false, false)
		cooldown_left = shot_cooldown
		state = State.REPOSITION
		_set_state_label("REPOSITION")


func _update_laser(locked: bool) -> void:
	if laser_line == null:
		return
	var origin := muzzle.global_position if muzzle != null else (global_position + Vector2(facing * 34.0, -56.0))
	var dir := Vector2.from_angle(aim_angle)
	var end_pos := origin + dir * 750.0
	var hit := raycast_world(origin, end_pos, 1)
	if not hit.is_empty():
		end_pos = hit.position
	laser_line.visible = true
	laser_line.points = PackedVector2Array([origin, end_pos])
	if locked:
		var blink := (Time.get_ticks_msec() / 50) % 2 == 0
		laser_line.default_color = Color.WHITE if blink else COL_ALERT
		laser_line.width = 3.5
	else:
		laser_line.default_color = Color(COL_NEON.r, COL_NEON.g, COL_NEON.b, 0.8)
		laser_line.width = 2.0
	if bounce_line != null:
		if not hit.is_empty():
			var refl := dir.bounce(hit.normal).normalized()
			bounce_line.visible = true
			bounce_line.points = PackedVector2Array([end_pos, end_pos + refl * 85.0])
			bounce_line.default_color = Color(laser_line.default_color.r, laser_line.default_color.g, laser_line.default_color.b, 0.35)
			bounce_line.width = 1.8
		else:
			bounce_line.visible = false


func _fire_sniper() -> void:
	var shot := Area2D.new()
	shot.set_script(SNIPER_SHOT_SCRIPT)
	get_tree().current_scene.add_child(shot)
	var origin := muzzle.global_position if muzzle != null else (global_position + Vector2(facing * 34.0, -56.0))
	shot.global_position = origin
	shot.call("launch", Vector2.from_angle(aim_angle), shot_speed, shot_damage, shot_bounces)
	Audio.play("bolt_shoot")
	trigger_impact_juice(origin, 0.0, 0.0, 5, COL_NEON, Vector2(0.85, 1.15))


func _start_roll(dir: int) -> void:
	roll_dir = dir
	var dist := global_position.distance_to(player.global_position) if player != null else 220.0
	var closeness := clampf(1.0 - dist / 320.0, 0.0, 1.0)
	var cur_roll_time := lerpf(roll_time_min, roll_time_max, closeness)
	state = State.EVADE_ROLL
	state_timer = cur_roll_time
	roll_cd_left = roll_cooldown
	afterimage_timer = 0.0
	set_attack_state(true, true)
	_hide_lasers()
	if sprite != null:
		sprite.flip_h = roll_dir < 0
		if sprite.sprite_frames != null and sprite.sprite_frames.has_animation("roll"):
			sprite.speed_scale = (0.317 / maxf(cur_roll_time, 0.1))
	Audio.play("dash")
	_set_state_label("EVADE_ROLL")
	_play_anim("roll")


func _process_roll(delta: float) -> void:
	velocity.x = float(roll_dir) * roll_speed
	state_timer -= delta
	if visual_root != null and not _has_sprite_art():
		visual_root.rotation += float(roll_dir) * TAU * (delta / roll_time_max)
	afterimage_timer -= delta
	if afterimage_timer <= 0.0:
		afterimage_timer = 0.10
		_spawn_roll_afterimage()
	if state_timer <= 0.0 or is_on_wall() or not can_step_dir(roll_dir):
		if sprite != null:
			sprite.speed_scale = 1.0
		if visual_root != null:
			visual_root.rotation = 0.0
		if find_player():
			force_facing(1 if player.global_position.x >= global_position.x else -1)
		state = State.POST_ROLL
		state_timer = post_roll_pause
		velocity.x = 0.0
		_set_state_label("POST_ROLL")
		_play_anim("idle")


func _process_post_roll(delta: float) -> void:
	velocity.x = 0.0
	state_timer -= delta
	if state_timer <= 0.0:
		set_attack_state(false, false)
		cooldown_left = maxf(cooldown_left, 0.95)
		state = State.REPOSITION
		_set_state_label("REPOSITION")


func _process_call_drone(delta: float) -> void:
	velocity.x = 0.0
	state_timer -= delta
	if state_timer <= 0.0:
		set_attack_state(false, false)
		alert_active = false
		cooldown_left = 0.75
		state = State.REPOSITION
		_set_state_label("REPOSITION")


func _spawn_missile_drone() -> void:
	if not find_player():
		return
	var anchor := player.get_feet_position()
	if floor_ray != null:
		floor_ray.global_position = player.global_position
		floor_ray.target_position = Vector2(0, 900)
		floor_ray.force_raycast_update()
		if floor_ray.is_colliding():
			anchor = floor_ray.get_collision_point()
	var start_y := anchor.y - 720.0
	if coliseum != null:
		start_y = coliseum.get_inner_rect().position.y - 40.0
	var drone := Node2D.new()
	drone.set_script(MISSILE_DRONE_SCRIPT)
	get_tree().current_scene.add_child(drone)
	drone.call("setup", anchor, start_y)


func _spawn_roll_afterimage() -> void:
	if sprite != null and sprite.visible and sprite.sprite_frames != null:
		var g := Sprite2D.new()
		g.texture = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
		g.flip_h = sprite.flip_h
		g.scale = sprite.scale
		g.global_position = sprite.global_position
		g.modulate = Color(0, 0.898, 1, 0.45)
		get_tree().current_scene.add_child(g)
		var tw_s := g.create_tween()
		tw_s.tween_property(g, "modulate:a", 0.0, 0.2)
		tw_s.tween_callback(g.queue_free)
		return
	var ghost := Polygon2D.new()
	ghost.polygon = PackedVector2Array([
		Vector2(-16, -24), Vector2(16, -24), Vector2(16, 24), Vector2(-16, 24)
	])
	ghost.color = Color(0, 0.898, 1, 0.45)
	ghost.global_position = global_position + Vector2(0, -44)
	ghost.rotation = visual_root.rotation if visual_root != null else 0.0
	get_tree().current_scene.add_child(ghost)
	var tw := ghost.create_tween()
	tw.tween_property(ghost, "modulate:a", 0.0, 0.2)
	tw.tween_callback(ghost.queue_free)


func _draw() -> void:
	if state == State.CALL_DRONE:
		var head := Vector2(0.0, -96.0)
		var prog := clampf(1.0 - state_timer / 0.95, 0.0, 1.0)
		draw_line(head, head + Vector2(0.0, -320.0), Color(0, 0.898, 1, 0.35 + 0.35 * sin(Time.get_ticks_msec() * 0.03)), 4.0)
		for i in range(3):
			var u := fmod(prog * 2.4 + float(i) * 0.33, 1.0)
			var r := 12.0 + u * 54.0
			draw_arc(head, r, PI * 1.15, PI * 1.85, 18, Color(0, 0.898, 1, 1.0 - u), 3.0)


func _draw_placeholder() -> void:
	if state == State.EVADE_ROLL:
		placeholder.draw_circle(Vector2(0, -44), 22.0, COL_BASE)
		placeholder.draw_arc(Vector2(0, -44), 22.0, 0.0, TAU, 20, COL_NEON, 3.0)
		return
	placeholder.draw_rect(Rect2(Vector2(-15, -94), Vector2(30, 94)), COL_BASE)
	placeholder.draw_rect(Rect2(Vector2(-13, -92), Vector2(26, 20)), COL_LIGHT)
	placeholder.draw_rect(Rect2(Vector2(-16, -42), Vector2(32, 42)), COL_DARK)
	placeholder.draw_line(Vector2(-10, -94), Vector2(-16, -112), COL_NEON, 2.5)
	var visor := COL_ALERT if alert_active else COL_NEON
	placeholder.draw_rect(Rect2(Vector2(2, -84), Vector2(12, 5)), visor)
	placeholder.draw_rect(Rect2(Vector2(4, -60), Vector2(40, 7)), COL_DARK)
	placeholder.draw_rect(Rect2(Vector2(18, -58), Vector2(26, 3)), COL_NEON)


## IMPOSSIBLE: Burst. A second shot 0.25 s later along the same locked line.
func _fire_burst_follow_up() -> void:
	await get_tree().create_timer(0.25, false).timeout
	if is_inside_tree() and visible and not is_dead:
		_fire_sniper()
