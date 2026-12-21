extends CharacterBody2D
## OMEGA-X - phase 3 boss: a huge armoured bug.
## The RunManager brings it in at the end of phase 3 (see wave_phase.gd for
## the boss contract). It walks the floors of the coliseum (gravity, collides
## with the world), jumps up to players on higher floors, and repeats:
## walk for a moment, then one attack.
##
##   force field - (main attack) charges an orb in its hands (the warning),
##                 then a bubble of energy grows around it. Anyone inside the
##                 bubble gets hit. If someone stayed OUT of it, the bubble
##                 fires a ring of projectiles when it peaks (one bolt flies
##                 straight at them: step sideways between the bolts).
##   punch       - when the player is close on its floor: a short windup, then
##                 it rolls forward fist first. After the roll it is OPEN for
##                 a moment (takes extra damage).
##   jump        - if the player is on a higher floor it leaps up there; the
##                 landing hurts anyone right next to it.
## PHASE 2 (below 50%): it roars (can't be hurt meanwhile) and glows pink:
## faster charge, bigger field, a second ring of bolts, and double punches.

const FIELD_SCENE := preload("res://Scenes/EnemyFase3BossField.tscn")
const TILE := 64.0

@export_group("Health")
## How long the fight should last for an average player (seconds).
@export var target_fight_time: float = 62.0
## Part of the time the player is really attacking.
@export var attack_uptime: float = 0.35
## Never less HP than this.
@export var min_hp: int = 2100
@export var score_value: int = 2000
## Phase 2 starts at this part of its HP.
@export var phase_two_at: float = 0.5
## Damage taken is multiplied by this while it recovers after a punch.
@export var opening_damage_multiplier: float = 1.25

@export_group("Movement")
@export var walk_speed: float = 170.0
## While walking it stops this far (pixels) from the player.
@export var keep_distance: float = 200.0
## Seconds of walking between attacks in phases 1 and 2.
@export var rest_times: Array[float] = [0.95, 0.65]
## Damage of landing right next to someone after a jump.
@export var jump_land_damage: int = 100
@export var jump_land_radius: float = 130.0

@export_group("Force field")
## Frame of the "attack" animation where the orb is fully charged and the
## field comes out (0-5: the orb grows in its hands = the warning).
@export var field_frame: int = 5
## Full radius (pixels) of the field in phases 1 and 2.
@export var field_radius: Array[float] = [230.0, 290.0]
## Seconds the field takes to grow, in phases 1 and 2.
@export var field_grow_time: Array[float] = [1.1, 0.95]
## Damage of being inside the field (once per field).
@export var field_damage: int = 130
@export var bolt_scene: PackedScene = preload("res://Scenes/plasma_bolt.tscn")
@export var field_bolt_damage: int = 60
@export var field_bolt_speed: float = 300.0
## Bolts in the ring, in phases 1 and 2.
@export var ring_bolts: Array[int] = [12, 16]
## Phase 2: seconds before the second ring.
@export var second_ring_delay: float = 0.35

@export_group("Punch")
@export var punch_damage: int = 145
## It punches when the player is closer than this (pixels) on its floor.
@export var punch_range: float = 280.0
@export var punch_windup: float = 0.35
@export var punch_speed: float = 650.0
@export var punch_time: float = 0.4
## How far in front of it the fist hits.
@export var punch_reach: float = 110.0
## Seconds it stays open after a punch.
@export var recover_time: float = 0.55

@export_group("Safety")
## No state but dying lasts longer than this (seconds): it goes back to walking.
@export var stuck_time: float = 6.0

@export_group("Effects")
@export var explosion_scene: PackedScene = preload("res://Scenes/projectile_impact.tscn")
@export var bolt_color: Color = Color(1.4, 0.4, 1.0)

const PHASE_TINT := Color(1.25, 0.8, 1.15)

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

var max_hp: int = 2100
var hp: int = 2100
var phase: int = 1
## intro, walk, jump, field_charge, field, punch_windup, punch, recover,
## roar, dying
var state: String = "intro"
var state_left: float = 0.0
var state_time: float = 0.0
var is_dead: bool = false  # the player's attacks check this
var facing: int = 1

## Set by the RunManager before it is added.
var boss_name: String = "OMEGA-X"
var hp_multiplier: float = 1.0

