extends CharacterBody2D

const IMPACT_SCENE := preload("res://Scenes/projectile_impact.tscn")
const HAMMER_TEX := preload("res://Sprites/Phase4_Boss_Hammer.png")

const COL_LIGHT := Color("#DCE5F0")
const COL_BASE := Color("#94A3B8")
const COL_DARK := Color("#2B3442")
const COL_NEON := Color("#00E5FF")
const COL_CORE := Color("#D0FCFF")
const COL_ALERT := Color("#FF3B5C")
const COL_SHADOW := Color("#A855F7")
const COL_SHADOW_CORE := Color("#E9D5FF")
const MELEE_SLAM_OFFSET := Vector2(110.0, -64.0)

enum State {
	INTRO,
	APPROACH,
	WHIRLWIND_WINDUP,
	WHIRLWIND,
	WALL_STUN,
	MAGNET_PULL,
	MAGNET_STAGGER,
	MELEE_SLAM,
	THOR_THROW,
	THOR_HOLD,
	THOR_RETURN,
	THOR_LEAP,
	OVERHEAT,
	PHASE2_SHIFT,
	PHASE3_SHIFT,
	DEAD,
}

@export_group("Boss Info")
@export var boss_name: String = "IRON COLOSSUS"
@export var target_fight_time: float = 65.0
@export var expected_uptime: float = 0.35
@export var min_hp: int = 2200
@export var score_value: int = 2500
@export var show_debug_state: bool = false

@export_group("Approach")
@export var walk_speed_p1: float = 160.0
@export var walk_speed_p2: float = 195.0
@export var walk_speed_p3: float = 215.0
@export var approach_duration_p1: float = 0.45
@export var approach_duration_p2: float = 0.30
@export var approach_duration_p3: float = 0.25
@export var attacks_before_overheat: int = 6
@export var overheat_chance: float = 0.45
@export var overheat_cooldown: float = 16.0

@export_group("Whirlwind")
@export var whirlwind_windup: float = 0.42
@export var whirlwind_accel_chase: float = 620.0
@export var whirlwind_accel_drift: float = 410.0
@export var whirlwind_max_speed: float = 380.0
@export var whirlwind_max_speed_p2: float = 440.0
@export var whirlwind_max_speed_p3: float = 480.0
@export var whirlwind_duration: float = 3.2
@export var whirlwind_deflect_speed: float = 150.0
## Crashing into a wall faster than this stuns it (its whirlwind tops out at 380-480).
@export var whirlwind_wall_stun_speed: float = 340.0
@export var whirlwind_damage: int = 145  # below THE APEX (phase 5, peak 180)
@export var wall_stun_time: float = 0.75
## After a wall stun, crashes only bounce it off for this many seconds.
@export var wall_stun_cooldown: float = 12.0
## Phase 3: wave cuts needed to stagger it out of a magnet pull.
@export var magnet_stagger_cuts: int = 4

@export_group("Magnet & Melee")
@export var magnet_duration: float = 1.55
@export var magnet_max_pull_vx_p1: float = 250.0
@export var magnet_max_pull_vx_p2: float = 285.0
@export var magnet_max_pull_vx_p3: float = 320.0
@export var melee_windup: float = 0.45
@export var melee_chain_windup: float = 0.38
@export var melee_f3_chain_windup: float = 0.26
@export var melee_damage: int = 165  # below THE APEX (phase 5, peak 180)
@export var melee_slam_radius: float = 165.0
@export var ground_wave_speed: float = 460.0
@export var ground_wave_damage: int = 95

@export_group("Thor Hammer")
@export var thor_throw_speed_p1: float = 740.0
@export var thor_throw_speed_p2: float = 860.0
@export var thor_return_speed_p1: float = 900.0
@export var thor_return_speed_p2: float = 1040.0
@export var thor_hold_time_p1: float = 0.35
@export var thor_hold_time_p2: float = 0.26
@export var thor_leap_flight_time_p1: float = 0.58
@export var thor_leap_flight_time_p2: float = 0.48
@export var thor_damage: int = 155
@export var thor_slam_damage: int = 170
@export var phantom_hammer_speed: float = 560.0
@export var phantom_hammer_damage: int = 100
@export var cable_shock_damage: int = 80

@export_group("Overheat")
@export var overheat_time_p1: float = 1.90
@export var overheat_time_p2: float = 1.60
@export var overheat_time_p3: float = 1.45
@export var overheat_damage_mult: float = 1.75
@export var melee_taken_mult: float = 1.25

@onready var visual_root: Node2D = $Visual
@onready var placeholder: Node2D = $Visual/PlaceholderVisual
@onready var sprite: AnimatedSprite2D = $Visual/AnimatedSprite2D
@onready var hammer_node: Node2D = $Hammer
@onready var hammer_placeholder: Node2D = $Hammer/Visual/PlaceholderVisual
@onready var hammer_sprite: AnimatedSprite2D = $Hammer/Visual/AnimatedSprite2D
@onready var cable_line: Line2D = $CableLine
@onready var state_label: Label = $StateLabel

var hp_multiplier: float = 1.0
var max_hp: int = 2200
var hp: int = 2200
var is_dead: bool = false
var facing: int = 1
var locked_facing: bool = false
var phase2: bool = false
var phase3: bool = false

var state: State = State.INTRO
var wall_stun_cd_left: float = 0.0
var state_timer: float = 0.0
var attacks_since_overheat: int = 0
var last_attack: String = ""
var thor_cooldown_left: float = 0.0
var overheat_cd_left: float = 0.0
var jump_cd: float = 0.0
var contact_hit_cd: float = 0.0
var hammer_hit_cd: float = 0.0
var cable_hit_cds: Dictionary = {}
var flash_timer: float = 0.0
var drift_spark_cd: float = 0.0
var afterimage_cd: float = 0.0
var whirlwind_spark_cd: float = 0.0
var spin_angle: float = 0.0
var current_melee_windup: float = 0.45
var melee_fired: bool = false
var melee_chained_in_cycle: bool = false
var melee_fx_alpha: float = 0.0
var shift_wave_radius: float = 0.0
var prev_vx: float = 0.0

var hammer_detached: bool = false
var hammer_world_pos := Vector2.ZERO
var hammer_vel := Vector2.ZERO
var thor_target_pos := Vector2.ZERO
var thor_player_between: bool = false
var thor_hold_total: float = 0.35
var thor_leap_landed: bool = false
var thor_phantom_pending: bool = false
var thor_phantom_delay: float = 0.0

var magnet_waves: Array = []
var magnet_spawn_timer: float = 0.0
var magnet_cuts: int = 0
var pull_broken: bool = false

var ground_waves: Array = []
var phantom_hammers: Array = []
var up_sparks: Array = []

var player: Player = null
## Which player it is after: it switches between attacks in co-op.
var targeting := BossTarget.new()
var unstuck := BossUnstuck.new()  # gets it out of pits (boss_unstuck.gd)
var coliseum: Coliseum = null
var boss_panel: Control = null
var boss_hp_bar: ProgressBar = null


func _ready() -> void:
	add_to_group("enemies")
	placeholder.draw.connect(_draw_boss_placeholder)
	hammer_placeholder.draw.connect(_draw_hammer_placeholder)
	coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum
	targeting.switch_on_timer = false  # it switches players between attacks
	player = Players.nearest(get_tree(), global_position) as Player
	max_hp = BossHP.calculate(player, target_fight_time, expected_uptime, min_hp, hp_multiplier, boss_name)
	hp = max_hp
	_claim_panel()
	cable_line.top_level = true
	cable_line.visible = false
	state = State.INTRO
	_set_state_label("INTRO")
	_play_anim("idle")
	Audio.play("boss_roar")


