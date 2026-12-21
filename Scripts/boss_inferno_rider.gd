extends CharacterBody2D
## INFERNO RIDER - phase 2 boss: a robot skeleton on a burning motorbike.
## The RunManager brings it in at the end of phase 2 (see wave_phase.gd for
## the boss contract). It rides on the floors of the coliseum (it has
## gravity and collides with the world) and repeats: ride after the player
## for a moment (running over anyone in the way), then one attack.
##
## ALWAYS
##   chase     - if the player is far away or on another floor, it opens a
##               fire portal and comes out of another one right next to them.
##
## PHASE 1 (100% - 70%)
##   charge    - revs in place (flames flare up: the warning), then rides
##               across its floor at full speed and skids at the end. Being
##               run over hurts. The skid is an OPENING: it takes extra damage.
##   fireball  - a fireball that GROWS while it flies and then explodes:
##               the longer it flew, the bigger the blast (inferno_fireball.gd).
##   minigun   - secondary attack: a stream of small fire bullets that sweeps
##               up and down across the player and slowly follows them.
## PHASE 2 (70% - 30%): "PORTALS" - it roars and burns brighter.
##   portal    - opens a fire portal in front of itself and another one
##               somewhere else (shown in advance: that's where it comes out),
##               rides into the first and BURSTS out of the second riding.
##               It's also how it reaches a player on another floor.
##   Its rides now leave a trail of burning ground (fire_trail.gd), it can
##   double back after a charge, and fireballs split into 3 bolts.
## PHASE 3 (below 30%): "HELLRIDE"
##   hellride  - a chain of 3 portal jumps: each exit is shown before it is used.
##   slam      - secondary attack: a wheelie jump onto the player; landing
##               sends a fire wave both ways along the floor (jump over it).
##   Two fireballs at a time and less rest between attacks.
## Between phases it stops and roars (it can't be hurt during the roar).

const SHEET := preload("res://Sprites/Phase2_Boss.webp")
const FIREBALL_SCRIPT := preload("res://Scripts/inferno_fireball.gd")
const PORTAL_SCRIPT := preload("res://Scripts/fire_portal.gd")
const TRAIL_SCRIPT := preload("res://Scripts/fire_trail.gd")
const WAVE_SCRIPT := preload("res://Scripts/fire_wave.gd")
const TILE := 64.0

@export_group("Health")
## How long the fight should last for an average player (seconds).
@export var target_fight_time: float = 60.0
## Part of the time the player is really attacking.
@export var attack_uptime: float = 0.35
## Never less HP than this.
@export var min_hp: int = 2000
@export var score_value: int = 1500
## Phase 2 starts at this part of its HP, phase 3 at the next one.
@export var phase_two_at: float = 0.7
@export var phase_three_at: float = 0.3
## Damage taken is multiplied by this while it skids after a charge.
@export var opening_damage_multiplier: float = 1.25

@export_group("Riding")
@export var cruise_speed: float = 330.0
@export var charge_speed: float = 880.0
## While cruising it rides up to this close (pixels) to the player.
@export var cruise_distance: float = 130.0
## Seconds of revving before a charge (the warning). Shorter in phase 3.
@export var rev_time: float = 0.55
## Seconds of skidding after a charge (the opening).
@export var skid_time: float = 0.75
## Damage of being run over (once per ride).
@export var ride_damage: int = 130
## Seconds between attacks in phases 1, 2 and 3.
@export var rest_times: Array[float] = [0.85, 0.7, 0.5]
## It stops this far (pixels) from the end of its floor.
@export var edge_margin: float = 40.0

@export_group("Fireball")
@export var fireball_speed: float = 210.0
@export var fireball_windup: float = 0.5

@export_group("Minigun")
@export var bullet_scene: PackedScene = preload("res://Scenes/plasma_bolt.tscn")
@export var bullet_damage: int = 40
@export var bullet_speed: float = 470.0
@export var minigun_spinup: float = 0.45
@export var minigun_time: float = 1.2
## Seconds between two bullets.
@export var minigun_rate: float = 0.09
## How far (degrees) the stream sweeps up and down around the player.
@export var minigun_sweep: float = 12.0
## How fast (degrees per second) the stream turns to follow the player.
@export var minigun_tracking: float = 90.0

@export_group("Portals")
## Seconds an exit portal is shown before the boss comes out of it.
@export var portal_warning: float = 0.85
## In the hellride, each hop rides at most this long before the next portal.
@export var hop_ride_time: float = 0.75
## Farther than this (pixels, sideways) from the player, it portals next to them.
@export var chase_distance: float = 620.0
## Seconds the exit portal is shown when chasing (shorter: it's a pursuit).
@export var chase_warning: float = 0.6
## Entrance: seconds its first portal (next to the player) is shown before
## it rides out of it.
@export var entrance_warning: float = 1.0