var player: Node2D = null
## Which player it is after: it switches between attacks in co-op.
var targeting := BossTarget.new()
var unstuck := BossUnstuck.new()  # gets it out of pits (boss_unstuck.gd)
var coliseum: Coliseum = null
var boss_bar: ProgressBar = null
var boss_panel: Control = null

var recent_attacks: Array = []   # the last two attacks (no 3 in a row)
var field: Node2D = null
var field_centre := Vector2.ZERO
var field_hits: Array = []       # players the current field already hit
var punch_hits: Array = []
var punches_left: int = 0        # phase 2: a second punch follows


func _ready() -> void:
	add_to_group("flying_enemies")  # the rewind explosion hurts it (like the other bosses)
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

	sprite.play("jump")
	set_state("intro", 1.0)


# ---------------------------------------------------------------------------
# Every frame
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	state_left -= delta
	state_time += delta
	velocity += get_gravity() * delta
	update_field_hits()

	player = targeting.update(get_tree(), global_position, delta)
	if is_dead or player == null or player.get("is_dead"):
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		move_and_slide()
		return
	unstuck.update(self, player, delta)

	# Safety net: no attack lasts this long, so something went wrong
	if state_time > stuck_time and not state in ["dying"]:
		rest()

	match state:
		"intro":
			velocity.x = 0.0
			if state_left <= 0 and is_on_floor():
				Audio.play("boss_slam")
				rest()
		"walk":
			update_walk()
			if state_left <= 0 and is_on_floor():
				choose_attack()
		"jump":
			if is_on_floor() and state_time > 0.2:
				land_jump()
		"field_charge":
			velocity.x = move_toward(velocity.x, 0.0, 1500.0 * delta)
			if sprite.frame >= field_frame:
				spawn_field()
		"field":
			velocity.x = move_toward(velocity.x, 0.0, 1500.0 * delta)
			if not sprite.is_playing():
				sprite.play("idle")
			if field == null or not is_instance_valid(field):
				field = null
				rest()
		"punch_windup":
			velocity.x = move_toward(velocity.x, 0.0, 1500.0 * delta)
			if state_left <= 0:
				start_punch_roll()
		"punch":
			velocity.x = facing * punch_speed
			punch_players()
			if state_left <= 0 or is_on_wall():
				start_recover()
		"recover":
			velocity.x = move_toward(velocity.x, 0.0, 2200.0 * delta)
			if state_left <= 0:
				end_recover()
		"roar":
			velocity.x = move_toward(velocity.x, 0.0, 1500.0 * delta)
			if state_left <= 0:
				rest()

	move_and_slide()


func set_state(new_state: String, seconds: float) -> void:
	state = new_state
	state_left = seconds
	state_time = 0.0


# ---------------------------------------------------------------------------
# Walking and choosing an attack
# ---------------------------------------------------------------------------

func rest() -> void:
	sprite.speed_scale = 1.0
	set_state("walk", rest_times[phase - 1])


## Walks towards a spot "keep_distance" from the player. It stays on its
## floor, unless the player is below: then it walks off the edge.
func update_walk() -> void:
	face_player()
	var side := 1.0 if global_position.x >= player.global_position.x else -1.0
	var target_x := player.global_position.x + side * keep_distance
	if get_player_feet().y < global_position.y + 80.0:
		var limits := get_floor_limits(global_position)
		target_x = clampf(target_x, limits.x, limits.y)
	var speed := walk_speed * (1.25 if phase == 2 else 1.0)
	velocity.x = clampf((target_x - global_position.x) * 4.0, -speed, speed)
	if absf(velocity.x) > 25.0:
		sprite.play("run")
	else:
		sprite.play("idle")