func _exit_tree() -> void:
	if boss_panel != null:
		var run := get_tree().get_first_node_in_group("run")
		if run != null and run.has_method("release_boss_panel"):
			run.call("release_boss_panel", boss_panel)
		boss_panel = null


func _claim_panel() -> void:
	var run := get_tree().get_first_node_in_group("run")
	if run != null and run.has_method("claim_boss_panel"):
		boss_panel = run.call("claim_boss_panel", self) as Control
		if boss_panel != null:
			boss_hp_bar = boss_panel.get_node_or_null("Bar") as ProgressBar
			_update_boss_bar()


func _update_boss_bar() -> void:
	if boss_hp_bar != null:
		boss_hp_bar.max_value = max_hp
		boss_hp_bar.value = hp


func _play_anim(anim_name: String) -> void:
	var has_art := sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation("idle")
	if has_art:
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


func _face_player() -> void:
	if locked_facing or player == null:
		return
	facing = 1 if player.global_position.x >= global_position.x else -1
	placeholder.scale.x = float(facing)
	sprite.flip_h = facing < 0


func _can_step_dir(dir: int) -> bool:
	if coliseum == null:
		return true
	var cell := coliseum.get_standing_cell(global_position)
	if cell.x == -1:
		return false
	return coliseum.is_standable(cell.x + dir, cell.y)


func _raycast_world(from_pos: Vector2, to_pos: Vector2, mask: int = 1) -> Dictionary:
	var space_state := get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(from_pos, to_pos, mask)
	query.exclude = [get_rid()]
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return space_state.intersect_ray(query)


func _trigger_camera_shake(intensity: float, duration: float) -> void:
	var cam: Camera2D = get_viewport().get_camera_2d()
	if cam == null:
		return
	if cam.has_method("add_trauma"):
		cam.call("add_trauma", clampf(intensity / 20.0, 0.05, 1.0))
	elif cam.has_method("shake"):
		cam.call("shake", intensity, duration)
	elif cam.has_method("start_shake"):
		cam.call("start_shake", intensity, duration)


func _spawn_spark_burst(world_pos: Vector2, count: int, color: Color = COL_NEON, speed_range: Vector2 = Vector2(90.0, 260.0)) -> void:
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


func _spawn_afterimage(tint_col: Color) -> void:
	if sprite == null or not sprite.visible or sprite.sprite_frames == null:
		return
	var g := Sprite2D.new()
	g.texture = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	g.flip_h = sprite.flip_h
	g.scale = sprite.scale
	g.global_position = sprite.global_position
	g.modulate = tint_col
	get_tree().current_scene.add_child(g)
	var tw := g.create_tween()
	tw.tween_property(g, "modulate:a", 0.0, 0.22)
	tw.tween_callback(g.queue_free)


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	player = targeting.update(get_tree(), global_position, delta) as Player
	if coliseum == null:
		coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum
	if player != null and not player.is_dead:
		unstuck.update(self, player, delta)

	thor_cooldown_left = maxf(thor_cooldown_left - delta, 0.0)
	overheat_cd_left = maxf(overheat_cd_left - delta, 0.0)
	wall_stun_cd_left = maxf(wall_stun_cd_left - delta, 0.0)
	jump_cd = maxf(jump_cd - delta, 0.0)
	contact_hit_cd = maxf(contact_hit_cd - delta, 0.0)
	hammer_hit_cd = maxf(hammer_hit_cd - delta, 0.0)
	drift_spark_cd = maxf(drift_spark_cd - delta, 0.0)
	afterimage_cd = maxf(afterimage_cd - delta, 0.0)
	whirlwind_spark_cd = maxf(whirlwind_spark_cd - delta, 0.0)
	melee_fx_alpha = maxf(melee_fx_alpha - delta * 3.5, 0.0)
	for pid in cable_hit_cds.keys():
		cable_hit_cds[pid] = maxf(float(cable_hit_cds[pid]) - delta, 0.0)

	if flash_timer > 0.0:
		flash_timer = maxf(flash_timer - delta, 0.0)
		visual_root.modulate = Color(1.0, 0.45, 0.45) if flash_timer > 0.0 else Color.WHITE
	elif state == State.PHASE2_SHIFT or state == State.PHASE3_SHIFT:
		visual_root.modulate = Color(1.4, 0.45, 0.55)
	elif state == State.OVERHEAT or state == State.WALL_STUN or state == State.MAGNET_STAGGER:
		var pulse_o := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.02)
		visual_root.modulate = Color(1.15, 0.7 * pulse_o, 0.55 * pulse_o)
	elif phase3 and (Time.get_ticks_msec() / 160) % 2 == 0:
		visual_root.modulate = Color(1.25, 0.68, 0.75)
	elif phase2 and (Time.get_ticks_msec() / 220) % 2 == 0:
		visual_root.modulate = Color(1.15, 0.82, 0.88)
	else:
		visual_root.modulate = Color.WHITE

	if not is_on_floor():
		velocity += get_gravity() * delta

	prev_vx = velocity.x

	match state:
		State.INTRO:
			velocity.x = 0.0
			if is_on_floor():
				Audio.play("boss_slam")
				_trigger_camera_shake(6.0, 0.18)
				_enter_approach(0.35)
		State.APPROACH:
			_process_approach(delta)
		State.WHIRLWIND_WINDUP:
			_process_whirlwind_windup(delta)
		State.WHIRLWIND:
			_process_whirlwind(delta)
		State.WALL_STUN:
			_process_wall_stun(delta)
		State.MAGNET_PULL:
			_process_magnet_pull(delta)
		State.MAGNET_STAGGER:
			_process_magnet_stagger(delta)
		State.MELEE_SLAM:
			_process_melee_slam(delta)
		State.THOR_THROW:
			_process_thor_throw(delta)
		State.THOR_HOLD:
			_process_thor_hold(delta)
		State.THOR_RETURN:
			_process_thor_return(delta)
		State.THOR_LEAP:
			_process_thor_leap(delta)
		State.OVERHEAT:
			_process_overheat(delta)
		State.PHASE2_SHIFT:
			_process_shift(delta, 320.0)
		State.PHASE3_SHIFT:
			_process_shift(delta, 380.0)

	var was_in_air := not is_on_floor()
	move_and_slide()
	if state == State.THOR_LEAP and was_in_air and is_on_floor():
		_finish_thor_leap_landing()
	_check_whirlwind_wall_crash()
	_update_phase2_hazards(delta)
	_update_hammer_visual(delta)
	queue_redraw()
	if placeholder.visible:
		placeholder.queue_redraw()
	if hammer_placeholder.visible:
		hammer_placeholder.queue_redraw()