@export_group("Safety")
## No state but dying lasts longer than this (seconds): it resets to riding.
@export var stuck_time: float = 6.0

@export_group("Slam")
@export var slam_jump_speed: float = 820.0
@export var slam_damage: int = 120
@export var slam_radius: float = 110.0

@export_group("Effects")
@export var explosion_scene: PackedScene = preload("res://Scenes/projectile_impact.tscn")

const TINTS := [Color(1, 1, 1), Color(1.15, 0.9, 0.8), Color(1.3, 0.75, 0.6)]

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var muzzle: Marker2D = $Muzzle
@onready var flames: CPUParticles2D = $Flames

var max_hp: int = 1800
var hp: int = 1800
var phase: int = 1
## intro, cruise, rev, ride, skid, fireball, minigun, portal_rev, portal_in,
## portal_travel, slam_rev, slam_air, slam_land, roar, dying
var state: String = "intro"
var state_left: float = 0.0
var state_time: float = 0.0
var is_dead: bool = false  # the player's attacks check this
var facing: int = 1
var muzzle_offset := Vector2.ZERO

## Set by the RunManager before it is added.
var boss_name: String = "INFERNO RIDER"
var hp_multiplier: float = 1.0

var player: Node2D = null
## Which player it is after: it switches between attacks in co-op.
var targeting := BossTarget.new()
var unstuck := BossUnstuck.new()  # gets it out of pits (boss_unstuck.gd)
var coliseum: Coliseum = null
var boss_bar: ProgressBar = null
var boss_panel: Control = null

# Riding
var ride_dir: int = 1
var ride_min_x: float = -INF
var ride_max_x: float = INF
var ride_time_limit: float = 3.0
var ride_hits: Array = []        # players already run over in this ride
var trail: Node2D = null
var last_flame_x: float = 0.0
var double_back: bool = false    # phase 2+: charge back once after a skid

# Attacks
var last_attack: String = ""
var fired: bool = false
var shot_timer: float = 0.0
var minigun_aim: float = 0.0
var slam_left_floor: bool = false

# Portals
var entry_portal: Node2D = null
var exit_portal: Node2D = null
var exit_position := Vector2.ZERO
var hops_left: int = 0           # hellride: portal jumps still to do
var warning_now: float = 0.85    # seconds the current exit portal is shown


func _ready() -> void:
	add_to_group("flying_enemies")  # the rewind explosion hurts it (like the other bosses)
	sprite.sprite_frames = SheetFrames.build("phase2_boss", SHEET, Vector2i(128, 128), {
		&"ride": [SheetFrames.row(0, 0, 5), 12.0, true],
		&"rev": [SheetFrames.row(1, 0, 5), 14.0, true],
		&"gun": [SheetFrames.row(2, 0, 5), 16.0, true],
		&"roar": [SheetFrames.row(3, 0, 2), 6.0, true],
		&"death": [SheetFrames.row(3, 3, 5), 3.0, false],
	})
	muzzle_offset = muzzle.position
	targeting.switch_on_timer = false  # it switches players in choose_attack()
	player = Players.nearest(get_tree(), global_position)
	coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum

	max_hp = BossHP.calculate(player, target_fight_time, attack_uptime, min_hp, hp_multiplier, boss_name)
	hp = max_hp
	var run := get_tree().get_first_node_in_group("run")
	if run != null:
		boss_panel = run.call("claim_boss_panel", self)
	if boss_panel != null:
		boss_bar = boss_panel.get_node("Bar") as ProgressBar
	update_boss_bar()

	sprite.play("ride")
	sprite.speed_scale = 0.4
	set_state("intro", 1.6)
	# Entrance: it rides out of a fire portal next to the player. Hidden
	# until then; the portal opens next frame (the scene is still adding it)
	visible = false
	collision_layer = 0
	start_entrance.call_deferred()


## Opens the entrance portal near the player (shown for entrance_warning
## seconds, then emerge() bursts out of it riding at them). With no room
## for a portal anywhere it drops in from the top of the arena instead.
func start_entrance() -> void:
	if not is_inside_tree() or is_dead:
		return
	var spot := Vector2.INF
	if player != null and is_instance_valid(player) and coliseum != null:
		spot = pick_exit_spot(global_position)
	if spot == Vector2.INF:
		visible = true
		collision_layer = 4
		return
	hops_left = 0
	warning_now = entrance_warning
	exit_portal = spawn_portal(spot)
	exit_position = spot
	global_position = spot + Vector2(0, -2)
	velocity = Vector2.ZERO
	Audio.play("boss_charge")
	set_state("portal_travel", entrance_warning)