func choose_attack() -> void:
	player = targeting.retarget(get_tree())  # co-op: maybe the other player now
	face_player()
	# Lured into a pit between two walls: warp out next to the player
	if unstuck.is_trapped():
		var spot := unstuck.find_spot(self, player)
		if spot != Vector2.INF:
			spawn_explosion(global_position + Vector2(0, -70), 2.5)
			Audio.play("boss_charge")
			unstuck.warp(self, spot, Color(1.0, 0.4, 0.9), on_warp_arrive)
			return
	var feet := get_player_feet()
	var dx := absf(feet.x - global_position.x)
	var same_floor := absf(feet.y - global_position.y) < 80.0
	var player_above := feet.y < global_position.y - 80.0
	var on_floor: bool = player.is_on_floor() if player.has_method("is_on_floor") else true

	var blocked := coliseum != null and not coliseum.has_line_of_sight(get_body_centre(), player.global_position)

	var options: Array = []
	if blocked and on_floor:
		# A pillar or wall in between: its ring would only hit the wall
		options = ["jump", "jump", "jump", "field"]
	elif same_floor and dx <= punch_range:
		options = ["punch", "field"]
	elif same_floor:
		options = ["field", "field", "field", "field", "field", "field", "field", "walk", "walk", "walk"]
	elif player_above and on_floor:
		options = ["field", "field", "field", "jump", "jump"]
	else:
		options = ["field", "field", "walk"]  # below: the walk drops off the edge
	# Never the same attack 3 times in a row
	if recent_attacks.size() == 2 and recent_attacks[0] == recent_attacks[1]:
		var repeated: String = recent_attacks[0]
		var others := options.filter(func(o: String) -> bool: return o != repeated)
		if not others.is_empty():
			options = others
	var attack: String = options.pick_random()
	recent_attacks.append(attack)
	if recent_attacks.size() > 2:
		recent_attacks.pop_front()

	match attack:
		"field":
			start_field_charge()
		"punch":
			punches_left = 1 if phase == 2 else 0
			start_punch()
		"jump":
			start_jump(blocked)
		"walk":
			set_state("walk", 0.9)


## Out of the warp: a burst where it lands, and a force field right away
## (the player had the warning to get clear).
func on_warp_arrive() -> void:
	spawn_explosion(global_position + Vector2(0, -70), 2.5)
	Audio.play("boss_slam")
	face_player()
	start_field_charge()


# ---------------------------------------------------------------------------
# Force field
# ---------------------------------------------------------------------------

## The orb grows in its hands (the warning). The field comes out on
## "field_frame" (see _physics_process).
func start_field_charge() -> void:
	face_player()
	sprite.play("attack")
	sprite.frame = 0
	sprite.speed_scale = 1.3 if phase == 2 else 1.0
	Audio.play("boss_charge")
	set_state("field_charge", 3.0)


func spawn_field() -> void:
	field = FIELD_SCENE.instantiate() as Node2D
	get_tree().current_scene.add_child(field)
	field_centre = get_body_centre()
	field.global_position = field_centre
	field.call("start", field_radius[field_tier()], field_grow_time[field_tier()])
	field.connect("peaked", on_field_peaked)
	field_hits.clear()
	Audio.play("boss_beam_warn")
	set_state("field", 4.0)


## Hurts every player inside the growing field (once per field).
func update_field_hits() -> void:
	if field == null or not is_instance_valid(field):
		return
	var radius: float = field.call("get_radius")
	for target in Players.alive(get_tree()):
		if field_hits.has(target):
			continue
		if (target.global_position as Vector2).distance_to(field_centre) <= radius + 20.0 \
				and Coliseum.reaches(self, field_centre, target):
			field_hits.append(target)
			target.call("take_damage", field_damage)


## At full size: if someone stayed out of the field, it fires the ring.
func on_field_peaked() -> void:
	if is_dead:
		return
	Audio.play("boss_slam")
	var radius: float = field_radius[field_tier()]
	var far_target: Node2D = null
	for target in Players.alive(get_tree()):
		if (target.global_position as Vector2).distance_to(field_centre) > radius:
			far_target = target
			break
	if far_target == null:
		return
	# One bolt of the ring flies straight at the far player
	var aim := (far_target.global_position - field_centre).angle()
	var count: int = ring_bolts[field_tier()]
	fire_ring(count, aim, radius)
	if field_tier() == 1:
		await get_tree().create_timer(second_ring_delay, false).timeout
		if is_inside_tree() and not is_dead:
			fire_ring(count, aim + PI / count, radius)  # in the gaps of the first


func fire_ring(count: int, start_angle: float, radius: float) -> void:
	if bolt_scene == null:
		return
	Audio.play("plasma_shot")
	for i in count:
		var direction := Vector2.from_angle(start_angle + TAU * i / count)
		var bolt := bolt_scene.instantiate() as Node2D
		get_tree().current_scene.add_child(bolt)
		bolt.global_position = field_centre + direction * radius * 0.85
		bolt.modulate = bolt_color
		bolt.call("launch", direction, field_bolt_speed, field_bolt_damage)


# ---------------------------------------------------------------------------
# Punch
# ---------------------------------------------------------------------------