func _update_phase2_hazards(delta: float) -> void:
	if thor_phantom_pending:
		thor_phantom_delay -= delta
		if thor_phantom_delay <= 0.0:
			thor_phantom_pending = false
			_spawn_phantom_hammer()

	for i in range(ground_waves.size() - 1, -1, -1):
		var w: Dictionary = ground_waves[i]
		w["life"] = float(w["life"]) - delta
		var pos: Vector2 = w["pos"]
		pos.x += float(w["dir"]) * ground_wave_speed * delta
		w["pos"] = pos
		if Phase4EnemyBase.is_cut_by_sword(get_tree(), pos, 24.0):
			Audio.play("sword_hit")
			_spawn_spark_burst(pos, 8, COL_CORE)
			ground_waves.remove_at(i)
			continue
		var hit_wall := coliseum != null and coliseum.is_solid_at(pos + Vector2(float(w["dir"]) * 24.0, 0.0))
		if float(w["life"]) <= 0.0 or hit_wall:
			ground_waves.remove_at(i)
			continue
		var hit_ids: Array = w["hit_ids"]
		for node in get_tree().get_nodes_in_group("player"):
			var p := node as Node2D
			if p == null or not p.has_method("take_damage") or p.get("is_dead"):
				continue
			var pid := p.get_instance_id()
			if hit_ids.has(pid):
				continue
			if absf(p.global_position.x - pos.x) <= 30.0 and absf(p.global_position.y - pos.y) <= 34.0:
				hit_ids.append(pid)
				p.call("take_damage", ground_wave_damage)

	for i in range(phantom_hammers.size() - 1, -1, -1):
		var ph: Dictionary = phantom_hammers[i]
		ph["life"] = float(ph["life"]) - delta
		var pos: Vector2 = ph["pos"]
		var vel: Vector2 = ph["vel"]
		var trail: Array = ph["trail"]
		trail.append({"pos": pos, "rot": float(ph["rot"])})
		if trail.size() > 6:
			trail.remove_at(0)
		pos += vel * delta
		ph["pos"] = pos
		ph["rot"] = float(ph["rot"]) + 24.0 * delta
		# It breaks on walls and pillars (it used to fly through them)
		if float(ph["life"]) <= 0.0 or (coliseum != null and coliseum.is_solid_at(pos)):
			phantom_hammers.remove_at(i)
			continue
		var hit_ids: Array = ph["hit_ids"]
		for node in get_tree().get_nodes_in_group("player"):
			var p := node as Node2D
			if p == null or not p.has_method("take_damage") or p.get("is_dead"):
				continue
			var pid := p.get_instance_id()
			if hit_ids.has(pid):
				continue
			if p.global_position.distance_to(pos) <= 38.0:
				hit_ids.append(pid)
				p.call("take_damage", phantom_hammer_damage)

	for i in range(up_sparks.size() - 1, -1, -1):
		var s: Dictionary = up_sparks[i]
		s["life"] = float(s["life"]) - delta
		var pos: Vector2 = s["pos"]
		var vel: Vector2 = s["vel"]
		vel.y += 900.0 * delta
		pos += vel * delta
		s["pos"] = pos
		s["vel"] = vel
		if Phase4EnemyBase.is_cut_by_sword(get_tree(), pos, 24.0):
			Audio.play("sword_hit")
			_spawn_spark_burst(pos, 6, COL_CORE)
			up_sparks.remove_at(i)
			continue
		var solid := coliseum != null and coliseum.is_solid_at(pos)
		if float(s["life"]) <= 0.0 or solid:
			up_sparks.remove_at(i)
			continue
		for node in get_tree().get_nodes_in_group("player"):
			var p := node as Node2D
			if p == null or not p.has_method("take_damage") or p.get("is_dead"):
				continue
			if p.global_position.distance_to(pos) <= 22.0:
				p.call("take_damage", 80)
				_spawn_spark_burst(pos, 6, COL_ALERT)
				up_sparks.remove_at(i)
				break


func _spawn_ground_waves(center_pos: Vector2) -> void:
	if not phase2:
		return
	for d in [-1.0, 1.0]:
		ground_waves.append({
			"pos": Vector2(center_pos.x + d * 24.0, center_pos.y - 23.0),
			"dir": d,
			"life": 1.4,
			"hit_ids": [],
		})


func _spawn_phantom_hammer() -> void:
	if not phase2 or player == null or player.is_dead:
		return
	var dir := (player.global_position - hammer_world_pos).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2(facing, 0.0)
	phantom_hammers.append({
		"pos": hammer_world_pos,
		"vel": dir * phantom_hammer_speed,
		"rot": 0.0,
		"life": 1.7,
		"hit_ids": [],
		"trail": [],
	})
	_spawn_spark_burst(hammer_world_pos, 10, COL_SHADOW, Vector2(90.0, 240.0))
	Audio.play("dash")


## Cable shocks and phantom hammers: from phase 2 on (IMPOSSIBLE: Live wires,
## from the start of the fight).
func _live_wires() -> bool:
	return phase2 or Difficulty.is_impossible()


func _check_cable_shock() -> void:
	if not _live_wires() or not hammer_detached:
		return
	var hand_pos := global_position + Vector2(facing * 52.0, -86.0)
	for node in get_tree().get_nodes_in_group("player"):
		var p := node as Node2D
		if p == null or not p.has_method("take_damage") or p.get("is_dead"):
			continue
		if p.get("is_dashing"):
			continue
		if p.get("dash_time_left") != null and float(p.get("dash_time_left")) > 0.0:
			continue
		var pid := p.get_instance_id()
		if float(cable_hit_cds.get(pid, 0.0)) > 0.0:
			continue
		var closest := Geometry2D.get_closest_point_to_segment(p.global_position, hand_pos, hammer_world_pos)
		if p.global_position.distance_to(closest) < 20.0 and Coliseum.reaches(self, hand_pos, p):
			cable_hit_cds[pid] = 0.45
			p.call("take_damage", cable_shock_damage)
			_spawn_spark_burst(closest, 8, COL_ALERT)


func _enter_approach(custom_duration: float = -1.0) -> void:
	state = State.APPROACH
	if custom_duration > 0.0:
		state_timer = custom_duration
	elif phase3:
		state_timer = approach_duration_p3
	elif phase2:
		state_timer = approach_duration_p2
	else:
		state_timer = approach_duration_p1
	locked_facing = false
	hammer_detached = false
	cable_line.visible = false
	if sprite != null:
		sprite.speed_scale = 1.0
	_set_state_label("APPROACH")
	_play_anim("walk")


func _process_approach(delta: float) -> void:
	_face_player()
	var base_spd := walk_speed_p3 if phase3 else (walk_speed_p2 if phase2 else walk_speed_p1)
	if player != null and not player.is_dead:
		var dx_signed := player.global_position.x - global_position.x
		var dx := absf(dx_signed)
		var dy := global_position.y - player.global_position.y
		var spd := base_spd * 1.35 if dx > 280.0 else base_spd
		if is_on_floor() and dy > 64.0 and dx <= 520.0 and jump_cd <= 0.0:
			var g := maxf(get_gravity().y, 980.0)
			velocity.y = clampf(-sqrt(2.0 * g * (dy + 96.0)), -980.0, -600.0)
			velocity.x = clampf(dx_signed * 1.5, -480.0, 480.0)
			jump_cd = 0.90
			Audio.play("dash")
			_spawn_spark_burst(global_position + Vector2(0.0, -8.0), 8, COL_NEON)
			_play_anim("thor_leap")
		elif dx > 96.0:
			if is_on_floor() and (is_on_wall() or not _can_step_dir(facing)):
				velocity.y = -700.0
				velocity.x = float(facing) * maxf(spd * 1.5, 290.0)
				jump_cd = 0.65
				_play_anim("thor_leap")
			elif is_on_floor():
				velocity.x = float(facing) * spd
				_play_anim("walk")
			else:
				velocity.x = move_toward(velocity.x, float(facing) * maxf(spd * 1.4, 280.0), 600.0 * delta)
			if phase3 and afterimage_cd <= 0.0:
				afterimage_cd = 0.11
				_spawn_afterimage(Color(1.0, 0.23, 0.36, 0.45))
		else:
			if is_on_floor():
				velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
				_play_anim("idle")
	else:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		if is_on_floor():
			_play_anim("idle")
	state_timer -= delta
	if state_timer <= 0.0 and is_on_floor():
		if player == null or player.is_dead:
			_enter_whirlwind_windup()
			return
		# Co-op: maybe go after the other player with this attack
		player = targeting.retarget(get_tree()) as Player
		_face_player()
		# Lured into a pit between two walls: warp out next to the player
		if unstuck.is_trapped() and not hammer_detached:
			var spot := unstuck.find_spot(self, player)
			if spot != Vector2.INF:
				_spawn_fx(global_position + Vector2(0, -70.0), COL_NEON, 2.5)
				_spawn_spark_burst(global_position + Vector2(0, -60.0), 14, COL_NEON)
				Audio.play("boss_charge")
				unstuck.warp(self, spot, COL_NEON, _on_warp_arrive)
				return
		var choice := _pick_next_attack(player.global_position)
		match choice:
			"OVERHEAT":
				_enter_overheat()
			"WHIRLWIND":
				_enter_whirlwind_windup()
			"MAGNET_PULL":
				_enter_magnet_pull()
			_:
				_enter_thor_throw()