# ---------------------------------------------------------------------------
# Every frame
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	state_left -= delta
	state_time += delta
	if state != "portal_travel":
		velocity += get_gravity() * delta
	player = targeting.update(get_tree(), global_position, delta)
	if player == null or player.get("is_dead"):
		if state == "portal_travel":
			if state_left <= 0:
				recover()  # nobody to ride at: just come back out
		elif not is_dead:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			move_and_slide()
		return

	unstuck.update(self, player, delta)

	# Safety net: no attack lasts this long, so something went wrong
	# (stuck against a wall, a portal that vanished...): back to riding.
	if state_time > stuck_time and not state in ["intro", "dying"]:
		recover()

	match state:
		"intro":
			velocity.x = 0.0
			if state_left <= 0 and is_on_floor():
				set_state("cruise", 0.6)
		"cruise":
			update_cruise()
			if state_left <= 0 and is_on_floor():
				choose_attack()
		"rev", "slam_rev", "portal_rev":
			velocity.x = move_toward(velocity.x, 0.0, 1500.0 * delta)
			if state_left <= 0:
				match state:
					"rev":
						start_ride(facing, rev_time * 4.0)
					"slam_rev":
						start_slam_jump()
					"portal_rev":
						start_portal_ride()
		"ride", "portal_in":
			update_ride(delta)
		"skid":
			velocity.x = move_toward(velocity.x, 0.0, charge_speed / skid_time * delta)
			if state_left <= 0:
				end_skid()
		"fireball":
			velocity.x = move_toward(velocity.x, 0.0, 1500.0 * delta)
			face_player()
			if not fired and state_time >= fireball_windup:
				fired = true
				throw_fireballs()
			if state_left <= 0:
				rest()
		"minigun":
			velocity.x = move_toward(velocity.x, 0.0, 1500.0 * delta)
			update_minigun(delta)
		"portal_travel":
			velocity = Vector2.ZERO
			if state_left <= 0:
				emerge()
		"slam_air":
			if not is_on_floor():
				slam_left_floor = true
			elif slam_left_floor:
				land_slam()
		"slam_land":
			velocity.x = move_toward(velocity.x, 0.0, 2000.0 * delta)
			if state_left <= 0:
				rest()
		"roar":
			velocity.x = move_toward(velocity.x, 0.0, 1500.0 * delta)
			if state_left <= 0:
				rest()
		"dying":
			velocity.x = move_toward(velocity.x, 0.0, 800.0 * delta)

	if state != "portal_travel":
		move_and_slide()


func set_state(new_state: String, seconds: float) -> void:
	state = new_state
	state_left = seconds
	state_time = 0.0


# ---------------------------------------------------------------------------
# Cruising and choosing an attack
# ---------------------------------------------------------------------------

## Rides hard at the player, stopping just in front of them. Anyone it rolls
## over at speed gets hurt.
func update_cruise() -> void:
	var side := 1.0 if global_position.x >= player.global_position.x else -1.0
	var target_x := player.global_position.x + side * cruise_distance
	# Stay on this floor, unless the player is below: then ride off the edge
	if get_player_feet().y < global_position.y + 80.0:
		var limits := get_floor_limits(global_position)
		target_x = clampf(target_x, limits.x, limits.y)
	var dx := target_x - global_position.x
	velocity.x = clampf(dx * 4.0, -cruise_speed, cruise_speed)
	face_player()
	sprite.play("ride")
	sprite.speed_scale = lerpf(0.6, 1.6, absf(velocity.x) / cruise_speed)
	if absf(velocity.x) > cruise_speed * 0.5:
		run_over_players()


func rest() -> void:
	sprite.play("ride")
	ride_hits.clear()
	set_state("cruise", rest_times[phase - 1])


## Gets out of whatever it was doing and goes back to riding (used when an
## attack can't finish: nobody left to chase, or stuck for too long).
func recover() -> void:
	hops_left = 0
	stop_trail()
	close_portals()
	visible = true
	collision_layer = 4
	rest()


## True if the player is too far away to ride to: far along the arena, or
## standing on another floor. Then it portals next to them.
func player_out_of_reach() -> bool:
	if absf(player.global_position.x - global_position.x) > chase_distance:
		return true
	var on_floor: bool = player.is_on_floor() if player.has_method("is_on_floor") else true
	return on_floor and absf(get_player_feet().y - global_position.y) > TILE * 1.5


