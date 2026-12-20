extends Enemy
## EnemyLizard (phase 5): sniper. Keeps its distance and fires a laser that
## crosses the WHOLE map: through platforms, pillars and walls.
##
## The shot, step by step:
##   1. "aim" (aim_time):  a thin red line shows where it is aiming. It
##      follows where the player WILL be (it predicts his movement from his
##      recent speed; dashes are ignored, they're too sudden to read).
##   2. lock (the first frames of "attack"): the line stops moving and
##      blinks. This is the moment to get out of it (or dash through it:
##      the player's dash makes him invulnerable).
##   3. fire (frame "fire_frame" of "attack"): a big cyan beam along that
##      line. It hurts every player it touches, once.
## Being hit while aiming cancels the shot (like the other enemies' attacks).

@export_group("Laser")
@export var laser_damage: int = 220
## Seconds the aim line follows the player before locking.
@export var aim_time: float = 0.9
## Frame of the "attack" animation where the beam fires.
@export var fire_frame: int = 3
## How much of the player's movement it predicts (1 = all, 0 = aims at him).
@export var prediction: float = 0.45
## It never aims further than this (pixels) ahead of the player.
@export var max_lead: float = 160.0
## How fast (pixels/second) the aim line can follow: if the player moves
## faster than this, the line falls behind him.
@export var aim_follow_speed: float = 260.0
## Extra reach (pixels) of the beam around the player's centre (his body).
@export var hit_margin: float = 18.0
## Width of the beam (pixels): the player is hit if his body touches it.
@export var beam_width: float = 26.0
## Seconds the beam stays on screen.
@export var beam_time: float = 0.25
@export var warning_color: Color = Color(1.0, 0.2, 0.25, 0.55)
@export var beam_color: Color = Color(0.45, 0.95, 1.0, 0.95)

@export_group("Distance")
## If the player is closer than this (pixels), it backs away.
@export var min_distance: float = 380.0

@onready var muzzle: Marker2D = $Muzzle

var muzzle_offset: float = 0.0
var aiming: bool = false
var aim_left: float = 0.0
var aim_point := Vector2.ZERO   # where the beam will go through
var locked: bool = false
var target: Node2D = null
var target_velocity := Vector2.ZERO  # smoothed, without dashes

var warning_line: Line2D
var beam_line: Line2D
var beam_core: Line2D


func _ready() -> void:
	muzzle_offset = muzzle.position.x
	create_lines()
	super()


func reset_enemy() -> void:
	echo_left = 0.0
	echo_firing = false
	aiming = false
	locked = false
	if warning_line != null:
		warning_line.visible = false
		beam_line.visible = false
		beam_core.visible = false
	super()


## The lines are children (so they hide with it when it goes back to the
## pool), but "top_level", so their points are simply world positions.
func create_lines() -> void:
	var glow := CanvasItemMaterial.new()
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	warning_line = Line2D.new()
	warning_line.width = 3.0
	warning_line.default_color = warning_color
	beam_line = Line2D.new()
	beam_line.width = beam_width
	beam_line.default_color = beam_color
	beam_line.material = glow
	beam_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	beam_core = Line2D.new()
	beam_core.width = beam_width * 0.35
	beam_core.default_color = Color(1, 1, 1, 0.95)
	beam_core.material = glow
	for line in [warning_line, beam_line, beam_core]:
		line.top_level = true
		line.z_index = 5
		line.visible = false
		add_child(line)


func _physics_process(delta: float) -> void:
	super(delta)
	if is_dead:
		return
	update_target_velocity(delta)
	if echo_left > 0.0:
		update_echo(delta)

	if aiming or locked:
		if not is_attacking:
			cancel_shot()  # a hit interrupted it
			return
		if aiming:
			aim_left -= delta
			aim_point = aim_point.move_toward(predict_target(), aim_follow_speed * delta)
			if aim_left <= 0:
				lock_aim()
		update_warning_line()


func think() -> void:
	if not find_player():
		return
	var to_player := player.global_position - get_body_centre()
	# Too close: step back first (if it can)
	if to_player.length() < min_distance and back_away():
		return
	face_player()
	if cooldown_left <= 0:
		start_aiming()


## Walks away from the player. False if there is an edge or a wall behind.
func back_away() -> bool:
	var dir := -1 if player.global_position.x > global_position.x else 1
	if coliseum != null:
		var my_cell := coliseum.get_standing_cell(global_position)
		if not coliseum.is_standable(my_cell.x + dir, my_cell.y):
			return false
	walk(dir)
	return true


# ---------------------------------------------------------------------------
# Aiming
# ---------------------------------------------------------------------------

func start_aiming() -> void:
	target = player
	target_velocity = Vector2.ZERO if target == null else Vector2(float(target.get("velocity").x), 0)
	is_attacking = true
	aiming = true
	locked = false
	aim_left = aim_time
	aim_point = predict_target()
	sprite.play("aim")
	warning_line.visible = true
	warning_line.width = 3.0


## Average speed of the target over the last moments, ignoring dashes.
func update_target_velocity(delta: float) -> void:
	if target == null or not is_instance_valid(target) or target.get("is_dashing"):
		return
	target_velocity = target_velocity.lerp(target.get("velocity") as Vector2, minf(4.0 * delta, 1.0))