## Out of the warp (see BossUnstuck): lands with a slam, then walks again.
func _on_warp_arrive() -> void:
	Audio.play("boss_slam")
	_trigger_camera_shake(7.0, 0.2)
	_spawn_fx(global_position + Vector2(0, -40.0), COL_NEON, 2.0)
	_spawn_spark_burst(global_position + Vector2(0, -10.0), 14, COL_NEON)
	_face_player()
	_enter_approach(0.6)


func _pick_next_attack(player_pos: Vector2) -> String:
	if attacks_since_overheat >= attacks_before_overheat and overheat_cd_left <= 0.0:
		if randf() <= overheat_chance:
			attacks_since_overheat = 0
			overheat_cd_left = overheat_cooldown
			return "OVERHEAT"
		attacks_since_overheat = maxi(attacks_before_overheat - 3, 0)
	var dx: float = absf(player_pos.x - global_position.x)
	var dy: float = global_position.y - player_pos.y
	var pool: Array[String] = []
	if dx <= 280.0 and dy <= 90.0:
		pool = ["MAGNET_PULL", "WHIRLWIND"]
		if thor_cooldown_left <= 0.0:
			pool.append("THOR_THROW")
	elif dx > 280.0 and dy <= 90.0:
		pool = ["WHIRLWIND", "MAGNET_PULL"]
		if thor_cooldown_left <= 0.0:
			pool.append("THOR_THROW")
	else:
		pool = ["MAGNET_PULL", "WHIRLWIND"]
		if thor_cooldown_left <= 0.0:
			pool.append("THOR_THROW")
	if pool.size() > 1 and pool.has(last_attack):
		pool.erase(last_attack)
	var chosen: String = pool[randi() % pool.size()]
	last_attack = chosen
	attacks_since_overheat += 1
	return chosen


func _enter_whirlwind_windup() -> void:
	state = State.WHIRLWIND_WINDUP
	state_timer = whirlwind_windup
	_face_player()
	locked_facing = false
	velocity.x = float(facing) * 60.0
	Audio.play("boss_charge")
	_set_state_label("WHIRLWIND_WINDUP")
	_play_anim("whirlwind")


func _process_whirlwind_windup(delta: float) -> void:
	spin_angle += 15.0 * delta
	velocity.x = move_toward(velocity.x, float(facing) * 90.0, 260.0 * delta)
	if sprite != null:
		sprite.speed_scale = clampf(0.45 + absf(velocity.x) / 280.0, 0.45, 2.0)
	state_timer -= delta
	if state_timer <= 0.0:
		state = State.WHIRLWIND
		state_timer = whirlwind_duration
		_set_state_label("WHIRLWIND")


func _process_whirlwind(delta: float) -> void:
	spin_angle += 26.0 * delta
	state_timer -= delta
	var max_spd := whirlwind_max_speed_p3 if phase3 else (whirlwind_max_speed_p2 if phase2 else whirlwind_max_speed)
	if sprite != null:
		sprite.speed_scale = clampf(0.45 + absf(velocity.x) / 280.0, 0.45, 2.0)
	if player != null and not player.is_dead:
		var dir := 1.0 if player.global_position.x >= global_position.x else -1.0
		var accelerating := (signf(velocity.x) == dir) or absf(velocity.x) < 40.0
		var accel := whirlwind_accel_chase if accelerating else whirlwind_accel_drift
		velocity.x = move_toward(velocity.x, dir * max_spd, accel * delta)
		if is_on_floor() and signf(velocity.x) != dir and absf(velocity.x) > 120.0 and drift_spark_cd <= 0.0:
			drift_spark_cd = 0.06
			_spawn_spark_burst(global_position + Vector2(-signf(velocity.x) * 28.0, -6.0), 4, COL_NEON, Vector2(70.0, 170.0))
		if absf(velocity.x) > 15.0:
			facing = 1 if velocity.x > 0.0 else -1
			placeholder.scale.x = float(facing)
			sprite.flip_h = facing < 0
	if phase2 and absf(velocity.x) > 240.0:
		if afterimage_cd <= 0.0:
			afterimage_cd = 0.09
			var tint_col := Color(1.0, 0.23, 0.36, 0.5) if phase3 else Color(0.0, 0.9, 1.0, 0.45)
			_spawn_afterimage(tint_col)
		if whirlwind_spark_cd <= 0.0:
			whirlwind_spark_cd = 0.38
			up_sparks.append({
				"pos": global_position + Vector2(0.0, -96.0),
				"vel": Vector2(randf_range(-160.0, 160.0), -520.0),
				"life": 1.6,
			})
	if absf(velocity.x) > whirlwind_deflect_speed:
		_deflect_bolts_around(96.0)
	_damage_players_in_radius(global_position + Vector2(0, -72), 92.0, whirlwind_damage, true)
	if state_timer <= 0.0:
		_enter_approach()


func _check_whirlwind_wall_crash() -> void:
	if state != State.WHIRLWIND:
		return
	var hit_wall := is_on_wall()
	if not hit_wall and coliseum != null:
		var r := coliseum.get_inner_rect()
		if (global_position.x <= r.position.x + 56.0 and prev_vx < 0.0) or (global_position.x >= r.end.x - 56.0 and prev_vx > 0.0):
			hit_wall = true
	if hit_wall and absf(prev_vx) > whirlwind_wall_stun_speed and wall_stun_cd_left <= 0.0:
		wall_stun_cd_left = wall_stun_cooldown
		state = State.WALL_STUN
		state_timer = wall_stun_time
		velocity.x = -signf(prev_vx) * 140.0
		velocity.y = -180.0
		Audio.play("boss_slam")
		_trigger_camera_shake(10.0, 0.28)
		_spawn_spark_burst(global_position + Vector2(signf(prev_vx) * 44.0, -76.0), 12, COL_ALERT)
		_spawn_fx(global_position + Vector2(0, -76), COL_ALERT, 1.8)
		_set_state_label("WALL_STUN")
		_play_anim("stun")