## Out of the warp (see BossUnstuck): bursts out riding at the player.
func on_warp_arrive() -> void:
	spawn_explosion(global_position + Vector2(0, -70), 2.0)
	var dir := 1 if player.global_position.x > global_position.x else -1
	start_ride(dir, 3.0)


func choose_attack() -> void:
	# Co-op: maybe go after the other player now
	player = targeting.retarget(get_tree())
	face_player()
	# Lured into a pit between two walls: portal out to the player (or warp,
	# if there is no room for a portal there)
	if unstuck.is_trapped():
		unstuck.trapped_for = 0.0
		last_attack = "chase"
		if pick_exit_spot(global_position, true) != Vector2.INF:
			start_portal(0, true)
			return
		var spot := unstuck.find_spot(self, player)
		if spot != Vector2.INF:
			spawn_explosion(global_position + Vector2(0, -70), 2.0)
			unstuck.warp(self, spot, Color(1.4, 0.55, 0.25), on_warp_arrive)
			return
	if player_out_of_reach() and last_attack != "chase":
		last_attack = "chase"
		start_portal(0, true)
		return

	var options: Array = []
	var same_floor := absf(get_player_feet().y - global_position.y) < 80.0
	match phase:
		1:
			options = ["fireball", "minigun", "fireball"]
			if same_floor:
				options += ["charge", "charge", "charge"]
		2:
			options = ["fireball", "fireball", "minigun", "portal", "portal"]
			if same_floor:
				options += ["charge", "charge", "charge"]
		3:
			options = ["fireball", "minigun", "hellride", "hellride", "slam", "slam"]
			if same_floor:
				options += ["charge", "charge"]
	if not can_see_player():
		# A wall is in the way: shooting would only hit the wall. Ride
		# around it or portal to the player instead.
		options = options.filter(func(o: String) -> bool: return o not in ["fireball", "minigun"])
		if options.is_empty() or (randf() < 0.6 and last_attack != "chase"):
			last_attack = "chase"
			start_portal(0, true)
			return
	var picked := options.filter(func(o: String) -> bool: return o != last_attack)
	if not picked.is_empty():
		options = picked
	var attack: String = options.pick_random()
	last_attack = attack
	match attack:
		"charge":
			start_rev()
		"fireball":
			start_fireball()
		"minigun":
			start_minigun()
		"portal":
			start_portal(0)
		"hellride":
			start_portal(2)
		"slam":
			start_slam()


# ---------------------------------------------------------------------------
# Charge (ride across the floor)
# ---------------------------------------------------------------------------

func start_rev() -> void:
	face_player()
	sprite.play("rev")
	sprite.speed_scale = 1.0
	Audio.play("boss_charge")
	var windup := rev_time * (0.75 if phase == 3 else 1.0)
	set_state("rev", windup)
	double_back = phase >= 2 and randf() < 0.5


## Rides in "dir" until the end of the floor (or "max_time" seconds).
func start_ride(dir: int, max_time: float) -> void:
	ride_dir = dir
	set_facing(dir)
	var limits := get_floor_limits(global_position)
	ride_min_x = limits.x
	ride_max_x = limits.y
	ride_time_limit = max_time
	ride_hits.clear()
	sprite.play("ride")
	sprite.speed_scale = 2.0
	Audio.play("dash")
	if phase >= 2 or Difficulty.is_impossible():  # IMPOSSIBLE: burning trail always
		start_trail()
	set_state("ride", max_time)


func update_ride(delta: float) -> void:
	velocity.x = ride_dir * charge_speed
	run_over_players()
	if trail != null and absf(global_position.x - last_flame_x) >= 34.0 and is_on_floor():
		last_flame_x = global_position.x
		trail.call("add_flame", global_position + Vector2(-ride_dir * 50.0, 0))

	if state == "portal_in":
		if entry_portal == null or not is_instance_valid(entry_portal):
			start_skid()
			return
		# Riding into the entry portal: disappear when it reaches it. Also if
		# it can't get there (a wall, the end of its floor, too slow): it
		# used to keep riding in place forever, stuck in the portal attack.
		var reached := (entry_portal.global_position.x - global_position.x) * ride_dir <= 0
		var at_edge := global_position.x >= ride_max_x if ride_dir > 0 else global_position.x <= ride_min_x
		if reached or at_edge or is_on_wall() or state_left <= 0:
			enter_portal()
		return

	var at_end := global_position.x >= ride_max_x if ride_dir > 0 else global_position.x <= ride_min_x
	if at_end or is_on_wall() or state_left <= 0:
		if hops_left > 0:
			hop_into_next_portal()
		else:
			start_skid()