func start_punch() -> void:
	face_player()
	punch_hits.clear()
	sprite.play("punch")
	sprite.frame = 0
	sprite.speed_scale = 1.0
	Audio.play("boss_charge")
	var windup := punch_windup * (0.8 if phase == 2 else 1.0)
	set_state("punch_windup", windup)


## Rolls forward fist first (the swoosh frames of the sheet).
func start_punch_roll() -> void:
	sprite.frame = 2
	sprite.speed_scale = 2.0
	Audio.play("dash")
	set_state("punch", punch_time)


func punch_players() -> void:
	var fist := global_position + Vector2(facing * 40.0, -70.0)
	for target in Players.alive(get_tree()):
		if punch_hits.has(target):
			continue
		var offset: Vector2 = target.global_position - fist
		if offset.x * facing >= -60.0 and absf(offset.x) <= punch_reach and absf(offset.y) <= 100.0 \
				and Coliseum.reaches(self, global_position + Vector2(0, -70.0), target):
			punch_hits.append(target)
			target.call("take_damage", punch_damage)
			Audio.play("boss_slam")


## Which field_radius / field_grow_time / ring_bolts entry to use: phase 2's
## once it is enraged, and always on Impossible.
func field_tier() -> int:
	return 1 if phase == 2 or Difficulty.is_impossible() else 0


## IMPOSSIBLE: Quake punch. The roll ends in a slam that sends a pink
## shockwave both ways along the floor (jump over it).
const QUAKE_WAVE_SCRIPT := preload("res://Scripts/fire_wave.gd")

func send_quake_waves() -> void:
	if not is_on_floor():
		return
	Audio.play("boss_slam")
	spawn_explosion(global_position + Vector2(facing * 60.0, -20), 1.8)
	for dir in [-1, 1]:
		var wave := Node2D.new()
		wave.set_script(QUAKE_WAVE_SCRIPT)
		wave.set("direction", dir)
		wave.set("damage", 90)
		wave.set("outer_color", Color(1.0, 0.3, 0.85, 0.85))
		wave.set("inner_color", Color(1.0, 0.8, 1.0, 0.9))
		get_tree().current_scene.add_child(wave)
		wave.global_position = global_position + Vector2(dir * 70.0, 0)


## The opening after a punch.
func start_recover() -> void:
	if Difficulty.is_impossible():
		send_quake_waves()
	sprite.frame = 6
	sprite.speed_scale = 0.8
	set_state("recover", recover_time)


func end_recover() -> void:
	if punches_left > 0 and is_on_floor():
		var dx := absf(get_player_feet().x - global_position.x)
		var same_floor := absf(get_player_feet().y - global_position.y) < 80.0
		if same_floor and dx <= punch_range:
			punches_left -= 1
			start_punch()
			return
	punches_left = 0
	rest()


# ---------------------------------------------------------------------------
# Jump (to a higher floor)
# ---------------------------------------------------------------------------

## Leaps onto the floor the player stands on. The top of the arc is above
## it, so it goes up through the one-way platforms and lands on top.
## "over": something solid is in between, so the arc goes much higher.
func start_jump(over: bool = false) -> void:
	var landing := get_player_landing_spot()
	if landing == Vector2.INF:
		rest()
		return
	var g := maxf(get_gravity().y, 980.0)
	var clearance := 260.0 if over else 100.0  # top of the arc above the landing
	var rise := maxf(global_position.y - landing.y, 0.0) + clearance
	var vy := -sqrt(2.0 * g * rise)
	var air_time := -vy / g + sqrt(2.0 * clearance / g)
	velocity = Vector2(clampf((landing.x - global_position.x) / air_time, -900.0, 900.0), maxf(vy, -1500.0))
	face_player()
	sprite.play("jump")
	sprite.speed_scale = 1.0
	Audio.play("dash")
	set_state("jump", air_time + 1.0)


func land_jump() -> void:
	Audio.play("boss_slam")
	spawn_explosion(global_position + Vector2(0, -20), 2.5)
	for target in Players.alive(get_tree()):
		var centre := global_position + Vector2(0, -50)
		if (target.global_position as Vector2).distance_to(centre) <= jump_land_radius \
				and Coliseum.reaches(self, centre, target):
			target.call("take_damage", jump_land_damage)
	velocity.x = 0.0
	rest()