func _process_wall_stun(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
	state_timer -= delta
	if state_timer <= 0.0:
		_enter_approach(0.3)


func _enter_magnet_pull() -> void:
	state = State.MAGNET_PULL
	state_timer = magnet_duration
	velocity.x = 0.0
	_face_player()
	locked_facing = true
	magnet_waves.clear()
	magnet_spawn_timer = 0.0
	magnet_cuts = 0
	pull_broken = false
	melee_chained_in_cycle = false
	Audio.play("boss_charge")
	_set_state_label("MAGNET_PULL")
	_play_anim("magnet_pull")


func _process_magnet_pull(delta: float) -> void:
	velocity.x = 0.0
	state_timer -= delta
	magnet_spawn_timer -= delta
	if magnet_spawn_timer <= 0.0:
		magnet_spawn_timer = 0.30 if phase3 else 0.40
		magnet_waves.append({"radius": 340.0, "broken": false})

	var req_cuts := magnet_stagger_cuts if phase3 else 2
	var center := global_position + Vector2(0, -82)
	for i in range(magnet_waves.size() - 1, -1, -1):
		var w: Dictionary = magnet_waves[i]
		w["radius"] = float(w["radius"]) - 320.0 * delta
		if not bool(w["broken"]):
			if _check_magnet_wave_cut(center, float(w["radius"])):
				w["broken"] = true
				magnet_cuts += 1
				Audio.play("sword_hit")
				_spawn_spark_burst(center + Vector2(facing * float(w["radius"]), 0), 6, COL_CORE)
				if magnet_cuts >= req_cuts and not pull_broken:
					pull_broken = true
					_spawn_spark_burst(center, 12, COL_CORE)
					if phase3:
						magnet_waves.clear()
						state = State.MAGNET_STAGGER
						state_timer = 0.55
						_trigger_camera_shake(6.0, 0.16)
						_set_state_label("MAGNET_STAGGER (x1.5)")
						_play_anim("stun")
						return
					_set_state_label("MAGNET_BROKEN")
		if float(w["radius"]) <= 28.0:
			magnet_waves.remove_at(i)

	var pull_mult := 0.0 if pull_broken else (1.0 if magnet_cuts == 0 else 0.45)
	_apply_magnetic_pull(delta, pull_mult)

	if state_timer <= 0.0:
		magnet_waves.clear()
		if player != null and not player.is_dead:
			var dist := global_position.distance_to(player.global_position)
			var dy := absf(global_position.y - player.global_position.y)
			if dist <= 265.0 and dy <= 120.0:
				_enter_melee_slam(melee_windup)
				return
			if thor_cooldown_left <= 0.0 and last_attack != "THOR_THROW":
				last_attack = "THOR_THROW"
				_enter_thor_throw()
				return
		_enter_approach(0.25)


func _process_magnet_stagger(delta: float) -> void:
	velocity.x = 0.0
	state_timer -= delta
	if state_timer <= 0.0:
		_enter_approach(0.25)


func _apply_magnetic_pull(delta: float, mult: float) -> void:
	if mult <= 0.0:
		return
	var pull_spd := (magnet_max_pull_vx_p3 if phase3 else (magnet_max_pull_vx_p2 if phase2 else magnet_max_pull_vx_p1)) * mult
	for node in get_tree().get_nodes_in_group("player"):
		if not (node is CharacterBody2D):
			continue
		var p: CharacterBody2D = node as CharacterBody2D
		if p.get("is_dead") or p.get("is_dashing"):
			continue
		if p.get("dash_time_left") != null and float(p.get("dash_time_left")) > 0.0:
			continue
		var diff: Vector2 = global_position - p.global_position
		if diff.length() > 540.0 or absf(diff.x) < 42.0:
			continue
		var dir_x: float = signf(diff.x)
		p.move_and_collide(Vector2(dir_x * pull_spd * delta, 0.0))


func _check_magnet_wave_cut(center: Vector2, radius: float) -> bool:
	for node in get_tree().get_nodes_in_group("player"):
		var p := node as Player
		if p == null or p.is_dead or p.form != "Melee" or p.slash_time_left <= 0.0:
			continue
		var d := p.global_position.distance_to(center)
		if absf(d - radius) <= p.slash_radius + 26.0:
			return true
	return false


func _enter_melee_slam(windup: float = -1.0) -> void:
	state = State.MELEE_SLAM
	current_melee_windup = windup if windup > 0.0 else melee_windup
	state_timer = current_melee_windup + 0.35
	melee_fired = false
	locked_facing = false
	_face_player()
	locked_facing = true
	velocity.x = 0.0
	Audio.play("boss_beam_warn")
	_set_state_label("MELEE_SLAM")
	_play_anim("melee_slam")


func _process_melee_slam(delta: float) -> void:
	velocity.x = 0.0
	state_timer -= delta
	if not melee_fired and state_timer <= 0.35:
		melee_fired = true
		melee_fx_alpha = 1.0
		Audio.play("boss_slam")
		_trigger_camera_shake(8.0, 0.22)
		var hit_center := global_position + Vector2(facing * MELEE_SLAM_OFFSET.x, MELEE_SLAM_OFFSET.y)
		_damage_players_in_radius(hit_center, melee_slam_radius, melee_damage, false)
		_spawn_spark_burst(global_position + Vector2(facing * MELEE_SLAM_OFFSET.x, -8.0), 16, COL_ALERT)
		_spawn_fx(hit_center, COL_ALERT, 2.3)
		_spawn_ground_waves(global_position + Vector2(facing * 64.0, 0.0))
	if state_timer <= 0.0:
		if phase3 and not melee_chained_in_cycle and player != null and not player.is_dead:
			var dist := global_position.distance_to(player.global_position)
			var dy := absf(global_position.y - player.global_position.y)
			if dist <= 265.0 and dy <= 120.0:
				melee_chained_in_cycle = true
				_enter_melee_slam(melee_f3_chain_windup)
				return
		melee_chained_in_cycle = false
		_enter_approach()


func _enter_thor_throw() -> void:
	state = State.THOR_THROW
	state_timer = 1.15
	thor_cooldown_left = 4.2 if phase3 else (5.5 if phase2 else 7.0)
	thor_phantom_pending = _live_wires()
	thor_phantom_delay = 0.26
	velocity.x = 0.0
	locked_facing = false
	_face_player()
	locked_facing = true
	hammer_detached = true
	hammer_world_pos = global_position + Vector2(facing * 48.0, -86.0)
	var dir := Vector2(facing, 0.0)
	thor_target_pos = hammer_world_pos + Vector2(facing * 520.0, 0.0)
	if player != null and not player.is_dead:
		var spd_est := thor_throw_speed_p2 if phase2 else thor_throw_speed_p1
		var dist_est := hammer_world_pos.distance_to(player.global_position)
		var lead_t := clampf(dist_est / maxf(spd_est, 1.0), 0.0, 0.45)
		var lead := Vector2.ZERO
		if not player.get("is_dashing"):
			var pv = player.get("velocity")
			if pv is Vector2:
				lead = (pv * lead_t * 0.55).limit_length(140.0)
		var aim_offset := Vector2(0.0, -40.0) if (global_position.y - player.global_position.y) > 40.0 else Vector2.ZERO
		thor_target_pos = player.global_position + lead + aim_offset
		dir = (thor_target_pos - hammer_world_pos).normalized()
	var spd := thor_throw_speed_p2 if phase2 else thor_throw_speed_p1
	hammer_vel = dir * spd
	cable_line.visible = true
	Audio.play("enemy_slash")
	_set_state_label("THOR_THROW")
	_play_anim("thor_throw")


func _process_thor_throw(delta: float) -> void:
	velocity.x = 0.0
	state_timer -= delta
	var next_pos := hammer_world_pos + hammer_vel * delta
	var hit := _raycast_world(hammer_world_pos, next_pos, 1)
	hammer_node.rotation += 18.0 * delta
	if not hit.is_empty():
		hammer_world_pos = hit.position
		_enter_thor_hold()
		return
	hammer_world_pos = next_pos
	_damage_players_in_radius(hammer_world_pos, 48.0, thor_damage, false, true)
	if hammer_world_pos.distance_to(thor_target_pos) <= 42.0 or state_timer <= 0.0:
		_enter_thor_hold()


func _enter_thor_hold() -> void:
	state = State.THOR_HOLD
	thor_hold_total = thor_hold_time_p2 if phase2 else thor_hold_time_p1
	state_timer = thor_hold_total
	hammer_vel = Vector2.ZERO
	thor_player_between = false
	if player != null and not player.is_dead:
		var hand_pos := global_position + Vector2(facing * 52.0, -86.0)
		var closest := Geometry2D.get_closest_point_to_segment(player.global_position, hand_pos, hammer_world_pos)
		thor_player_between = (
			player.global_position.distance_to(closest) <= 72.0
			and closest.distance_to(hand_pos) > 36.0
			and closest.distance_to(hammer_world_pos) > 36.0
		)
	Audio.play("sword_hit")
	_spawn_spark_burst(hammer_world_pos, 8, COL_ALERT if thor_player_between else COL_NEON)
	_set_state_label("THOR_HOLD")


func _process_thor_hold(delta: float) -> void:
	velocity.x = 0.0
	_check_cable_shock()
	state_timer -= delta
	if state_timer <= 0.0:
		if thor_player_between:
			state = State.THOR_RETURN
			Audio.play("dash")
			_set_state_label("THOR_RETURN")
			_play_anim("thor_return")
		else:
			_enter_thor_leap()


func _enter_thor_leap() -> void:
	state = State.THOR_LEAP
	thor_leap_landed = false
	melee_chained_in_cycle = false
	var flight_t := thor_leap_flight_time_p2 if phase2 else thor_leap_flight_time_p1
	state_timer = flight_t + 0.55
	var landing_pos := hammer_world_pos + Vector2(0.0, 28.0)
	var floor_hit := _raycast_world(hammer_world_pos, hammer_world_pos + Vector2(0.0, 128.0), 1)
	if not floor_hit.is_empty():
		landing_pos = floor_hit.position
	# The hammer often sticks to the underside or edge of a platform (rays
	# hit the one-way platforms): then it would land on the floor BELOW a
	# player standing on that platform, and the slam never reached them.
	# If the player stands near the hammer, it lands on the player's floor.
	var player_spot := _get_player_landing_spot()
	if player_spot != Vector2.INF and absf(player_spot.x - hammer_world_pos.x) <= 220.0:
		landing_pos = player_spot
	var g := maxf(get_gravity().y, 980.0)
	var dx_jump := landing_pos.x - global_position.x
	var dy_jump := landing_pos.y - global_position.y
	if dy_jump < -30.0:
		# Up onto a higher floor: the top of the arc is above it, so it goes
		# up through the one-way platforms and lands on top coming down.
		var rise := -dy_jump + 104.0
		var vy := -sqrt(2.0 * g * rise)
		var air_time := -vy / g + sqrt(2.0 * 104.0 / g)
		velocity.y = maxf(vy, -1500.0)
		velocity.x = clampf(dx_jump / air_time, -1050.0, 1050.0)
		state_timer = air_time + 0.65
	else:
		velocity.y = clampf((dy_jump - 0.5 * g * flight_t * flight_t) / flight_t, -1080.0, -520.0)
		velocity.x = clampf(dx_jump / flight_t, -1050.0, 1050.0)
	Audio.play("dash")
	_spawn_spark_burst(global_position + Vector2(-facing * 24.0, -64.0), 10, COL_NEON)
	_set_state_label("THOR_LEAP")
	_play_anim("thor_leap")


## Where the player stands (feet, kept inside their floor so it doesn't land
## off the edge), or Vector2.INF if there is no player standing on something.
func _get_player_landing_spot() -> Vector2:
	if player == null or player.is_dead or not player.is_on_floor():
		return Vector2.INF
	var feet := player.get_feet_position()
	if coliseum == null:
		return feet
	var cell := coliseum.get_standing_cell(feet)
	var run := coliseum.get_floor_run(cell)
	var left := coliseum.cell_to_world(Vector2i(run.x, cell.y)).x - 16.0
	var right := coliseum.cell_to_world(Vector2i(run.y, cell.y)).x + 16.0
	return Vector2(clampf(feet.x, left, right), coliseum.cell_to_world(cell).y)


func _process_thor_return(delta: float) -> void:
	velocity.x = 0.0
	_check_cable_shock()
	var ret_spd := thor_return_speed_p2 if phase2 else thor_return_speed_p1
	var hand_pos := global_position + Vector2(facing * 42.0, -86.0)
	var to_hand := hand_pos - hammer_world_pos
	hammer_node.rotation -= 22.0 * delta
	if to_hand.length() <= ret_spd * delta + 24.0:
		hammer_detached = false
		cable_line.visible = false
		hammer_node.rotation = 0.0
		Audio.play("sword_hit")
		_enter_approach()
		return
	hammer_world_pos += to_hand.normalized() * ret_spd * delta
	_damage_players_in_radius(hammer_world_pos, 50.0, thor_damage, false, true)


func _process_thor_leap(delta: float) -> void:
	state_timer -= delta
	if phase3 and afterimage_cd <= 0.0:
		afterimage_cd = 0.08
		_spawn_afterimage(Color(1.0, 0.23, 0.36, 0.5))
	if hammer_detached and global_position.distance_to(hammer_world_pos) <= 84.0:
		hammer_detached = false
		cable_line.visible = false
		hammer_node.rotation = 0.0
		Audio.play("sword_hit")
	if is_on_wall() and velocity.y >= 0.0:
		velocity.x *= 0.25
	if state_timer <= 0.0:
		_finish_thor_leap_landing()


func _finish_thor_leap_landing() -> void:
	if thor_leap_landed:
		return
	thor_leap_landed = true
	velocity.x = 0.0
	hammer_detached = false
	cable_line.visible = false
	hammer_node.rotation = 0.0
	Audio.play("boss_slam")
	_trigger_camera_shake(9.0, 0.24)
	_damage_players_in_radius(global_position + Vector2(0, -56.0), 130.0, thor_slam_damage, false)
	_spawn_spark_burst(global_position + Vector2(0, -10.0), 14, COL_NEON)
	_spawn_fx(global_position + Vector2(0, -40.0), COL_NEON, 2.0)
	_spawn_ground_waves(global_position)
	if player != null and not player.is_dead:
		var dist := global_position.distance_to(player.global_position)
		var dy := absf(global_position.y - player.global_position.y)
		var chain_prob := 0.85 if phase2 else 0.55
		if dist <= 220.0 and dy <= 105.0 and randf() <= chain_prob:
			attacks_since_overheat += 1
			last_attack = "MELEE_SLAM"
			_enter_melee_slam(melee_chain_windup)
			return
	_enter_approach()


func _enter_overheat() -> void:
	state = State.OVERHEAT
	state_timer = overheat_time_p3 if phase3 else (overheat_time_p2 if phase2 else overheat_time_p1)
	attacks_since_overheat = 0
	locked_facing = true
	velocity.x = 0.0
	hammer_detached = false
	cable_line.visible = false
	Audio.play("boss_roar")
	_set_state_label("OVERHEAT (x1.75)")
	_play_anim("overheat")


func _process_overheat(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 800.0 * delta)
	state_timer -= delta
	if state_timer <= 0.0:
		_enter_approach(0.25)


func _enter_phase2_shift() -> void:
	phase2 = true
	state = State.PHASE2_SHIFT
	state_timer = 0.50
	shift_wave_radius = 12.0
	velocity.x = 0.0
	hammer_detached = false
	thor_phantom_pending = false
	cable_line.visible = false
	magnet_waves.clear()
	Audio.play("boss_roar")
	_trigger_camera_shake(8.0, 0.30)
	_spawn_spark_burst(global_position + Vector2(0, -88.0), 20, COL_ALERT, Vector2(140.0, 340.0))
	_spawn_fx(global_position + Vector2(0, -80.0), COL_ALERT, 2.4)
	_set_state_label("PHASE 2 SHIFT")
	_play_anim("idle")


func _enter_phase3_shift() -> void:
	phase2 = true
	phase3 = true
	state = State.PHASE3_SHIFT
	state_timer = 0.45
	shift_wave_radius = 12.0
	velocity.x = 0.0
	hammer_detached = false
	thor_phantom_pending = false
	cable_line.visible = false
	magnet_waves.clear()
	Audio.play("boss_roar")
	_trigger_camera_shake(10.0, 0.34)
	_spawn_spark_burst(global_position + Vector2(0, -88.0), 26, COL_ALERT, Vector2(160.0, 380.0))
	_spawn_fx(global_position + Vector2(0, -80.0), COL_ALERT, 2.8)
	_set_state_label("PHASE 3 ENRAGE")
	_play_anim("idle")


func _process_shift(delta: float, wave_spd: float) -> void:
	velocity.x = 0.0
	state_timer -= delta
	shift_wave_radius += wave_spd * 1.5 * delta
	if state_timer <= 0.0:
		shift_wave_radius = 0.0
		_enter_approach(0.25)


func _deflect_bolts_around(radius: float) -> void:
	var center := global_position + Vector2(0, -76.0)
	for node in get_tree().get_nodes_in_group("projectiles"):
		var proj := node as Node2D
		if proj == null or proj.is_queued_for_deletion():
			continue
		var mask_val = proj.get("collision_mask")
		if mask_val == null or (int(mask_val) & 4) == 0:
			continue
		if proj.global_position.distance_to(center) <= radius:
			var away_x := proj.global_position.x - center.x
			if absf(away_x) < 1.0:
				away_x = float(facing)
			if Phase4EnemyBase.deflect_bolt(proj, away_x):
				_spawn_spark_burst(proj.global_position, 5, COL_NEON)


func _damage_players_in_radius(center: Vector2, radius: float, dmg: int, use_contact_cd: bool, is_hammer: bool = false) -> void:
	if use_contact_cd and contact_hit_cd > 0.0:
		return
	if is_hammer and hammer_hit_cd > 0.0:
		return
	var hit_any := false
	for node in get_tree().get_nodes_in_group("player"):
		var p := node as Node2D
		if p != null and p.has_method("take_damage") and not p.get("is_dead"):
			if p.global_position.distance_to(center) <= radius and Coliseum.reaches(self, center, p):
				p.call("take_damage", dmg)
				hit_any = true
	if hit_any:
		if use_contact_cd:
			contact_hit_cd = 0.45
		if is_hammer:
			hammer_hit_cd = 0.35


func _update_hammer_visual(_delta: float) -> void:
	var has_boss_art := sprite != null and sprite.visible
	var has_hammer_art := hammer_sprite != null and hammer_sprite.sprite_frames != null and hammer_sprite.sprite_frames.has_animation("default")
	hammer_sprite.visible = has_hammer_art
	hammer_placeholder.visible = not has_hammer_art
	var hand_world := global_position + Vector2(facing * 52.0, -86.0)
	if hammer_detached:
		hammer_node.visible = true
		hammer_node.global_position = hammer_world_pos
		if state == State.THOR_HOLD and thor_player_between and (Time.get_ticks_msec() / 60) % 2 == 0:
			hammer_sprite.modulate = COL_ALERT
		else:
			hammer_sprite.modulate = Color.WHITE
		cable_line.visible = true
		cable_line.clear_points()
		cable_line.add_point(hand_world)
		cable_line.add_point(hammer_world_pos)
		var electric := phase2 and (state == State.THOR_HOLD or state == State.THOR_RETURN)
		if electric:
			cable_line.default_color = COL_ALERT
			cable_line.width = 4.0
		else:
			var pulse := 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.03)
			var col := COL_ALERT if (state == State.THOR_HOLD and thor_player_between) else COL_NEON
			cable_line.default_color = Color(col.r, col.g, col.b, pulse)
			cable_line.width = 5.0
	else:
		hammer_sprite.modulate = Color.WHITE
		cable_line.visible = false
		hammer_node.visible = not has_boss_art
		if state == State.WHIRLWIND_WINDUP or state == State.WHIRLWIND:
			hammer_node.position = Vector2(cos(spin_angle) * 68.0, -76.0 + sin(spin_angle) * 18.0)
			hammer_node.rotation = spin_angle
		elif state == State.OVERHEAT:
			hammer_node.position = Vector2(facing * 44.0, -24.0)
			hammer_node.rotation = 0.4 * facing
		else:
			hammer_node.position = Vector2(facing * 54.0, -86.0)
			hammer_node.rotation = 0.0


