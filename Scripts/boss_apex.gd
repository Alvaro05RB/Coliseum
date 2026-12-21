extends CharacterBody2D
## THE APEX - final boss (phase 5). A cyber-chimera built from the three
## phase-5 hunters, fought in 3 acts:
##
##   Act 1 BLADE  (100-66% HP), on the floor, like the Ninja:
##     dash   - red line on the floor, then a LOW lunge along it: jump it or
##              dash through it. Stuck for a moment after (the opening).
##              Below 80% HP a red ghost repeats it 0.5 s later.
##     wave   - raises the blade, sends a red crescent along the floor: jump it.
##     leap   - red circle under the player, jumps there, slams: shockwaves
##              run both ways along the floor (jump them).
##   Act 2 SNIPER (66-33% HP), the scope-eye opens, like the Lizard:
##     snipe  - two map-wide beams in a row (tracking line, lock, blink, fire).
##     cross  - an X of warning lines through the player's spot, then fire.
##     sweep  - an arc preview, then the beam turns from straight up down to
##              the player's side. Overheats after it (the opening).
##     + dash now and then.
##   Act 3 SWARM (33-0% HP), wings out, it flies, like the Bee:
##     dive   - goes to a 45 degree spot above the player, a line shows the
##              dive (aimed a bit ahead of where the player runs),
##              dives and slams the floor (shockwaves), then stays
##              stuck on the floor (the opening).
##     drones - releases small bees (never more than max_drones alive).
##     volley - the stinger glows, then 3 fans of needles at the player (each
##              fan shifted so the gaps move).
##     strafe - three quick beams while flying.
##     Below 15% HP it enrages: shorter pauses, two dives in a row.
##   Between acts: invulnerable for a moment, roars and transforms.
## During openings it takes opening_damage_multiplier x damage, and melee
## hits always deal melee_damage_multiplier x (melee takes the risks up
## close, ranged hits from safety; the two stack in an opening).
## Touching it doesn't hurt: only its attacks do (melee is viable).
##
## The art is Sprites/apex_sheet.webp, baked from Tools/apex_rig.gd. The
## SpriteFrames are cut from it at runtime with the ANIMS table below (it
## must match the one in apex_rig.gd).
##
## Boss contract (see wave_phase.gd): boss_name and hp_multiplier are set by
## the RunManager, the HP panel comes from run.claim_boss_panel(), and its
## death calls "boss_defeated" on the "run" group.

const SHEET := preload("res://Sprites/apex_sheet.webp")
const CELL := 336
const COLUMNS := 12
const FEET := Vector2(135, 326)  # where the feet are inside a cell
## [name, frames, fps, loop], same order as in the sheet (see apex_rig.gd)
const ANIMS := [
	["idle_blade", 8, 8.0, true],
	["walk_blade", 8, 10.0, true],
	["dash_windup", 4, 8.0, false],
	["dash", 2, 12.0, true],
	["dash_recover", 5, 10.0, false],
	["slash_wave", 6, 12.0, false],
	["leap", 5, 10.0, false],
	["slam", 5, 12.0, false],
	["transform_eye", 8, 6.0, false],
	["idle_sniper", 8, 8.0, true],
	["walk_sniper", 8, 10.0, true],
	["dash_windup_s", 4, 8.0, false],
	["dash_s", 2, 12.0, true],
	["dash_recover_s", 5, 10.0, false],
	["aim", 4, 8.0, true],
	["fire", 4, 12.0, false],
	["sweep", 4, 12.0, true],
	["overheat", 6, 8.0, true],
	["transform_wings", 8, 6.0, false],
	["fly", 6, 14.0, true],
	["dive_charge", 4, 8.0, false],
	["dive", 2, 14.0, true],
	["grounded", 6, 8.0, true],
	["drone_release", 6, 10.0, false],
	["fire_fly", 3, 12.0, false],
	["death", 12, 8.0, false],
]
## The attacks of each act, in order, again and again.
const CYCLES := {
	1: ["dash", "wave", "leap", "dash", "wave", "leap"],
	2: ["snipe", "cross", "dash", "snipe", "sweep"],
	3: ["dive", "volley", "strafe", "drones", "dive", "volley", "strafe"],
}
const RED := Color(1.0, 0.2, 0.25)
const CYAN := Color(0.45, 0.95, 1.0)
const AMBER := Color(1.0, 0.72, 0.2)
const ACT_COLORS := {1: Color(1.0, 0.45, 0.45), 2: Color(0.5, 0.95, 1.0), 3: Color(1.0, 0.8, 0.35)}

@export_group("Health")
## How long the fight should last for an average player (seconds).
@export var target_fight_time: float = 90.0
@export var attack_uptime: float = 0.35
@export var min_hp: int = 3000
## Damage taken is multiplied by this during the openings.
@export var opening_damage_multiplier: float = 1.5
## Damage from melee hits (sword, Melee dash) is multiplied by this: melee
## has to get close and dodge the low attacks, ranged hits from safety.
@export var melee_damage_multiplier: float = 1.6
@export var score_value: int = 3000
## HP fraction where act 2 and act 3 start, and where it enrages.
@export var act_two_at: float = 0.66
@export var act_three_at: float = 0.33
@export var enrage_at: float = 0.15
@export var afterimage_at: float = 0.92

@export_group("Movement")
@export var walk_speed: float = 150.0
@export var fly_speed: float = 260.0
@export var gravity: float = 1800.0
## Seconds between attacks in each act (x0.6 when enraged).
@export var pause_times: Array[float] = [0.8, 0.75, 0.7]
## Chance to chain an attack straight into the next one (no pause between).
@export var combo_chance: float = 0.3
## Touching it hurts (not during its openings). 0 = off: it would only
## punish melee, which already has to dodge the low attacks up close.
@export var contact_damage: int = 0

@export_group("Blade")
@export var dash_damage: int = 180
@export var dash_speed: float = 1650.0
@export var dash_windup: float = 0.4
@export var dash_overshoot: float = 180.0
@export var dash_max_distance: float = 700.0
@export var dash_recover_time: float = 1.1
## The dash only hits feet closer to the floor than this (jump over it).
@export var dash_hit_height: float = 80.0
@export var wave_damage: int = 130
@export var wave_speed: float = 700.0
@export var wave_height: float = 90.0
@export var leap_damage: int = 180
@export var leap_radius: float = 120.0
@export var leap_windup: float = 0.45
@export var leap_time: float = 0.5
## Entrance: it waits above the arena this long while the red circle marks
## where it will land (longer than a normal leap: nobody saw it coming),
## then leap-slams down onto that spot in entrance_leap_time seconds.
@export var entrance_windup: float = 0.9
@export var entrance_leap_time: float = 0.65
@export var shockwave_damage: int = 100
@export var shockwave_speed: float = 720.0
@export var shockwave_height: float = 55.0