## Hurts every player the bike rolls over (once per ride).
func run_over_players() -> void:
	for target in Players.alive(get_tree()):
		if ride_hits.has(target):
			continue
		var offset: Vector2 = target.global_position - global_position
		if absf(offset.x) <= 85.0 and offset.y > -170.0 and offset.y < 20.0 \
				and Coliseum.reaches(self, global_position + Vector2(0, -70), target):
			ride_hits.append(target)
			target.call("take_damage", ride_damage)


func start_skid() -> void:
	stop_trail()
	sprite.play("rev")
	sprite.speed_scale = 0.5
	Audio.play("boss_slam")
	close_portals()
	set_state("skid", skid_time)


func end_skid() -> void:
	if double_back and is_on_floor():
		double_back = false
		face_player()
		sprite.play("rev")
		sprite.speed_scale = 1.0
		Audio.play("boss_charge")
		set_state("rev", rev_time * 0.6)
		return
	rest()


func start_trail() -> void:
	stop_trail()
	trail = Node2D.new()
	trail.set_script(TRAIL_SCRIPT)
	get_tree().current_scene.add_child(trail)
	last_flame_x = global_position.x


func stop_trail() -> void:
	if trail != null and is_instance_valid(trail):
		trail.call("finish")
	trail = null


# ---------------------------------------------------------------------------
# Fireball
# ---------------------------------------------------------------------------

func start_fireball() -> void:
	face_player()
	fired = false
	sprite.play("rev")
	sprite.speed_scale = 0.8
	set_state("fireball", fireball_windup + 0.5)


func throw_fireballs() -> void:
	Audio.play("plasma_shot")
	var from := get_shot_origin()
	var aim := (get_aim_point(0.35) - from).normalized()
	var angles: Array = [0.0]
	if phase == 3:
		angles = [-10.0, 10.0]
	for angle in angles:
		var fireball := Area2D.new()
		fireball.set_script(FIREBALL_SCRIPT)
		get_tree().current_scene.add_child(fireball)
		fireball.global_position = from
		# IMPOSSIBLE: Scorched earth, fireballs split from the start (5 bolts in phase 3)
		var impossible := Difficulty.is_impossible()
		if impossible and phase == 3:
			fireball.set("split_count", 5)
		fireball.call("launch", aim.rotated(deg_to_rad(angle)), fireball_speed, phase >= 2 or impossible)


# ---------------------------------------------------------------------------
# Minigun (secondary)
# ---------------------------------------------------------------------------

func start_minigun() -> void:
	face_player()
	sprite.play("gun")
	sprite.speed_scale = 0.3  # spinning up
	shot_timer = 0.0
	Audio.play("boss_beam_warn")
	set_state("minigun", minigun_spinup + minigun_time)


func update_minigun(delta: float) -> void:
	if state_time < minigun_spinup:
		face_player()
		minigun_aim = (get_aim_point(0.15) - muzzle.global_position).angle()
		return
	sprite.speed_scale = 1.0
	# The stream slowly turns to follow the player (it can turn around too)
	face_player()
	var wanted := (get_aim_point(0.15) - muzzle.global_position).angle()
	minigun_aim = rotate_toward(minigun_aim, wanted, deg_to_rad(minigun_tracking) * delta)
	shot_timer -= delta
	if shot_timer <= 0:
		shot_timer = minigun_rate
		# Sweeps from above the player to below and back (one full wave)
		var t := (state_time - minigun_spinup) / minigun_time
		var sweep := sin(t * TAU) * deg_to_rad(minigun_sweep)
		fire_bullet(Vector2.from_angle(minigun_aim + sweep * facing))
	if state_left <= 0:
		rest()


func fire_bullet(direction: Vector2) -> void:
	if bullet_scene == null:
		return
	Audio.play("bolt_shoot")
	var bullet := bullet_scene.instantiate() as Node2D
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = get_shot_origin()
	bullet.modulate = Color(1.4, 0.55, 0.25)  # fire
	bullet.scale = Vector2(0.8, 0.8)
	bullet.call("launch", direction, bullet_speed, bullet_damage)


# ---------------------------------------------------------------------------
# Fire portals
# ---------------------------------------------------------------------------