func take_damage(amount: int) -> void:
	if is_dead or state == State.PHASE2_SHIFT or state == State.PHASE3_SHIFT:
		return
	if state == State.WHIRLWIND and absf(velocity.x) > whirlwind_deflect_speed and not Players.last_hit_melee:
		Audio.play("sword_hit")
		return
	var mult := melee_taken_mult if Players.last_hit_melee else 1.0
	if state == State.OVERHEAT or state == State.WALL_STUN:
		mult *= overheat_damage_mult
	elif state == State.MAGNET_STAGGER:
		mult *= 1.5
	var final_dmg := int(round(amount * mult))
	hp = maxi(hp - final_dmg, 0)
	_update_boss_bar()
	flash_timer = 0.12
	visual_root.modulate = Color(1.0, 0.45, 0.45)
	if hp == 0:
		die()
		return
	if not phase2 and hp <= int(max_hp * 0.75):
		_enter_phase2_shift()
		return
	if not phase3 and hp <= int(max_hp * 0.40):
		_enter_phase3_shift()
		return
	Audio.play("enemy_hit")


func die() -> void:
	is_dead = true
	state = State.DEAD
	collision_layer = 0
	cable_line.visible = false
	state_label.visible = false
	ground_waves.clear()
	phantom_hammers.clear()
	up_sparks.clear()
	Audio.play("explosion")
	_trigger_camera_shake(12.0, 0.35)
	_spawn_spark_burst(global_position + Vector2(0, -76.0), 24, COL_NEON, Vector2(140.0, 360.0))
	_spawn_fx(global_position + Vector2(0, -76.0), COL_NEON, 3.0)
	get_tree().call_group("run", "boss_defeated", score_value, global_position)
	if boss_panel != null:
		var run := get_tree().get_first_node_in_group("run")
		if run != null and run.has_method("release_boss_panel"):
			run.call("release_boss_panel", boss_panel)
		boss_panel = null
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.6)
	tw.tween_callback(queue_free)


