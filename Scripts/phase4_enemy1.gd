extends Phase4EnemyBase

enum State { CHASE, SHIELD_RUSH, LEAP_SLAM, SHIELD_PULSE, RECOVER }

@export_group("Shield Knight")
@export var rush_start_speed: float = 220.0
@export var rush_speed: float = 340.0
@export var rush_ramp_time: float = 0.15
@export var rush_damage: int = 80
@export var rush_range: float = 400.0
@export var rush_max_height: float = 130.0
@export var leap_range: float = 175.0
@export var leap_stop_offset: float = 68.0
@export var leap_vy: float = -430.0
@export var leap_max_vx: float = 360.0
@export var pulse_charge_time: float = 0.25
@export var pulse_expand_time: float = 0.16
@export var pulse_damage: int = 95
@export var recover_time: float = 1.15
@export var deflect_anim_time: float = 0.12

@onready var pulse_hitbox: Area2D = $ShieldPulseHitbox

var state: State = State.CHASE
var state_timer: float = 0.0
var rush_elapsed: float = 0.0
var rush_hit_cd: float = 0.0
var deflect_flash_left: float = 0.0
var pulse_elapsed: float = 0.0
var pulse_hit_ids: Array[int] = []
var leap_target_x: float = 0.0


func _ready() -> void:
	super._ready()
	if placeholder != null:
		placeholder.draw.connect(_draw_placeholder)


func reset_enemy() -> void:
	state = State.CHASE
	state_timer = 0.0
	rush_elapsed = 0.0
	rush_hit_cd = 0.0
	deflect_flash_left = 0.0
	pulse_elapsed = 0.0
	pulse_hit_ids.clear()
	super.reset_enemy()
	_set_state_label("CHASE")


func _has_hyper_armor() -> bool:
	return state != State.CHASE


func _is_shield_up() -> bool:
	return state == State.SHIELD_RUSH or state == State.LEAP_SLAM


func _physics_process(delta: float) -> void:
	step_phase4_physics(delta, true, state == State.CHASE)

	if deflect_flash_left > 0.0:
		deflect_flash_left = maxf(deflect_flash_left - delta, 0.0)
	if rush_hit_cd > 0.0:
		rush_hit_cd = maxf(rush_hit_cd - delta, 0.0)

	if is_dead:
		velocity.x = 0.0
		move_and_slide()
		_update_visual_fx(delta)
		return

	if _is_shield_up():
		_deflect_frontal_bolts()

	if is_hurt:
		velocity.x = 0.0
	else:
		match state:
			State.CHASE:
				_process_chase()
			State.SHIELD_RUSH:
				_process_rush(delta)
			State.LEAP_SLAM:
				_process_leap(delta)
			State.SHIELD_PULSE:
				_process_pulse(delta)
			State.RECOVER:
				_process_recover(delta)

	var pre_air := not is_on_floor()
	move_and_slide()
	if pre_air and is_on_floor():
		if state == State.LEAP_SLAM:
			_enter_pulse()
		else:
			squash_scale = Vector2(1.16, 0.84)

	if pulse_hitbox != null:
		pulse_hitbox.position.x = 85.0 * facing

	if deflect_flash_left > 0.0 and not is_hurt:
		_play_anim("deflect")

	_update_visual_fx(delta)
	queue_redraw()
	if placeholder != null and placeholder.visible:
		placeholder.queue_redraw()


func _can_rush_player() -> bool:
	if player == null or not is_on_floor():
		return false
	var dx := player.global_position.x - global_position.x
	var dy := absf(player.get_feet_position().y - global_position.y)
	if absf(dx) > rush_range or dy > rush_max_height:
		return false
	var dir := 1 if dx >= 0.0 else -1
	if not can_step_dir(dir):
		return false
	return has_los_to_player(get_body_centre())


func _process_chase() -> void:
	set_attack_state(false, false)
	alert_active = false
	if is_on_floor():
		has_air_target = false
		velocity.x = 0.0
		if not try_dodge_player_attack() and find_player():
			var dx := player.global_position.x - global_position.x
			if cooldown_left <= 0.0 and _can_rush_player():
				force_facing(1 if dx >= 0.0 else -1)
				state = State.SHIELD_RUSH
				rush_elapsed = 0.0
				set_attack_state(true, false)
				_set_state_label("SHIELD_RUSH")
				_play_anim("rush_shield")
				return
			move_towards_player()
	else:
		steer_in_air()
	if deflect_flash_left <= 0.0:
		update_animation()