## Where the player stands (feet, kept inside their floor), or Vector2.INF.
func get_player_landing_spot() -> Vector2:
	var feet := get_player_feet()
	if coliseum == null:
		return feet
	var cell := coliseum.get_standing_cell(feet)
	var run := coliseum.get_floor_run(cell)
	if not coliseum.is_standable(cell.x, cell.y):
		return Vector2.INF
	var left := coliseum.cell_to_world(Vector2i(run.x, cell.y)).x
	var right := coliseum.cell_to_world(Vector2i(run.y, cell.y)).x
	return Vector2(clampf(feet.x, left, right), coliseum.cell_to_world(cell).y)


# ---------------------------------------------------------------------------
# Health and phases
# ---------------------------------------------------------------------------

func take_damage(amount: int) -> void:
	if is_dead or state in ["intro", "roar"]:
		return
	var damage := amount
	if state == "recover":
		damage = int(amount * opening_damage_multiplier)
	hp = maxi(hp - damage, 0)
	# A big hit can't skip the phase change
	if phase == 1:
		hp = maxi(hp, int(max_hp * phase_two_at))
	update_boss_bar()
	Audio.play("enemy_hit")
	sprite.self_modulate = Color(2.0, 2.0, 2.0)
	create_tween().tween_property(sprite, "self_modulate", Color.WHITE, 0.15)

	if hp == 0:
		die()
	elif phase == 1 and hp <= max_hp * phase_two_at:
		enter_phase_two()


## Stops whatever it was doing, roars, and comes back stronger.
func enter_phase_two() -> void:
	phase = 2
	punches_left = 0
	sprite.play("hit")
	sprite.speed_scale = 0.6
	sprite.modulate = PHASE_TINT
	Audio.play("boss_roar")
	spawn_explosion(get_body_centre(), 3.5)
	if boss_bar != null:
		boss_bar.modulate = Color(1.0, 0.6, 0.95)
	set_state("roar", 1.3)


func update_boss_bar() -> void:
	if boss_bar != null:
		boss_bar.max_value = max_hp
		boss_bar.value = hp


## It collapses and fades. Gives the player a lot of points.
func die() -> void:
	is_dead = true
	set_state("dying", 99.0)
	collision_layer = 0
	if field != null and is_instance_valid(field):
		field.queue_free()
	field = null
	Audio.play("boss_death")
	sprite.speed_scale = 1.0
	sprite.play("death")
	get_tree().call_group("run", "boss_defeated", score_value, global_position)

	for i in 5:
		spawn_explosion(global_position + Vector2(randf_range(-70, 70), randf_range(-150, -20)), 2.5)
		await get_tree().create_timer(0.22, false).timeout
		if not is_inside_tree():
			return
	if boss_panel != null:
		boss_panel.create_tween().tween_property(boss_panel, "modulate:a", 0.0, 0.6)
	await get_tree().create_timer(1.2, false).timeout
	if not is_inside_tree():
		return
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.6)
	tween.tween_callback(queue_free)


func _exit_tree() -> void:
	# Give the HP bar back, and don't leave the field behind
	if field != null and is_instance_valid(field):
		field.queue_free()
	var run := get_tree().get_first_node_in_group("run") if is_inside_tree() else null
	if run != null and boss_panel != null:
		run.call("release_boss_panel", boss_panel)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func face_player() -> void:
	if player != null:
		facing = 1 if player.global_position.x > global_position.x else -1
		sprite.flip_h = facing < 0  # the sheet looks to the right


## Centre of its body (its origin is at its feet).
func get_body_centre() -> Vector2:
	return global_position + Vector2(0, -80)


func get_player_feet() -> Vector2:
	if player.has_method("get_feet_position"):
		return player.call("get_feet_position")
	return player.global_position


## Left and right x it can walk to on the floor it stands on.
func get_floor_limits(where: Vector2) -> Vector2:
	if coliseum == null:
		return Vector2(-INF, INF)
	var run := coliseum.get_floor_run(coliseum.get_standing_cell(where))
	var left := coliseum.cell_to_world(Vector2i(run.x, 0)).x - TILE / 2.0 + 60.0
	var right := coliseum.cell_to_world(Vector2i(run.y, 0)).x + TILE / 2.0 - 60.0
	if left > right:
		return Vector2(where.x, where.x)
	return Vector2(left, right)


func spawn_explosion(where: Vector2, size: float) -> void:
	if explosion_scene == null:
		return
	var explosion := explosion_scene.instantiate() as Node2D
	get_tree().current_scene.add_child(explosion)
	explosion.global_position = where
	explosion.modulate = Color(1.0, 0.4, 0.9)
	explosion.scale = Vector2(size, size)