@export_group("Sniper")
@export var laser_damage: int = 180
@export var aim_time: float = 0.5
## Aim time of the quick beam while flying (act 3).
@export var strafe_aim_time: float = 0.4
@export var lock_time: float = 0.18
@export var aim_follow_speed: float = 420.0
@export var cross_warning: float = 0.6
@export var sweep_warning: float = 0.55
@export var sweep_time: float = 0.9
@export var sweep_damage: int = 150
@export var overheat_time: float = 2.4
@export var beam_width: float = 30.0
@export var hit_margin: float = 16.0

@export_group("Swarm")
@export var dive_damage: int = 180
@export var dive_speed: float = 1200.0
@export var dive_charge: float = 0.38
@export var grounded_time: float = 1.4
@export var hover_height: float = 170.0
@export var drone_scene: PackedScene = preload("res://Scenes/enemy_bee.tscn")
@export var drone_hp: int = 30
@export var drone_score: int = 40
@export var max_drones: int = 5
## Stinger Volley: fans of needles (the times are when each fan fires).
@export var needle_scene: PackedScene = preload("res://Scenes/plasma_bolt.tscn")
@export var volley_times: Array[float] = [0.45, 0.75, 1.05]
@export var volley_count: int = 5
@export var volley_spread: float = 70.0
@export var volley_speed: float = 420.0
@export var volley_damage: int = 110
## The dive aims where the player is going (seconds of their movement ahead).
@export var dive_prediction: float = 0.3

@export_group("Effects")
@export var explosion_scene: PackedScene = preload("res://Scenes/projectile_impact.tscn")

## Built once from the sheet and shared by every Apex.
static var cached_frames: SpriteFrames = null

var sprite: AnimatedSprite2D
var fx: Node2D  # draws every warning, beam and wave (in world space)

var max_hp: int = 5000
var hp: int = 5000
var act: int = 1
var enraged: bool = false
## intro, idle, transform, dying, or the step of an attack (dash_windup...)
var state: String = "intro"
var state_time: float = 0.0   # seconds since the state started
var state_length: float = 0.0
var cycle_index: int = 0
var facing: int = 1
var is_dead: bool = false     # the player's attacks check this
var opening: bool = false     # takes more damage
var contact_cooldown: float = 0.0
var airborne: bool = false    # acts 1-2: in the air (falling or leaping)
var flying: bool = false      # act 3

var boss_name: String = "THE APEX"
var hp_multiplier: float = 1.0

var player: Node2D = null
## Which player it is after (takes turns in co-op).
var targeting := BossTarget.new()
var coliseum: Coliseum = null
var boss_bar: ProgressBar = null
var boss_panel: Control = null

# Attack data
var hit_list: Array = []          # players already hit by this attack
var dash_from: float = 0.0
var dash_to: float = 0.0
var dash_y: float = 0.0          # the surface the dash runs on
var ghost: Dictionary = {}        # the act 1 afterimage dash
var leap_from := Vector2.ZERO
var leap_to := Vector2.ZERO
var entering: bool = true         # its first leap is the entrance
var entrance_aimed: bool = false  # leap_to is set for the entrance
var aim_point := Vector2.ZERO
var target_velocity := Vector2.ZERO
var shots_left: int = 0
var snipe_total: int = 3  # beams in this snipe or strafe (the first aims longer)
var cross_centre := Vector2.ZERO
var crosses_left: int = 0
var waves_left: int = 0
var second_wave_at: float = 0.0
var volley_index: int = 0
var sweep_cooldowns: Dictionary = {}
var dive_target := Vector2.ZERO
var dive_direction := Vector2.ZERO
var dives_left: int = 0
var waves: Array = []             # crescents and shockwaves on the floor
var beams: Array = []             # fired beams fading out
var drones: Array = []


func _ready() -> void:
	add_to_group("flying_enemies")  # the rewind explosion hurts it
	player = Players.nearest(get_tree(), global_position)
	coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum

	sprite = AnimatedSprite2D.new()
	sprite.sprite_frames = get_frames()
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(sprite)

	fx = Node2D.new()
	fx.top_level = true
	fx.z_index = 6
	var glow := CanvasItemMaterial.new()
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	fx.material = glow
	fx.draw.connect(draw_fx)
	add_child(fx)

	max_hp = BossHP.calculate(player, target_fight_time, attack_uptime, min_hp, hp_multiplier, boss_name)
	hp = max_hp
	var run := get_tree().get_first_node_in_group("run")
	if run != null:
		boss_panel = run.call("claim_boss_panel", self)
	if boss_panel != null:
		boss_bar = boss_panel.get_node("Bar") as ProgressBar
	update_boss_bar()

	# Entrance: a leap slam from above the arena onto the player's spot
	set_facing(1)
	airborne = true
	set_state("intro", entrance_windup)
	play("leap")
	sprite.frame = 4
	if player != null:
		aim_entrance()


## The sheet cut into animations (only the first Apex does the work).
static func get_frames() -> SpriteFrames:
	if cached_frames != null:
		return cached_frames
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	var index := 0
	for anim in ANIMS:
		frames.add_animation(anim[0])
		frames.set_animation_speed(anim[0], anim[2])
		frames.set_animation_loop(anim[0], anim[3])
		for i in int(anim[1]):
			var atlas := AtlasTexture.new()
			atlas.atlas = SHEET
			atlas.region = Rect2((index % COLUMNS) * CELL, (index / COLUMNS) * CELL, CELL, CELL)
			frames.add_frame(anim[0], atlas)
			index += 1
	cached_frames = frames
	return frames


## Plays an animation, using the act's version of it (sniper legs, etc.).
func play(anim: String) -> void:
	var anim_name := anim
	if act >= 2:
		match anim:
			"idle_blade":
				anim_name = "idle_sniper"
			"walk_blade":
				anim_name = "walk_sniper"
			"dash_windup", "dash", "dash_recover":
				anim_name = anim + "_s"
	if sprite.animation != anim_name or not sprite.is_playing():
		sprite.play(anim_name)


func set_state(new_state: String, length: float) -> void:
	state = new_state
	state_time = 0.0
	state_length = length
	opening = false


func set_facing(dir: int) -> void:
	facing = 1 if dir >= 0 else -1
	sprite.flip_h = facing < 0
	# Not centered: when flipped, the feet move inside the cell
	sprite.offset = Vector2(-FEET.x if facing > 0 else -(CELL - FEET.x), -FEET.y)


func face(x: float) -> void:
	if absf(x - global_position.x) > 4.0:
		set_facing(1 if x > global_position.x else -1)


func get_body_centre() -> Vector2:
	return global_position + Vector2(0, -110)


func get_muzzle() -> Vector2:
	return global_position + Vector2(facing * 170.0, -152.0)