func _process_rush(delta: float) -> void:
	if not find_player() or not is_on_floor():
		state = State.CHASE
		set_attack_state(false, false)
		_set_state_label("CHASE")
		return
	var dx := player.global_position.x - global_position.x
	var dy := absf(player.get_feet_position().y - global_position.y)
	var dir := 1 if dx >= 0.0 else -1
	if absf(dx) > rush_range * 1.45 or dy > rush_max_height + 36.0 or is_on_wall() or not can_step_dir(dir):
		if rush_elapsed >= 0.25 and absf(dx) <= leap_range * 1.35:
			_enter_leap_slam()
			return
		state = State.CHASE
		set_attack_state(false, false)
		_set_state_label("CHASE")
		return
	force_facing(dir)
	rush_elapsed += delta
	var t := clampf(rush_elapsed / maxf(rush_ramp_time, 0.01), 0.0, 1.0)
	velocity.x = float(facing) * lerpf(rush_start_speed, rush_speed, t)
	if rush_hit_cd <= 0.0:
		var shield_center := global_position + Vector2(facing * 38.0, -46.0)
		for node in get_tree().get_nodes_in_group("player"):
			var p := node as Node2D
			if p != null and p.has_method("take_damage") and not p.get("is_dead"):
				if p.global_position.distance_to(shield_center) <= 56.0 \
						and Coliseum.reaches(self, global_position + Vector2(0, -46.0), p):
					p.call("take_damage", rush_damage)
					rush_hit_cd = 0.55
					trigger_impact_juice(shield_center, 4.0, 0.12, 8, COL_NEON)
					_enter_leap_slam()
					return
	if absf(dx) <= leap_range and rush_elapsed >= 0.30:
		_enter_leap_slam()
		return
	if rush_elapsed >= 0.95:
		_enter_leap_slam()
		return
	if deflect_flash_left <= 0.0:
		_play_anim("rush_shield")


func _enter_leap_slam() -> void:
	state = State.LEAP_SLAM
	state_timer = 0.90
	set_attack_state(true, true)
	alert_active = true
	leap_target_x = player.global_position.x - float(facing) * leap_stop_offset
	var dx := leap_target_x - global_position.x
	if dx * facing < 16.0:
		leap_target_x = global_position.x + float(facing) * 28.0
	if coliseum != null:
		var run := coliseum.get_floor_run(coliseum.get_standing_cell(global_position))
		if run.x != -1:
			var left_x := coliseum.cell_to_world(Vector2i(run.x, 0)).x - TILE_SIZE_PX * 0.35
			var right_x := coliseum.cell_to_world(Vector2i(run.y, 0)).x + TILE_SIZE_PX * 0.35
			leap_target_x = clampf(leap_target_x, left_x, right_x)
	var g := maxf(get_gravity().y, 980.0)
	var flight_time := maxf(0.28, (2.0 * absf(leap_vy)) / g)
	velocity.y = leap_vy
	velocity.x = clampf((leap_target_x - global_position.x) / flight_time, -leap_max_vx, leap_max_vx)
	Audio.play("dash")
	_set_state_label("LEAP_SLAM")
	_play_anim("leap_slam")


func _process_leap(delta: float) -> void:
	state_timer -= delta
	if is_on_wall():
		velocity.x *= 0.2
	if state_timer <= 0.0:
		_enter_pulse()


func _enter_pulse() -> void:
	state = State.SHIELD_PULSE
	pulse_elapsed = 0.0
	pulse_hit_ids.clear()
	set_attack_state(true, true)
	velocity.x = 0.0
	alert_active = true
	trigger_impact_juice(global_position + Vector2(facing * 24.0, -4.0), 4.0, 0.12, 8, COL_NEON, Vector2(1.16, 0.84))
	Audio.play("boss_charge")
	_set_state_label("SHIELD_PULSE")
	_play_anim("slam_pulse")


func _process_pulse(delta: float) -> void:
	velocity.x = 0.0
	var prev_elapsed := pulse_elapsed
	pulse_elapsed += delta
	if prev_elapsed < pulse_charge_time and pulse_elapsed >= pulse_charge_time:
		alert_active = false
		Audio.play("boss_slam")
		trigger_impact_juice(global_position + Vector2(facing * 42.0, -16.0), 4.5, 0.12, 10, COL_ALERT, Vector2(1.18, 0.82))
		if Difficulty.is_impossible():  # IMPOSSIBLE: Omni pulse, the back side too
			trigger_impact_juice(global_position + Vector2(-facing * 42.0, -16.0), 4.5, 0.12, 10, COL_ALERT, Vector2(1.18, 0.82))
	if pulse_elapsed >= pulse_charge_time and pulse_elapsed <= pulse_charge_time + pulse_expand_time:
		var prog := clampf((pulse_elapsed - pulse_charge_time) / maxf(pulse_expand_time, 0.01), 0.0, 1.0)
		var reach := 170.0 * prog
		for body in pulse_hitbox.get_overlapping_bodies():
			if body.has_method("take_damage") and body.is_in_group("player"):
				var bid := body.get_instance_id()
				if pulse_hit_ids.has(bid):
					continue
				var rel_x := (body.global_position.x - global_position.x) * float(facing)
				if rel_x <= reach + 24.0 and Coliseum.reaches(self, global_position + Vector2(0, -46.0), body):
					pulse_hit_ids.append(bid)
					body.call("take_damage", pulse_damage)
		# IMPOSSIBLE: Omni pulse, it also hits behind it (the hitbox is in front)
		if Difficulty.is_impossible():
			for target: Node2D in Players.alive(get_tree()):
				var tid := target.get_instance_id()
				if pulse_hit_ids.has(tid):
					continue
				var behind := (global_position.x - target.global_position.x) * float(facing)
				var dy := absf(target.call("get_feet_position").y - global_position.y)
				if behind >= 0.0 and behind <= reach + 24.0 and dy <= 90.0 \
						and Coliseum.reaches(self, global_position + Vector2(0, -46.0), target):
					pulse_hit_ids.append(tid)
					target.call("take_damage", pulse_damage)
	elif pulse_elapsed > pulse_charge_time + pulse_expand_time:
		state = State.RECOVER
		state_timer = recover_time
		_set_state_label("RECOVER")
		_play_anim("recover")