## Where the target will be when the beam fires.
func predict_target() -> Vector2:
	if target == null or not is_instance_valid(target):
		return aim_point
	var time_to_fire := maxf(aim_left, 0.0) + get_lock_time()
	var lead := (target_velocity * time_to_fire * prediction).limit_length(max_lead)
	var point := target.global_position + lead
	if coliseum != null:
		var area := coliseum.get_inner_rect()
		point = point.clamp(area.position, area.end)
	return point


## Seconds from the lock to the shot (the frames of "attack" before fire_frame).
func get_lock_time() -> float:
	var frames := sprite.sprite_frames
	return fire_frame / frames.get_animation_speed("attack")


func lock_aim() -> void:
	aiming = false
	locked = true
	set_facing(1 if aim_point.x > global_position.x else -1)
	start_attack()  # plays "attack": the shot happens on fire_frame
	Audio.play("boss_beam_warn")


## The line from the gun across the whole map. Blinks once locked.
func update_warning_line() -> void:
	var points := get_beam_points()
	warning_line.points = PackedVector2Array(points)
	if locked:
		warning_line.width = 5.0
		var blink := int(Time.get_ticks_msec() / 70.0) % 2 == 0
		warning_line.default_color = Color(1, 0.9, 0.9, 0.9) if blink else warning_color
	else:
		warning_line.default_color = warning_color


## From the muzzle, through aim_point, to the edge of the arena.
func get_beam_points() -> Array:
	var from := muzzle.global_position
	var direction := (aim_point - from).normalized()
	if direction == Vector2.ZERO:
		direction = Vector2(facing, 0)
	var length := 4000.0
	if coliseum != null:
		length = distance_to_edge(from, direction, coliseum.get_inner_rect().grow(64))
	return [from, from + direction * length]


## How far a ray from "from" goes before leaving "area".
func distance_to_edge(from: Vector2, direction: Vector2, area: Rect2) -> float:
	var best := 4000.0
	if direction.x > 0.001:
		best = minf(best, (area.end.x - from.x) / direction.x)
	elif direction.x < -0.001:
		best = minf(best, (area.position.x - from.x) / direction.x)
	if direction.y > 0.001:
		best = minf(best, (area.end.y - from.y) / direction.y)
	elif direction.y < -0.001:
		best = minf(best, (area.position.y - from.y) / direction.y)
	return maxf(best, 0.0)


func cancel_shot() -> void:
	aiming = false
	locked = false
	warning_line.visible = false


# ---------------------------------------------------------------------------
# Firing
# ---------------------------------------------------------------------------

func on_attack_frame(frame: int) -> void:
	if frame == fire_frame and locked:
		fire_beam()


func fire_beam() -> void:
	locked = false
	var is_echo := echo_firing
	echo_firing = false
	warning_line.visible = false
	var points := get_beam_points()
	Audio.play("boss_beam")

	# Hurt every player whose body touches the beam
	for target_player in Players.alive(get_tree()):
		var closest := Geometry2D.get_closest_point_to_segment(target_player.global_position, points[0], points[1])
		if closest.distance_to(target_player.global_position) <= beam_width / 2.0 + hit_margin:
			target_player.call("take_damage", laser_damage)

	# The beam: bright, then it thins out and fades
	for line in [beam_line, beam_core]:
		line.points = PackedVector2Array(points)
		line.visible = true
		line.modulate.a = 1.0
	beam_line.width = beam_width
	beam_core.width = beam_width * 0.35
	var tween := create_tween().set_parallel(true)
	tween.tween_property(beam_line, "width", beam_width * 0.2, beam_time)
	tween.tween_property(beam_line, "modulate:a", 0.0, beam_time)
	tween.tween_property(beam_core, "modulate:a", 0.0, beam_time)
	tween.chain().tween_callback(hide_beam)

	# IMPOSSIBLE: Echo laser, a second beam on a newly predicted line
	if Difficulty.is_impossible() and not is_echo:
		echo_left = ECHO_DELAY
		aim_point = predict_target()
		warning_line.visible = true
		warning_line.width = 5.0


func hide_beam() -> void:
	beam_line.visible = false
	beam_core.visible = false


func set_facing(new_facing: int) -> void:
	super(new_facing)
	muzzle.position.x = muzzle_offset * facing


func die() -> void:
	cancel_shot()
	super()


func update_animation() -> void:
	if aiming:
		return
	super()


# ---------------------------------------------------------------------------
# IMPOSSIBLE: Echo laser
# ---------------------------------------------------------------------------

const ECHO_DELAY := 0.4
var echo_left: float = 0.0
var echo_firing: bool = false


## The echo's line is locked from the start and blinks until it fires.
func update_echo(delta: float) -> void:
	if is_hurt:
		echo_left = 0.0
		warning_line.visible = false
		return
	echo_left -= delta
	warning_line.points = PackedVector2Array(get_beam_points())
	var blink := int(Time.get_ticks_msec() / 70.0) % 2 == 0
	warning_line.default_color = Color(1, 0.9, 0.9, 0.9) if blink else warning_color
	if echo_left <= 0.0:
		echo_firing = true
		fire_beam()