## The scope-eye on the shoulder (the sweep beam comes out of it).
func get_eye() -> Vector2:
	return global_position + Vector2(facing * 15.0, -160.0)


# ---------------------------------------------------------------------------
# Every frame
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	state_time += delta
	player = targeting.update(get_tree(), global_position, delta)
	update_waves(delta)
	update_ghost(delta)
	update_beams(delta)
	drones = drones.filter(func(d): return is_instance_valid(d) and not d.get("is_dead"))
	fx.queue_redraw()

	if is_dead:
		return
	if player == null or player.get("is_dead"):
		if not flying:
			apply_ground(delta)
		return

	match state:
		"intro":
			update_intro(delta)
		"idle":
			update_idle(delta)
		"transform":
			update_transform(delta)
		"takeoff":
			update_takeoff(delta)
		# Blade
		"dash_windup", "dash", "dash_recover":
			update_dash(delta)
		"wave":
			update_wave_attack(delta)
		"leap_windup", "leap_air", "slam":
			update_leap(delta)
		# Sniper
		"snipe_aim", "snipe_lock", "snipe_fire":
			update_snipe(delta)
		"cross":
			update_cross(delta)
		"sweep_warn", "sweep", "overheat":
			update_sweep(delta)
		# Swarm
		"dive_setup", "dive_charge", "dive", "grounded":
			update_dive(delta)
		"drones":
			update_drones(delta)
		"volley":
			update_volley(delta)

	if not flying and state != "intro" and state != "leap_air" and state != "dive" and state != "dash":
		apply_ground(delta)
	keep_inside_arena()
	check_contact_damage(delta)


## Feet on the ground (floor, pillar or platform): falls with gravity off
## edges, steps up onto low pillars. Never while falling: then only ground
## at or below its feet counts (it drops in just under the ceiling, which
## would otherwise count as a pillar to step up onto).
func apply_ground(delta: float) -> void:
	var ground := floor_y_at(global_position.x, INF, 0.0 if airborne else 124.0)
	if global_position.y < ground - 1.0:
		airborne = true
		velocity.y += gravity * delta
		global_position.y = minf(global_position.y + velocity.y * delta, ground)
	else:
		global_position.y = move_toward(global_position.y, ground, 1200.0 * delta)
		if airborne:
			airborne = false
			velocity.y = 0.0
			on_landed()
	if not airborne:
		velocity.y = 0.0


## Top of the first ground (floor, pillar or platform) under x, looking down
## from "from_y" (default: its own feet). It can step up to "step_up" pixels
## (low pillars); the arena always leaves 2 empty tiles above anything you
## can stand on, so it never snaps onto a platform over its head.
func floor_y_at(x: float, from_y: float = INF, step_up: float = 124.0) -> float:
	if coliseum == null:
		return global_position.y
	if from_y == INF:
		from_y = global_position.y
	var area := coliseum.get_inner_rect()
	var y := from_y - step_up
	while y < area.end.y:
		var cell := coliseum.world_to_cell(Vector2(x, y))
		if is_ground_cell(cell):
			return coliseum.cell_to_world(cell - Vector2i(0, 1)).y
		y += 16.0
	return area.end.y


func is_ground_cell(cell: Vector2i) -> bool:
	if not coliseum.is_inside(cell.x, cell.y):
		return true
	var kind: int = coliseum.grid[cell.y][cell.x]
	return kind == Coliseum.SOLID or kind == Coliseum.PLATFORM


## Where the player's feet are, and the ground under them (they may be jumping).
func player_feet() -> Vector2:
	return player.global_position + Vector2(0, 64)


func player_ground_y() -> float:
	var feet := player_feet()
	return floor_y_at(feet.x, feet.y, 8.0)


## True when the player is on another level (a platform above, or the floor
## below while it stands on a platform): the blade attacks can't reach.
func player_on_other_level() -> bool:
	return absf(player_ground_y() - global_position.y) > 90.0


func keep_inside_arena() -> void:
	if coliseum == null:
		return
	var area := coliseum.get_inner_rect()
	global_position.x = clampf(global_position.x, area.position.x + 80.0, area.end.x - 80.0)
	if flying:
		global_position.y = clampf(global_position.y, area.position.y + 230.0, area.end.y)


## On a platform, keeps x on it (so it doesn't dash or walk off its edge).
## On the floor it changes nothing (it runs over the low pillars).
func clamp_to_platform(x: float) -> float:
	if coliseum == null or global_position.y >= coliseum.get_inner_rect().end.y - 140.0:
		return x
	var cell := coliseum.world_to_cell(global_position - Vector2(0, 8))
	var run := coliseum.get_floor_run(cell)
	var half := Coliseum.TILE_SIZE / 2.0
	var left := coliseum.cell_to_world(Vector2i(run.x, cell.y)).x - half + 30.0
	var right := coliseum.cell_to_world(Vector2i(run.y, cell.y)).x + half - 30.0
	if left > right:
		return global_position.x
	return clampf(x, left, right)


func arena_x(x: float) -> float:
	if coliseum == null:
		return x
	var area := coliseum.get_inner_rect()
	return clampf(x, area.position.x + 80.0, area.end.x - 80.0)


func on_landed() -> void:
	if state != "transform":
		play("idle_blade")


## Where the entrance leap lands: under the player, like a normal leap.
func aim_entrance() -> void:
	leap_to = Vector2(arena_x(player.global_position.x), 0.0)
	leap_to.y = player_ground_y()
	face(leap_to.x)
	entrance_aimed = true


## Entrance: waits above the arena (it can't be hurt yet) while the red
## circle marks the landing spot, then leap-slams down onto it.
func update_intro(_delta: float) -> void:
	if not entrance_aimed:
		aim_entrance()  # there was no player yet when it spawned
	if state_time >= state_length:
		leap_from = global_position
		set_state("leap_air", entrance_leap_time)
		airborne = true
		Audio.play("boss_charge")


# ---------------------------------------------------------------------------
# Between attacks
# ---------------------------------------------------------------------------

func start_idle() -> void:
	var pause: float = pause_times[act - 1]
	if enraged:
		pause *= 0.6
	set_state("idle", pause)
	hit_list.clear()
	play("fly" if flying else "idle_blade")


func update_idle(delta: float) -> void:
	if flying:
		var sway := sin(Time.get_ticks_msec() / 1000.0 * 0.9) * 160.0
		float_towards(player.global_position + Vector2(sway, -hover_height), delta, fly_speed)
		face(player.global_position.x)
	else:
		# Keeps a distance: close for the blade, far for the sniper
		var distance := 260.0 if act == 1 else 460.0
		var side := 1.0 if global_position.x > player.global_position.x else -1.0
		var wanted := arena_x(player.global_position.x + side * distance)
		if not player_on_other_level():
			wanted = clamp_to_platform(wanted)  # stays up there with the player
		var dx := wanted - global_position.x
		if absf(dx) > 20.0:
			global_position.x += signf(dx) * minf(walk_speed * delta, absf(dx))
			play("walk_blade")
		else:
			play("idle_blade")
		face(player.global_position.x)
	if state_time >= state_length and not airborne:
		start_next_attack()