func _spawn_fx(where: Vector2, col: Color, sc: float) -> void:
	if IMPACT_SCENE == null:
		return
	var fx := IMPACT_SCENE.instantiate() as Node2D
	get_tree().current_scene.add_child(fx)
	fx.global_position = where
	fx.scale = Vector2(sc, sc)
	fx.modulate = col


func _draw_boss_placeholder() -> void:
	var kneel := 22.0 if state == State.OVERHEAT else 0.0
	placeholder.draw_rect(Rect2(Vector2(-46, -150 + kneel), Vector2(92, 150 - kneel)), COL_BASE)
	placeholder.draw_rect(Rect2(Vector2(-58, -142 + kneel), Vector2(26, 42)), COL_LIGHT)
	placeholder.draw_rect(Rect2(Vector2(32, -142 + kneel), Vector2(26, 42)), COL_LIGHT)
	placeholder.draw_rect(Rect2(Vector2(-42, -62 + kneel * 0.5), Vector2(84, 62 - kneel * 0.5)), COL_DARK)
	var reactor_col := COL_NEON
	if phase2 and (Time.get_ticks_msec() / 160) % 2 == 0:
		reactor_col = COL_ALERT
	elif state == State.OVERHEAT or state == State.WALL_STUN:
		reactor_col = Color(1.0, 0.6, 0.2)
	placeholder.draw_circle(Vector2(0, -92 + kneel), 18.0, reactor_col)
	placeholder.draw_circle(Vector2(0, -92 + kneel), 9.0, COL_CORE)
	placeholder.draw_rect(Rect2(Vector2(6, -138 + kneel), Vector2(24, 9)), COL_ALERT if state == State.MELEE_SLAM else COL_NEON)