## Opens an exit portal (warning) somewhere else and an entry portal in
## front of it, revs, then rides in. "hops" more jumps follow (hellride).
## "chase": the exit is right next to the player, and opens sooner.
func start_portal(hops: int, chase: bool = false) -> void:
	var exit_spot := pick_exit_spot(global_position, chase)
	if exit_spot == Vector2.INF:
		# Nowhere to go: a normal charge, or a fireball if the player isn't
		# on this floor (a charge couldn't reach them)
		if absf(get_player_feet().y - global_position.y) < 80.0:
			start_rev()
		else:
			start_fireball()
		return
	warning_now = chase_warning if chase else portal_warning
	hops_left = hops
	face_player()
	# Entry portal: in front of it on its floor (or behind, if there is no room)
	var limits := get_floor_limits(global_position)
	var entry_x := global_position.x + facing * 200.0
	if entry_x > limits.y or entry_x < limits.x:
		set_facing(-facing)
		entry_x = clampf(global_position.x + facing * 200.0, limits.x, limits.y)
	entry_portal = spawn_portal(Vector2(entry_x, global_position.y))
	exit_portal = spawn_portal(exit_spot)
	exit_position = exit_spot
	sprite.play("rev")
	sprite.speed_scale = 1.0
	Audio.play("boss_charge")
	set_state("portal_rev", warning_now)


func start_portal_ride() -> void:
	if not is_instance_valid(entry_portal):
		recover()  # also closes the exit portal (it used to stay open)
		return
	entry_portal.call("open")
	follow_player_with_exit()
	ride_dir = facing
	# The floor it rides on now (update_ride stops at its ends; old values
	# from an earlier ride made it vanish before reaching the portal)
	var limits := get_floor_limits(global_position)
	ride_min_x = limits.x
	ride_max_x = limits.y
	ride_hits.clear()
	sprite.play("ride")
	sprite.speed_scale = 2.0
	Audio.play("dash")
	if phase >= 2 or Difficulty.is_impossible():  # IMPOSSIBLE: burning trail always
		start_trail()
	set_state("portal_in", 2.0)


## The player moved away from the exit while it revved (or went to another
## floor): the exit portal moves to them. The new exit is still shown for
## the full warning before it comes out (see enter_portal).
func follow_player_with_exit() -> void:
	if coliseum == null or player == null or not is_instance_valid(player):
		return
	var dx := absf(exit_position.x - player.global_position.x)
	var player_row := coliseum.get_standing_cell(get_player_feet()).y
	var exit_row := coliseum.get_standing_cell(exit_position).y
	if dx < 480.0 and absi(player_row - exit_row) <= 1:
		return
	var spot := pick_exit_spot(global_position, true)
	if spot == Vector2.INF:
		return
	if is_instance_valid(exit_portal):
		exit_portal.call("close")
	exit_portal = spawn_portal(spot)
	exit_position = spot


## Reached the entry portal: vanish, and come out of the exit portal.
func enter_portal() -> void:
	stop_trail()
	visible = false
	collision_layer = 0  # can't be hit while inside
	if is_instance_valid(entry_portal):
		entry_portal.call("close")
	entry_portal = null
	velocity = Vector2.ZERO
	global_position = exit_position + Vector2(0, -2)
	# The exit must have been visible for "warning_now" seconds
	var shown_for := 0.0
	if is_instance_valid(exit_portal):
		shown_for = exit_portal.get("time")
	set_state("portal_travel", maxf(0.2, warning_now - shown_for))


## Bursts out of the exit portal, riding towards the player.
func emerge() -> void:
	visible = true
	collision_layer = 4
	if is_instance_valid(exit_portal):
		exit_portal.call("open")
		close_later(exit_portal, 0.5)
	exit_portal = null
	spawn_explosion(global_position + Vector2(0, -70), 2.0)
	var dir := 1 if player.global_position.x > global_position.x else -1
	var max_time := hop_ride_time if hops_left > 0 else 3.0
	start_ride(dir, max_time)
	# Hellride: the next exit already shows while it rides
	if hops_left > 0:
		var next_spot := pick_exit_spot(global_position)
		if next_spot == Vector2.INF:
			hops_left = 0
		else:
			exit_portal = spawn_portal(next_spot)
			exit_position = next_spot


## Hellride: a portal opens right in front of the bike, and in it goes.
func hop_into_next_portal() -> void:
	hops_left -= 1
	if not is_instance_valid(exit_portal):
		hops_left = 0
		start_skid()
		return
	var limits := get_floor_limits(global_position)
	var x := clampf(global_position.x + ride_dir * 60.0, limits.x, limits.y)
	entry_portal = spawn_portal(Vector2(x, global_position.y))
	entry_portal.call("open")
	enter_portal()