## After an attack: often chains straight into the next one, else a short pause.
func finish_attack() -> void:
	sprite.speed_scale = 1.0
	if randf() < combo_chance:
		start_next_attack()
	else:
		start_idle()


## Touching its body hurts, except during the openings (and while it
## can't be hit: intro, transform).
func check_contact_damage(delta: float) -> void:
	contact_cooldown -= delta
	if contact_damage <= 0 or contact_cooldown > 0.0 or opening or state in ["intro", "transform", "dying"]:
		return
	var body := Rect2(global_position + Vector2(-55, -210), Vector2(110, 210)).grow(18)
	for target in Players.alive(get_tree()):
		if body.has_point(target.global_position) and Coliseum.reaches(self, get_body_centre(), target):
			contact_cooldown = 0.8
			target.call("take_damage", contact_damage)
			return


func start_next_attack() -> void:
	var cycle: Array = CYCLES[act]
	var attack: String = cycle[cycle_index % cycle.size()]
	cycle_index += 1
	hit_list.clear()
	# The player is on another level (up on a platform, or down below):
	# the blade leaps there, the sniper shoots instead of dashing.
	if not flying and player_on_other_level():
		if act == 1:
			attack = "leap"
		elif attack == "dash":
			attack = "snipe"
	match attack:
		"dash":
			start_dash()
		"wave":
			set_state("wave", 0.75)
			waves_left = 2
			face(player.global_position.x)
			play("slash_wave")
			sprite.speed_scale = 0.85  # a slightly slower raise: the warning
			Audio.play("boss_charge")
		"leap":
			start_leap()
		"snipe":
			shots_left = 4 if Difficulty.is_impossible() else 3  # IMPOSSIBLE: one more
			snipe_total = shots_left
			start_snipe()
		"cross":
			crosses_left = 2
			cross_centre = player.global_position
			set_state("cross", cross_warning)
			play("aim")
			Audio.play("boss_beam_warn")
		"sweep":
			start_sweep()
		"dive":
			dives_left = 3 if enraged else 2
			start_dive_setup()
		"drones":
			if drones.size() >= max_drones:
				start_dive_setup()  # enough drones: dive instead
				dives_left = 1
			else:
				set_state("drones", 0.7)
				play("drone_release")
				Audio.play("summon")
		"volley":
			start_volley()
		"strafe":
			shots_left = 3
			snipe_total = 3
			start_snipe()


# ---------------------------------------------------------------------------
# Act 1: Dash Slash
# ---------------------------------------------------------------------------

func start_dash() -> void:
	face(player.global_position.x)
	dash_from = global_position.x
	dash_y = global_position.y
	dash_to = choose_dash_end()
	set_state("dash_windup", dash_windup)
	play("dash_windup")
	Audio.play("boss_charge")


## Where the dash ends: just past the player (dash_overshoot), at most
## dash_max_distance away, and always on ground at its own height. It flies
## over gaps between platforms of the same height, so if the player is on the
## next platform, it ends there. If the wanted spot has no ground, it ends at
## the closest spot before it that has.
func choose_dash_end() -> float:
	var dir := float(facing)
	var wanted := player.global_position.x + dir * dash_overshoot
	wanted = clampf(wanted, dash_from - dash_max_distance, dash_from + dash_max_distance)
	if (wanted - dash_from) * dir < 160.0:
		wanted = dash_from + dir * 160.0  # always a real lunge
	var x := arena_x(wanted)
	while (x - dash_from) * dir > 8.0:
		if can_stand_at(x):
			return x
		x -= dir * 16.0
	return dash_from


## True if the Apex can end a dash at x: there's ground under its feet at the
## dash's height (or a low pillar it steps onto), not a gap.
func can_stand_at(x: float) -> bool:
	for offset in [-24.0, 0.0, 24.0]:
		if floor_y_at(x + offset, dash_y) > dash_y + 8.0:
			return false
	return true


func update_dash(delta: float) -> void:
	match state:
		"dash_windup":
			if state_time >= state_length:
				set_state("dash", 1.0)
				play("dash")
				Audio.play("dash")
				Audio.play("enemy_slash")
		"dash":
			var before := global_position.x
			global_position.x = move_toward(global_position.x, dash_to, dash_speed * delta)
			# Follows the ground (pillars), but flies straight over gaps
			var ground := floor_y_at(global_position.x, dash_y)
			global_position.y = ground if ground <= dash_y + 8.0 else dash_y
			hit_low(before, global_position.x, global_position.y, dash_damage, hit_list)
			if is_equal_approx(global_position.x, dash_to) or state_time >= state_length:
				set_state("dash_recover", dash_recover_time)
				opening = true
				play("dash_recover")
				# IMPOSSIBLE: Apex predator, the ghost dash from full HP
				if act == 1 and (hp <= max_hp * afterimage_at or Difficulty.is_impossible()):
					ghost = {"from": dash_from, "to": dash_to, "x": dash_from, "y": dash_y,
						"wait": 0.35, "dir": facing, "hits": []}
		"dash_recover":
			opening = true
			if state_time >= state_length:
				finish_attack()


## Damages the players between x1 and x2 whose feet are close above
## "ground" (the surface the dash runs on).
func hit_low(x1: float, x2: float, ground: float, damage: int, already: Array) -> void:
	for target in Players.alive(get_tree()):
		if already.has(target):
			continue
		var x: float = target.global_position.x
		var feet: float = target.global_position.y + 64.0
		if x >= minf(x1, x2) - 60.0 and x <= maxf(x1, x2) + 60.0 \
				and feet > ground - dash_hit_height and feet < ground + 24.0 \
				and Coliseum.reaches(self, get_body_centre(), target):
			already.append(target)
			target.call("take_damage", damage)


## The red afterimage: waits, then repeats the same dash.
func update_ghost(delta: float) -> void:
	if ghost.is_empty() or is_dead:
		ghost = {}
		return
	if ghost.wait > 0.0:
		ghost.wait -= delta
		if ghost.wait <= 0.0:
			Audio.play("dash")
		return
	var before: float = ghost.x
	ghost.x = move_toward(ghost.x, ghost.to, dash_speed * delta)
	hit_low(before, ghost.x, ghost.y, dash_damage, ghost.hits)
	if is_equal_approx(ghost.x, ghost.to):
		ghost = {}


# ---------------------------------------------------------------------------
# Act 1: Crescent Wave
# ---------------------------------------------------------------------------