func _process_recover(delta: float) -> void:
	velocity.x = 0.0
	state_timer -= delta
	if state_timer <= 0.0:
		set_attack_state(false, false)
		cooldown_left = 0.35
		state = State.CHASE
		_set_state_label("CHASE")
		_play_anim("idle")
	elif deflect_flash_left <= 0.0:
		_play_anim("recover")


func _deflect_frontal_bolts() -> void:
	for node in get_tree().get_nodes_in_group("projectiles"):
		var proj := node as Node2D
		if proj == null or proj.is_queued_for_deletion():
			continue
		var mask_val = proj.get("collision_mask")
		if mask_val == null or (int(mask_val) & 4) == 0:
			continue
		var dir_val = proj.get("direction")
		if dir_val is Vector2 and dir_val.x * facing >= 0.0:
			continue
		var rel_x := (proj.global_position.x - global_position.x) * facing
		var rel_y := proj.global_position.y - global_position.y
		if rel_x >= -8.0 and rel_x <= 66.0 and rel_y >= -98.0 and rel_y <= 4.0:
			if deflect_bolt(proj, -float(facing)):
				deflect_flash_left = deflect_anim_time
				spawn_spark_burst(proj.global_position, 6, COL_NEON)


func _draw_placeholder() -> void:
	var shake := Vector2(sin(Time.get_ticks_msec() * 0.05) * 2.0, 0.0) if state == State.RECOVER else Vector2.ZERO
	var lean := 0.14 if state == State.SHIELD_RUSH else 0.0
	placeholder.rotation = lean * facing
	placeholder.draw_rect(Rect2(Vector2(-24, -88) + shake, Vector2(48, 88)), COL_BASE)
	placeholder.draw_rect(Rect2(Vector2(-20, -84) + shake, Vector2(40, 18)), COL_LIGHT)
	placeholder.draw_rect(Rect2(Vector2(-22, -40) + shake, Vector2(44, 40)), COL_DARK)
	var visor_col := COL_ALERT if alert_active else COL_NEON
	placeholder.draw_rect(Rect2(Vector2(2, -78) + shake, Vector2(18, 7)), visor_col)
	var shield_x := 26.0
	placeholder.draw_rect(Rect2(Vector2(shield_x, -86) + shake, Vector2(12, 86)), COL_NEON)
	placeholder.draw_rect(Rect2(Vector2(shield_x + 3, -82) + shake, Vector2(6, 78)), COL_CORE)


func _draw() -> void:
	if state == State.SHIELD_PULSE:
		if pulse_elapsed < pulse_charge_time:
			var t := clampf(pulse_elapsed / maxf(pulse_charge_time, 0.01), 0.0, 1.0)
			var col := COL_NEON.lerp(COL_ALERT, t)
			var rad := lerpf(10.0, 34.0, t)
			draw_arc(Vector2(facing * 28.0, -6.0), rad, PI, TAU, 24, col, 3.5)
		elif pulse_elapsed <= pulse_charge_time + pulse_expand_time:
			var p := clampf((pulse_elapsed - pulse_charge_time) / maxf(pulse_expand_time, 0.01), 0.0, 1.0)
			var w := 170.0 * p
			var alpha := 1.0 - p * 0.65
			var x0 := 12.0 if facing > 0 else -(12.0 + w)
			var body_col := Color(COL_NEON.r, COL_NEON.g, COL_NEON.b, alpha * 0.55)
			draw_rect(Rect2(Vector2(x0, -76.0), Vector2(w, 76.0)), body_col)
			var front_x := (12.0 + w) if facing > 0 else -(12.0 + w)
			draw_line(Vector2(front_x, -76.0), Vector2(front_x, 0.0), Color(COL_CORE.r, COL_CORE.g, COL_CORE.b, alpha), 5.0)