## Closes a portal after a moment (the boss has just come out of it).
func close_later(portal: Node2D, seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout
	if is_instance_valid(portal) and not portal.is_queued_for_deletion():
		portal.call("close")


func spawn_portal(where: Vector2) -> Node2D:
	var portal := Node2D.new()
	portal.set_script(PORTAL_SCRIPT)
	get_tree().current_scene.add_child(portal)
	portal.global_position = where
	return portal


func close_portals() -> void:
	for portal in [entry_portal, exit_portal]:
		if portal != null and is_instance_valid(portal):
			portal.call("close")
	entry_portal = null
	exit_portal = null


## A floor spot for an exit portal: room for the bike, a floor long enough
## to ride on, away from where it is now, near the player (same floor first,
## with a clear view of them).
## "chase": close to the player (it is catching up with them).
## Vector2.INF if there is none.
func pick_exit_spot(from: Vector2, chase: bool = false) -> Vector2:
	# Sideways distance from the player: allowed range and the ideal one.
	# Always close to them: it comes out of the portal riding at them.
	var min_dx := 170.0 if chase else 200.0
	var max_dx := 380.0 if chase else 460.0
	var best_dx := 240.0 if chase else 300.0
	if coliseum == null:
		return Vector2.INF
	var player_cell := coliseum.get_standing_cell(get_player_feet())
	var scored: Array = []
	var fallback: Array = []  # spots it can't see the player from
	for key in coliseum.reachable:
		var cell: Vector2i = key
		if not coliseum.is_empty(cell.x, cell.y - 2):
			continue  # too low for the bike
		var run := coliseum.get_floor_run(cell)
		if run.y - run.x < 4 or cell.x - run.x < 1 or run.y - cell.x < 1:
			continue  # too short to ride on, or right at an edge
		var where := coliseum.cell_to_world(cell)
		if where.distance_to(from) < 320.0:
			continue
		var dx := absf(where.x - player.global_position.x)
		if dx < min_dx or dx > max_dx:
			continue
		# Same floor as the player first, then the ideal distance
		var score := absi(cell.y - player_cell.y) * 6.0 + absf(dx - best_dx) / TILE
		if coliseum.blast_reaches(where + Vector2(0, -92), player.global_position):
			scored.append([score, where])
		else:
			fallback.append([score, where])
	if scored.is_empty():
		scored = fallback
	if scored.is_empty():
		return Vector2.INF
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return scored[randi() % mini(2, scored.size())][1]


# ---------------------------------------------------------------------------
# Wheelie slam (secondary, phase 3)
# ---------------------------------------------------------------------------

func start_slam() -> void:
	face_player()
	sprite.play("rev")
	sprite.speed_scale = 1.2
	Audio.play("boss_charge")
	set_state("slam_rev", 0.5)


## Jumps so it lands where the player is now.
func start_slam_jump() -> void:
	var gravity := get_gravity().y
	var air_time := 2.0 * slam_jump_speed / gravity
	var dx := player.global_position.x - global_position.x
	velocity = Vector2(clampf(dx / air_time, -650.0, 650.0), -slam_jump_speed)
	slam_left_floor = false
	sprite.play("ride")
	sprite.speed_scale = 2.0
	Audio.play("dash")
	set_state("slam_air", 3.0)


func land_slam() -> void:
	Audio.play("boss_slam")
	spawn_explosion(global_position + Vector2(0, -20), 3.0)
	for target in Players.alive(get_tree()):
		var center := global_position + Vector2(0, -50)
		if target.global_position.distance_to(center) > slam_radius:
			continue
		if coliseum != null and not coliseum.blast_reaches(center, target.global_position):
			continue  # behind a wall
		target.call("take_damage", slam_damage)
	for dir in [-1, 1]:
		var wave := Node2D.new()
		wave.set_script(WAVE_SCRIPT)
		wave.set("direction", dir)
		get_tree().current_scene.add_child(wave)
		wave.global_position = global_position + Vector2(dir * 70.0, 0)
	sprite.play("rev")
	sprite.speed_scale = 0.5
	set_state("slam_land", 0.7)


# ---------------------------------------------------------------------------
# Health and phases
# ---------------------------------------------------------------------------

func take_damage(amount: int) -> void:
	if is_dead or state in ["intro", "roar", "portal_travel"]:
		return
	var damage := amount
	if state == "skid":
		damage = int(amount * opening_damage_multiplier)
	hp = maxi(hp - damage, 0)
	# A big hit can't skip a phase: it stops at the next threshold
	if phase == 1:
		hp = maxi(hp, int(max_hp * phase_two_at))
	elif phase == 2:
		hp = maxi(hp, int(max_hp * phase_three_at))
	update_boss_bar()
	Audio.play("enemy_hit")
	sprite.self_modulate = Color(2.0, 2.0, 2.0)
	create_tween().tween_property(sprite, "self_modulate", Color.WHITE, 0.15)

	if hp == 0:
		die()
	elif phase == 1 and hp <= max_hp * phase_two_at:
		enter_phase(2)
	elif phase == 2 and hp <= max_hp * phase_three_at:
		enter_phase(3)


## Stops whatever it was doing, roars, and comes back stronger.
func enter_phase(new_phase: int) -> void:
	phase = new_phase
	hops_left = 0
	stop_trail()
	close_portals()
	visible = true
	collision_layer = 4
	sprite.play("roar")
	sprite.speed_scale = 1.0
	sprite.modulate = TINTS[phase - 1]
	flames.scale_amount_max = 6.0 + phase * 2.0
	Audio.play("boss_roar")
	spawn_explosion(global_position + Vector2(0, -80), 3.5)
	if boss_bar != null:
		boss_bar.modulate = Color(1.0, 0.75 - phase * 0.1, 0.55 - phase * 0.1)
	set_state("roar", 1.3)


func update_boss_bar() -> void:
	if boss_bar != null:
		boss_bar.max_value = max_hp
		boss_bar.value = hp


## The bike blows up. Gives the player a lot of points.
func die() -> void:
	is_dead = true
	set_state("dying", 99.0)
	collision_layer = 0
	stop_trail()
	close_portals()
	visible = true
	Audio.play("boss_death")
	sprite.play("roar")
	get_tree().call_group("run", "boss_defeated", score_value, global_position)

	for i in 6:
		spawn_explosion(global_position + Vector2(randf_range(-80, 80), randf_range(-140, -20)), 2.5)
		await get_tree().create_timer(0.22, false).timeout
		if not is_inside_tree():
			return
	sprite.play("death")  # the bike explodes, then the burning wreck
	spawn_explosion(global_position + Vector2(0, -60), 6.0)
	if boss_panel != null:
		boss_panel.create_tween().tween_property(boss_panel, "modulate:a", 0.0, 0.6)
	await get_tree().create_timer(1.6, false).timeout
	if not is_inside_tree():
		return
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.6)
	tween.tween_callback(queue_free)