## Two crescents: the second one 0.2 s after the first (jump twice).
func update_wave_attack(_delta: float) -> void:
	if sprite.animation == "slash_wave" and sprite.frame >= 3 and waves_left == 2:
		sprite.speed_scale = 1.0
		waves_left = 1
		second_wave_at = state_time + 0.2
		Audio.play("enemy_slash")
		spawn_wave(global_position.x + facing * 60.0, facing, wave_speed, wave_height, wave_damage, RED)
	elif waves_left == 1 and state_time >= second_wave_at:
		waves_left = 0
		Audio.play("enemy_slash")
		spawn_wave(global_position.x + facing * 60.0, facing, wave_speed, wave_height, wave_damage, RED)
	if state_time >= state_length:
		finish_attack()


## Something that runs along the ground (crescent or shockwave). It starts
## on the surface the Apex stands on, climbs low pillars and falls off edges.
func spawn_wave(x: float, dir: int, speed: float, height: float, damage: int, color: Color) -> void:
	waves.append({"x": x, "y": global_position.y, "dir": dir, "speed": speed, "height": height, "damage": damage,
		"color": color, "life": 0.0, "hits": []})


func update_waves(delta: float) -> void:
	var area := coliseum.get_inner_rect() if coliseum != null else Rect2(-9999, -9999, 19999, 19999)
	for wave in waves:
		wave.life += delta
		var before: float = wave.x
		wave.x += wave.dir * wave.speed * delta
		wave.y = floor_y_at(wave.x, wave.y)
		for target in Players.alive(get_tree()):
			if wave.hits.has(target):
				continue
			var x: float = target.global_position.x
			var feet: float = target.global_position.y + 64.0
			if x >= minf(before, wave.x) - 34.0 and x <= maxf(before, wave.x) + 34.0 \
					and feet > wave.y - wave.height and feet < wave.y + 24.0 \
					and Coliseum.reaches(self, Vector2(wave.x, wave.y - 20.0), target):
				wave.hits.append(target)
				target.call("take_damage", wave.damage)
	waves = waves.filter(func(w): return w.x > area.position.x and w.x < area.end.x and w.life < 4.0)


# ---------------------------------------------------------------------------
# Act 1: Leap Strike
# ---------------------------------------------------------------------------

func start_leap() -> void:
	leap_to = Vector2(arena_x(player.global_position.x), 0.0)
	leap_to.y = player_ground_y()  # it follows the player up onto platforms
	set_state("leap_windup", leap_windup)
	face(leap_to.x)
	play("leap")
	Audio.play("boss_charge")


func update_leap(delta: float) -> void:
	match state:
		"leap_windup":
			if state_time >= state_length:
				leap_from = global_position
				set_state("leap_air", leap_time)
				airborne = true
				Audio.play("dash")
		"leap_air":
			var k := minf(state_time / state_length, 1.0)
			var pos := leap_from.lerp(leap_to, k)
			pos.y -= sin(k * PI) * 280.0
			global_position = pos
			if k >= 1.0:
				airborne = false
				slam(leap_radius, leap_damage)
				set_state("slam", 1.2 if entering else 0.8)
				play("slam")
				if entering:
					Audio.play("boss_roar")
		"slam":
			if state_time >= state_length:
				if entering:
					entering = false
					start_idle()  # a breather after the entrance, no combo
				else:
					finish_attack()


## Lands hard: hurts around, shockwaves both ways, the camera shakes.
func slam(radius: float, damage: int) -> void:
	Audio.play("boss_slam")
	shake(12.0, 0.45)
	var centre := global_position + Vector2(0, -50)
	for target in Players.alive(get_tree()):
		if not hit_list.has(target) and target.global_position.distance_to(centre) <= radius \
				and Coliseum.reaches(self, centre, target):
			hit_list.append(target)
			target.call("take_damage", damage)
	var color := AMBER if act == 3 else RED
	for dir in [-1, 1]:
		spawn_wave(global_position.x + dir * 40.0, dir, shockwave_speed, shockwave_height, shockwave_damage, color)
	spawn_explosion(global_position + Vector2(0, -10), 2.5)


# ---------------------------------------------------------------------------
# Act 2: beams
# ---------------------------------------------------------------------------

func start_snipe() -> void:
	aim_point = player.global_position
	target_velocity = Vector2.ZERO
	var first := shots_left == snipe_total or act == 3
	set_state("snipe_aim", aim_time if first else aim_time * 0.65)
	if act == 3:
		state_length = strafe_aim_time
	play("fly" if flying else "aim")
	face(player.global_position.x)
	Audio.play("boss_beam_warn")


func update_snipe(delta: float) -> void:
	if flying:
		float_towards(player.global_position + Vector2(-facing * 300.0, -hover_height), delta, fly_speed * 0.4)
	match state:
		"snipe_aim":
			# Follows where the player is going (dashes don't fool it, slowly)
			if not player.get("is_dashing"):
				target_velocity = target_velocity.lerp(player.get("velocity") as Vector2, minf(4.0 * delta, 1.0))
			var lead := (target_velocity * (state_length - state_time + lock_time) * 0.45).limit_length(160.0)
			aim_point = aim_point.move_toward(player.global_position + lead, aim_follow_speed * delta)
			face(aim_point.x)
			if state_time >= state_length:
				set_state("snipe_lock", lock_time)
				Audio.play("boss_beam_warn")
		"snipe_lock":
			if state_time >= state_length:
				fire_beam(get_muzzle(), (aim_point - get_muzzle()).normalized(), laser_damage)
				play("fire_fly" if flying else "fire")
				shots_left -= 1
				set_state("snipe_fire", 0.2)
		"snipe_fire":
			if state_time >= state_length:
				if shots_left > 0:
					start_snipe()
				else:
					finish_attack()


## Fires a map-wide beam: hurts every player it touches, then fades.
func fire_beam(from: Vector2, direction: Vector2, damage: int) -> void:
	var points := beam_points(from, direction)
	Audio.play("boss_beam")
	for target in Players.alive(get_tree()):
		var closest := Geometry2D.get_closest_point_to_segment(target.global_position, points[0], points[1])
		if closest.distance_to(target.global_position) <= beam_width / 2.0 + hit_margin:
			target.call("take_damage", damage)
	beams.append({"a": points[0], "b": points[1], "time": 0.0, "color": CYAN})


## From "from" along "direction" to the edge of the arena (through everything).
func beam_points(from: Vector2, direction: Vector2) -> Array:
	if direction == Vector2.ZERO:
		direction = Vector2(facing, 0)
	var area := coliseum.get_inner_rect().grow(64) if coliseum != null else Rect2(from - Vector2(3000, 3000), Vector2(6000, 6000))
	var best := 4000.0
	if direction.x > 0.001:
		best = minf(best, (area.end.x - from.x) / direction.x)
	elif direction.x < -0.001:
		best = minf(best, (area.position.x - from.x) / direction.x)
	if direction.y > 0.001:
		best = minf(best, (area.end.y - from.y) / direction.y)
	elif direction.y < -0.001:
		best = minf(best, (area.position.y - from.y) / direction.y)
	return [from, from + direction * maxf(best, 0.0)]