func _draw_hammer_placeholder() -> void:
	hammer_placeholder.draw_rect(Rect2(Vector2(-7, -38), Vector2(14, 76)), COL_DARK)
	hammer_placeholder.draw_rect(Rect2(Vector2(-26, -42), Vector2(52, 30)), COL_LIGHT)
	hammer_placeholder.draw_rect(Rect2(Vector2(-22, -38), Vector2(44, 22)), COL_NEON)
	hammer_placeholder.draw_rect(Rect2(Vector2(-14, -32), Vector2(28, 10)), COL_CORE)


func _draw() -> void:
	if state == State.WHIRLWIND and absf(velocity.x) > whirlwind_deflect_speed:
		var w_col := Color(1.0, 0.23, 0.36, 0.6) if phase3 else Color(0, 0.898, 1, 0.55)
		draw_arc(Vector2(0, -76), 92.0, 0.0, TAU, 36, w_col, 4.0)
	if state == State.MAGNET_PULL:
		var m_col := COL_ALERT if phase3 else COL_NEON
		for w in magnet_waves:
			if not bool(w["broken"]):
				draw_arc(Vector2(0, -82), float(w["radius"]), 0.0, TAU, 40, m_col, 4.0)
	if state == State.MELEE_SLAM and not melee_fired:
		var prog := clampf(1.0 - maxf(state_timer - 0.35, 0.0) / maxf(current_melee_windup, 0.01), 0.0, 1.0)
		var cx := MELEE_SLAM_OFFSET.x * facing
		draw_line(Vector2(cx - melee_slam_radius, -4.0), Vector2(cx + melee_slam_radius, -4.0), Color(1, 0.23, 0.36, 0.35 + 0.55 * prog), 6.0)
		draw_arc(Vector2(cx, MELEE_SLAM_OFFSET.y), melee_slam_radius * prog, 0.0, TAU, 36, Color(1, 0.23, 0.36, 0.7), 3.5)
	if melee_fx_alpha > 0.0:
		draw_circle(Vector2(MELEE_SLAM_OFFSET.x * facing, MELEE_SLAM_OFFSET.y), melee_slam_radius, Color(1, 0.23, 0.36, melee_fx_alpha * 0.45))
	if state == State.THOR_HOLD and hammer_detached:
		var p_hand := Vector2(facing * 52.0, -86.0)
		var p_ham := to_local(hammer_world_pos)
		var base_t := 1.0 - clampf(state_timer / maxf(thor_hold_total, 0.01), 0.0, 1.0)
		var col := COL_ALERT if thor_player_between else COL_NEON
		for i in range(3):
			var u := fmod(base_t * 2.2 + float(i) * 0.33, 1.0)
			var pt := p_ham.lerp(p_hand, u) if thor_player_between else p_hand.lerp(p_ham, u)
			draw_circle(pt, 7.0, col)
			draw_circle(pt, 3.5, COL_CORE)
		if not thor_player_between:
			draw_circle(Vector2(-facing * 30.0, -72.0), 12.0, Color(0, 0.898, 1, 0.7))
	if (state == State.PHASE2_SHIFT or state == State.PHASE3_SHIFT) and shift_wave_radius > 0.0:
		var a := clampf(1.0 - shift_wave_radius / 320.0, 0.0, 1.0)
		draw_arc(Vector2(0, -88.0), shift_wave_radius, 0.0, TAU, 40, Color(1, 0.23, 0.36, a), 6.0)

	var wave_col := COL_ALERT if phase3 else COL_NEON
	for w in ground_waves:
		var lp := to_local(w["pos"])
		var d := float(w["dir"])
		var pts := PackedVector2Array([
			lp + Vector2(-d * 24.0, 23.0),
			lp + Vector2(d * 24.0, 23.0),
			lp + Vector2(d * 10.0, -23.0),
			lp + Vector2(-d * 16.0, -6.0),
		])
		draw_colored_polygon(pts, Color(wave_col.r, wave_col.g, wave_col.b, 0.78))
		draw_polyline(pts, COL_CORE, 2.5)

	var ghost_col := Color(0.92, 0.28, 1.0, 0.95) if phase3 else Color(0.75, 0.35, 1.0, 0.92)
	var aura_col := Color(0.85, 0.22, 1.0, 0.34) if phase3 else Color(0.66, 0.33, 0.97, 0.32)
	for ph in phantom_hammers:
		var trail: Array = ph["trail"]
		for t_idx in range(trail.size()):
			var tp: Dictionary = trail[t_idx]
			var t_alpha := (float(t_idx + 1) / float(maxi(trail.size(), 1))) * 0.35
			var t_lp := to_local(tp["pos"])
			draw_set_transform(t_lp, float(tp["rot"]), Vector2(0.62, 0.62))
			draw_texture(HAMMER_TEX, -HAMMER_TEX.get_size() * 0.5, Color(COL_SHADOW.r, COL_SHADOW.g, COL_SHADOW.b, t_alpha))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var lp := to_local(ph["pos"])
		draw_circle(lp, 44.0, aura_col)
		draw_arc(lp, 44.0, 0.0, TAU, 28, Color(COL_SHADOW_CORE.r, COL_SHADOW_CORE.g, COL_SHADOW_CORE.b, 0.78), 3.0)
		draw_set_transform(lp, float(ph["rot"]), Vector2(0.72, 0.72))
		draw_texture(HAMMER_TEX, -HAMMER_TEX.get_size() * 0.5, ghost_col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	for s in up_sparks:
		var lp := to_local(s["pos"])
		draw_circle(lp, 14.0, Color(1.0, 0.23, 0.36, 0.45))
		draw_circle(lp, 8.0, COL_NEON)
		draw_circle(lp, 4.0, COL_CORE)