func _exit_tree() -> void:
	# Give the HP bar back, and don't leave portals or fire behind
	stop_trail()
	close_portals()
	var run := get_tree().get_first_node_in_group("run") if is_inside_tree() else null
	if run != null and boss_panel != null:
		run.call("release_boss_panel", boss_panel)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func face_player() -> void:
	if player != null:
		set_facing(1 if player.global_position.x > global_position.x else -1)


func set_facing(dir: int) -> void:
	facing = dir
	sprite.flip_h = dir < 0  # the sheet looks to the right
	muzzle.position = Vector2(muzzle_offset.x * dir, muzzle_offset.y)
	flames.position.x = -absf(flames.position.x) * dir
	flames.direction = Vector2(-dir, -0.6)


## Where to shoot: the player's body, a little ahead of where they are
## going ("lead" seconds of their movement, capped so it isn't a sure hit).
func get_aim_point(lead: float) -> Vector2:
	var moving = player.get("velocity")
	var ahead := Vector2.ZERO
	if moving is Vector2:
		ahead = ((moving as Vector2) * lead).limit_length(120.0)
	return player.global_position + ahead


## Where its shots start: the gun, unless the gun pokes into a wall
## (then from its body, so shots can't start on the other side of it).
func get_shot_origin() -> Vector2:
	var body := global_position + Vector2(0, -92)
	if coliseum != null and not coliseum.has_line_of_sight(body, muzzle.global_position):
		return body
	if coliseum != null and coliseum.is_solid_at(muzzle.global_position):
		return body
	return muzzle.global_position


## True if nothing solid stands between its gun and the player.
func can_see_player() -> bool:
	if coliseum == null:
		return true
	return coliseum.blast_reaches(get_shot_origin(), player.global_position)


func get_player_feet() -> Vector2:
	if player.has_method("get_feet_position"):
		return player.call("get_feet_position")
	return player.global_position


## Left and right x it can ride to on the floor it stands on (or would land on).
func get_floor_limits(where: Vector2) -> Vector2:
	if coliseum == null:
		return Vector2(-INF, INF)
	var run := coliseum.get_floor_run(coliseum.get_standing_cell(where))
	var left := coliseum.cell_to_world(Vector2i(run.x, 0)).x - TILE / 2.0 + edge_margin
	var right := coliseum.cell_to_world(Vector2i(run.y, 0)).x + TILE / 2.0 - edge_margin
	if left > right:
		return Vector2(where.x, where.x)
	return Vector2(left, right)


func spawn_explosion(where: Vector2, size: float) -> void:
	if explosion_scene == null:
		return
	var explosion := explosion_scene.instantiate() as Node2D
	get_tree().current_scene.add_child(explosion)
	explosion.global_position = where
	explosion.modulate = Color(1.0, 0.55, 0.2)
	explosion.scale = Vector2(size, size)