## A whole line through "centre" (both ways to the arena edges).
func line_through(centre: Vector2, direction: Vector2) -> Array:
	var forward := beam_points(centre, direction)
	var back := beam_points(centre, -direction)
	return [back[1], forward[1]]


func update_beams(delta: float) -> void:
	for beam in beams:
		beam.time += delta
	beams = beams.filter(func(b): return b.time < 0.3)


## An X through the player's spot, then a + through where they went.
func update_cross(_delta: float) -> void:
	if state_time >= state_length:
		for dir in get_cross_directions():
			var line := line_through(cross_centre, dir)
			fire_beam(line[0], (line[1] - line[0]).normalized(), laser_damage)
		play("fire")
		crosses_left -= 1
		if crosses_left > 0:
			cross_centre = player.global_position
			set_state("cross", cross_warning * 0.8)
			Audio.play("boss_beam_warn")
		else:
			finish_attack()


## The X first, then the + (crosses_left counts down from 2).
func get_cross_directions() -> Array:
	if crosses_left >= 2:
		return [Vector2(1, 1).normalized(), Vector2(1, -1).normalized()]
	return [Vector2.RIGHT, Vector2.DOWN]


func start_sweep() -> void:
	face(player.global_position.x)
	sweep_cooldowns.clear()
	set_state("sweep_warn", sweep_warning)
	play("sweep")
	Audio.play("boss_charge")


func sweep_angle(k: float) -> float:
	# Turns towards the side it faces: up -> forward -> a bit down
	var total := deg_to_rad(125.0)
	return -PI / 2.0 + total * k if facing > 0 else -PI / 2.0 - total * k


func update_sweep(_delta: float) -> void:
	match state:
		"sweep_warn":
			if state_time >= state_length:
				set_state("sweep", sweep_time)
				Audio.play("boss_beam")
		"sweep":
			var direction := Vector2.from_angle(sweep_angle(state_time / state_length))
			var points := beam_points(get_eye(), direction)
			for target in Players.alive(get_tree()):
				if sweep_cooldowns.get(target, 0.0) > Time.get_ticks_msec() / 1000.0:
					continue
				var closest := Geometry2D.get_closest_point_to_segment(target.global_position, points[0], points[1])
				if closest.distance_to(target.global_position) <= beam_width / 2.0 + hit_margin:
					sweep_cooldowns[target] = Time.get_ticks_msec() / 1000.0 + 0.6
					target.call("take_damage", sweep_damage)
			if state_time >= state_length:
				set_state("overheat", overheat_time)
				opening = true
				play("overheat")
				Audio.play("boss_slam")
		"overheat":
			opening = true
			var flash := 0.5 + 0.5 * sin(state_time * 12.0)
			sprite.self_modulate = Color(1.0, 0.75 + 0.25 * flash, 0.5 + 0.5 * flash)
			if state_time >= state_length:
				sprite.self_modulate = Color.WHITE
				start_idle()


# ---------------------------------------------------------------------------
# Act 3: flying
# ---------------------------------------------------------------------------

func float_towards(target: Vector2, delta: float, speed: float) -> void:
	var wanted := (target - global_position).limit_length(speed)
	velocity = velocity.lerp(wanted, minf(2.5 * delta, 1.0))
	global_position += velocity * delta


func start_dive_setup() -> void:
	set_state("dive_setup", 0.7)
	play("fly")


func update_dive(delta: float) -> void:
	match state:
		"dive_setup":
			# A 45 degree spot above the player, on the side it already is
			var side := 1.0 if global_position.x > player.global_position.x else -1.0
			var spot := player.global_position + Vector2(side * 260.0, -220.0)
			if coliseum != null:
				var area := coliseum.get_inner_rect()
				spot.x = clampf(spot.x, area.position.x + 90.0, area.end.x - 90.0)
				spot.y = maxf(spot.y, area.position.y + 240.0)
			float_towards(spot, delta * 2.0, fly_speed * 2.2)
			face(player.global_position.x)
			if state_time >= state_length or global_position.distance_to(spot) < 30.0:
				# Aims a little ahead of where the player is going
				var going: Vector2 = Vector2.ZERO if player.get("is_dashing") else player.get("velocity")
				dive_target = player.global_position + Vector2(0, 64) + Vector2(going.x, 0) * dive_prediction
				dive_direction = (dive_target - get_body_centre()).normalized()
				if dive_direction.y < 0.35:  # always downwards
					dive_direction = Vector2(signf(dive_direction.x + 0.001), 1.0).normalized()
				set_state("dive_charge", dive_charge)
				play("dive_charge")
				Audio.play("boss_charge")
		"dive_charge":
			velocity = velocity.lerp(Vector2.ZERO, minf(10.0 * delta, 1.0))
			if state_time >= state_length:
				set_state("dive", 2.0)
				play("dive")
				Audio.play("dash")
		"dive":
			var before_y := global_position.y
			global_position += dive_direction * dive_speed * delta
			for target in Players.alive(get_tree()):
				if not hit_list.has(target) and target.global_position.distance_to(get_body_centre()) < 95.0 \
						and Coliseum.reaches(self, get_body_centre(), target):
					hit_list.append(target)
					target.call("take_damage", dive_damage)
			var ground := floor_y_at(global_position.x, before_y, 0.0)  # lands on platforms too
			if global_position.y >= ground or state_time >= state_length:
				global_position.y = ground
				velocity = Vector2.ZERO
				slam(leap_radius, dive_damage)
				dives_left -= 1
				if dives_left > 0:
					set_state("grounded", 0.25)  # a quick bounce into the next dive
				else:
					set_state("grounded", grounded_time)
					opening = true
				play("grounded")
		"grounded":
			opening = dives_left <= 0
			if state_time >= state_length:
				hit_list.clear()
				if dives_left > 0:
					start_dive_setup()
				else:
					set_state("takeoff", 0.4)
					play("fly")


func update_takeoff(delta: float) -> void:
	float_towards(global_position + Vector2(0, -300), delta * 2.0, fly_speed * 1.5)
	if state_time >= state_length:
		start_idle()


func update_drones(delta: float) -> void:
	float_towards(player.global_position + Vector2(0, -hover_height - 40.0), delta, fly_speed * 0.5)
	if sprite.frame >= 3 and state_time > 0.3 and not hit_list.has(self):
		hit_list.append(self)  # (only once per release)
		var count := mini(3, max_drones - drones.size())
		for i in count:
			spawn_drone(global_position + Vector2(-facing * 90.0 + (i - 1) * 50.0, -40.0 + i * 20.0))
	if state_time >= state_length:
		finish_attack()


func spawn_drone(where: Vector2) -> void:
	if drone_scene == null:
		return
	var drone := drone_scene.instantiate() as Node2D
	drone.set("max_hp", drone_hp)
	drone.set("score_value", drone_score)
	drone.set("first_attack_delay", 0.6)
	drone.scale = Vector2(0.8, 0.8)
	get_tree().current_scene.add_child(drone)
	drone.global_position = where
	drones.append(drone)


# ---------------------------------------------------------------------------
# Act 3: Stinger Volley
# ---------------------------------------------------------------------------

## The stinger glows (the warning), then fires fans of needles at the
## player: one fan per entry of volley_times, each fan a bit rotated so the
## gaps move.
func start_volley() -> void:
	volley_index = 0
	set_state("volley", volley_times[volley_times.size() - 1] + 0.35)
	play("drone_release")  # the tail curls forward
	face(player.global_position.x)
	Audio.play("boss_charge")


func update_volley(delta: float) -> void:
	float_towards(player.global_position + Vector2(-facing * 260.0, -hover_height), delta, fly_speed * 0.4)
	face(player.global_position.x)
	if volley_index < volley_times.size() and state_time >= volley_times[volley_index]:
		fire_needle_fan(volley_index % 2 == 1)
		volley_index += 1
	if state_time >= state_length:
		finish_attack()


func get_stinger() -> Vector2:
	return global_position + Vector2(-facing * 70.0, -40.0)


func fire_needle_fan(shifted: bool) -> void:
	var from := get_stinger()
	var aim := (player.global_position - from).angle()
	var spread := deg_to_rad(volley_spread)
	var step := spread / (volley_count - 1)
	if shifted:
		aim += step / 2.0  # the gaps of this fan are where the needles were
	Audio.play("plasma_shot")
	for i in volley_count:
		var angle := aim - spread / 2.0 + step * i
		var needle := needle_scene.instantiate() as Node2D
		needle.set("homing_time", 0.0)
		needle.modulate = Color(1.0, 0.75, 0.3)
		get_tree().current_scene.add_child(needle)
		needle.global_position = from
		needle.call("launch", Vector2.from_angle(angle), volley_speed, volley_damage)


func clear_drones() -> void:
	for drone in drones:
		if is_instance_valid(drone) and drone.has_method("explode"):
			drone.call("explode", false)
	drones.clear()


# ---------------------------------------------------------------------------
# Acts
# ---------------------------------------------------------------------------

func start_transform(new_act: int) -> void:
	act = new_act
	set_state("transform", 2.5)
	sprite.self_modulate = Color.WHITE
	sprite.speed_scale = 1.0
	ghost = {}
	waves.clear()
	clear_drones()
	velocity = Vector2.ZERO
	# Clears the enemy projectiles too
	var run := get_tree().get_first_node_in_group("run")
	if run != null:
		run.call("wipe_mobs")
	Audio.play("boss_roar")
	shake(14.0, 0.8)
	sprite.play("transform_eye" if act == 2 else "transform_wings")
	if boss_bar != null:
		boss_bar.modulate = ACT_COLORS[act]
	cycle_index = 0


func update_transform(_delta: float) -> void:
	if state_time >= state_length and not airborne:
		if act == 3:
			flying = true
			set_state("takeoff", 0.8)
			play("fly")
		else:
			start_idle()


func shake(strength: float, duration: float) -> void:
	get_tree().call_group("coop_camera", "shake", strength, duration)


# ---------------------------------------------------------------------------
# Health
# ---------------------------------------------------------------------------

func take_damage(amount: int) -> void:
	if is_dead or state == "intro" or state == "transform":
		return
	var damage := float(amount)
	if Players.last_hit_melee:
		damage *= melee_damage_multiplier
	if opening:
		damage *= opening_damage_multiplier
	var before := hp
	hp = maxi(hp - int(damage), 0)
	Audio.play("enemy_hit")
	if state != "overheat":
		sprite.self_modulate = Color(2.0, 2.0, 2.0)
		create_tween().tween_property(sprite, "self_modulate", Color.WHITE, 0.15)

	# Acts change at their HP (a big hit can't skip an act)
	if act == 1 and hp <= max_hp * act_two_at:
		hp = maxi(hp, int(max_hp * act_two_at))
		update_boss_bar()
		start_transform(2)
		return
	if act == 2 and hp <= max_hp * act_three_at:
		hp = maxi(hp, int(max_hp * act_three_at))
		update_boss_bar()
		start_transform(3)
		return
	var enrage_line := get_enrage_at()
	if not enraged and act == 3 and hp <= max_hp * enrage_line and before > max_hp * enrage_line:
		enraged = true
		Audio.play("boss_roar")
		shake(8.0, 0.4)
		sprite.modulate = Color(1.0, 0.75, 0.7)
	update_boss_bar()
	if hp == 0:
		die()


func update_boss_bar() -> void:
	if boss_bar != null:
		boss_bar.max_value = max_hp
		boss_bar.value = hp


## Explodes in a chain while the death animation plays.
func die() -> void:
	is_dead = true
	state = "dying"
	opening = false
	collision_layer = 0
	ghost = {}
	waves.clear()
	clear_drones()
	sprite.self_modulate = Color.WHITE
	sprite.speed_scale = 1.0
	sprite.play("death")
	Audio.play("boss_death")
	shake(16.0, 1.6)
	get_tree().call_group("run", "boss_defeated", score_value, global_position)
	for i in 8:
		spawn_explosion(get_body_centre() + Vector2(randf_range(-90, 90), randf_range(-90, 70)), 2.5)
		await get_tree().create_timer(0.2, false).timeout
		if not is_inside_tree():
			return
	spawn_explosion(get_body_centre(), 6.0)
	if boss_panel != null:
		boss_panel.create_tween().tween_property(boss_panel, "modulate:a", 0.0, 0.6)
	await get_tree().create_timer(0.7, false).timeout
	queue_free()


func _exit_tree() -> void:
	clear_drones()
	var run := get_tree().get_first_node_in_group("run") if is_inside_tree() else null
	if run != null and boss_panel != null:
		run.call("release_boss_panel", boss_panel)


func spawn_explosion(where: Vector2, size: float) -> void:
	if explosion_scene == null:
		return
	var explosion := explosion_scene.instantiate() as Node2D
	get_tree().current_scene.add_child(explosion)
	explosion.global_position = where
	explosion.modulate = Color(1.0, 0.5, 0.35)
	explosion.scale = Vector2(size, size)


# ---------------------------------------------------------------------------
# Warnings, beams and waves (drawn by the fx node, additive, world space)
# ---------------------------------------------------------------------------

func draw_fx() -> void:
	var blink := int(Time.get_ticks_msec() / 70.0) % 2 == 0
	match state:
		"dash_windup":
			var k := state_time / state_length
			floor_line(dash_from, dash_to, RED, 3.0 + k * 9.0, 0.35 + k * 0.5)
		"intro", "leap_windup", "leap_air":
			if state != "intro" or entrance_aimed:  # the entrance is aimed once there is a player
				var k := 1.0
				if state != "leap_air":
					k = minf(state_time / state_length, 1.0)
				fx.draw_arc(leap_to + Vector2(0, -6), leap_radius, PI, TAU, 32, with_alpha(RED, 0.8), 4.0, true)
				fx.draw_arc(leap_to + Vector2(0, -6), leap_radius * k, PI, TAU, 32, with_alpha(RED, 0.35), 10.0, true)
				fx.draw_line(leap_to + Vector2(-leap_radius, -4), leap_to + Vector2(leap_radius, -4), with_alpha(RED, 0.9), 5.0, true)
		"snipe_aim", "snipe_lock":
			var points := beam_points(get_muzzle(), (aim_point - get_muzzle()).normalized())
			var locked := state == "snipe_lock"
			var color := Color(1, 0.9, 0.9, 0.9) if locked and blink else Color(1.0, 0.25, 0.3, 0.6)
			fx.draw_line(points[0], points[1], color, 5.0 if locked else 3.0, true)
		"cross":
			var late := state_time > state_length - 0.3
			for dir in get_cross_directions():
				var line := line_through(cross_centre, dir)
				var color := Color(1, 0.9, 0.9, 0.9) if late and blink else Color(1.0, 0.25, 0.3, 0.55)
				fx.draw_line(line[0], line[1], color, 5.0 if late else 3.0, true)
			fx.draw_circle(cross_centre, 10.0, with_alpha(RED, 0.7), true, -1.0, true)
		"sweep_warn":
			var from := get_eye()
			for k in [0.0, 1.0]:
				var points := beam_points(from, Vector2.from_angle(sweep_angle(k)))
				fx.draw_line(points[0], points[1], Color(1.0, 0.25, 0.3, 0.55), 3.0, true)
			var a1 := sweep_angle(0.0)
			var a2 := sweep_angle(1.0)
			var alpha := 0.9 if blink and state_time > state_length - 0.3 else 0.45
			fx.draw_arc(from, 220.0, minf(a1, a2), maxf(a1, a2), 24, Color(1.0, 0.3, 0.3, alpha), 6.0, true)
		"sweep":
			var points := beam_points(get_eye(), Vector2.from_angle(sweep_angle(state_time / state_length)))
			draw_beam(points[0], points[1], CYAN, 1.0)
		"dive_charge":
			var start := get_body_centre()
			var end := start + dive_direction * 1400.0
			var k := state_time / state_length
			var color := Color(1, 0.95, 0.8, 0.9) if k > 0.6 and blink else with_alpha(AMBER, 0.6)
			fx.draw_line(start, end, color, 3.0 + k * 6.0, true)
		"volley":
			# The stinger charges up before each fan
			if volley_index < volley_times.size():
				var next: float = volley_times[volley_index]
				var k := clampf(1.0 - (next - state_time) / 0.3, 0.0, 1.0)
				fx.draw_circle(get_stinger(), 10.0 + k * 22.0, with_alpha(AMBER, 0.25 + k * 0.5), true, -1.0, true)
				fx.draw_circle(get_stinger(), 6.0 + k * 8.0, Color(1, 0.95, 0.8, 0.5 + k * 0.5), true, -1.0, true)

	# The afterimage: a red ghost of the dash, and its line while it waits
	if not ghost.is_empty():
		if ghost.wait > 0.0:
			floor_line(ghost.from, ghost.to, RED, 6.0, 0.5 + (0.3 if blink else 0.0))
		var region := sprite.sprite_frames.get_frame_texture("dash", 0) as AtlasTexture
		var ground: float = ghost.y
		fx.draw_set_transform(Vector2(ghost.x, ground), 0.0, Vector2(ghost.dir, 1))
		fx.draw_texture_rect_region(SHEET, Rect2(-FEET, Vector2(CELL, CELL)), region.region,
			Color(1.0, 0.2, 0.25, 0.4 if ghost.wait > 0.0 else 0.75))
		fx.draw_set_transform(Vector2.ZERO)

	for wave in waves:
		var ground: float = wave.y
		var base := Vector2(wave.x, ground)
		var h: float = wave.height
		var dir: float = wave.dir
		var fade := clampf(1.0 - (wave.life - 3.5) * 2.0, 0.0, 1.0)
		# A crescent leaning forward
		var points := PackedVector2Array()
		for i in 9:
			var t := float(i) / 8.0
			points.append(base + Vector2(dir * sin(t * PI) * h * 0.45, -t * h))
		fx.draw_polyline(points, with_alpha(wave.color, 0.35 * fade), 16.0, true)
		fx.draw_polyline(points, with_alpha(wave.color, 0.9 * fade), 6.0, true)
		fx.draw_polyline(points, Color(1, 1, 1, 0.8 * fade), 2.0, true)
		fx.draw_line(base - Vector2(dir * 60.0, 0), base, with_alpha(wave.color, 0.5 * fade), 4.0, true)

	for beam in beams:
		draw_beam(beam.a, beam.b, beam.color, 1.0 - beam.time / 0.3)


func floor_line(x1: float, x2: float, color: Color, width: float, alpha: float) -> void:
	var y := dash_y - 6.0
	fx.draw_line(Vector2(x1, y), Vector2(x2, y), with_alpha(color, alpha * 0.4), width * 2.5, true)
	fx.draw_line(Vector2(x1, y), Vector2(x2, y), with_alpha(color, alpha), width, true)
	# Arrow head at the end
	var dir := signf(x2 - x1)
	fx.draw_line(Vector2(x2, y), Vector2(x2 - dir * 26.0, y - 18.0), with_alpha(color, alpha), width * 0.6, true)
	fx.draw_line(Vector2(x2, y), Vector2(x2 - dir * 26.0, y + 18.0), with_alpha(color, alpha), width * 0.6, true)


func draw_beam(a: Vector2, b: Vector2, color: Color, strength: float) -> void:
	fx.draw_line(a, b, with_alpha(color, 0.3 * strength), beam_width * 1.8, true)
	fx.draw_line(a, b, with_alpha(color, 0.95 * strength), beam_width * lerpf(0.2, 1.0, strength), true)
	fx.draw_line(a, b, Color(1, 1, 1, strength), beam_width * 0.3, true)
	fx.draw_circle(a, beam_width * 0.9 * strength, with_alpha(color, 0.8 * strength), true, -1.0, true)


func with_alpha(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)


## Below this part of its HP it enrages (IMPOSSIBLE: Apex predator, right
## after act 3 starts at 33%).
func get_enrage_at() -> float:
	return 0.32 if Difficulty.is_impossible() else enrage_at
