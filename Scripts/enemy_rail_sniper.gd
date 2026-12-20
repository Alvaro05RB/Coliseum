extends Enemy
## EnemyRailSniper (phase 2): long-range rifleman.
## Moves around the coliseum (see enemy_base.gd) until the player is in
## range, roughly at his height and with nothing solid in between, then:
##   1. "charge": plants his feet and charges the rail rifle (a magenta orb
##      grows at the muzzle, ~0.9 s). His aim LOCKS the moment the charge
##      starts (a thin line shows it): it doesn't follow the player
##      and doesn't predict him, so just moving away is enough to dodge.
##   2. "fire":   shoots a rail slug (rail_slug.gd): slow at first, then
##      faster and faster. It breaks on walls.
## The slug can be PARRIED with the sword (it flies back and hurts enemies)
## or shot down with a bolt. If the player gets too close he backs away.
## A hit while charging cancels the shot (normal flinch, see enemy_base.gd).

const SHEET := preload("res://Sprites/Phase2_Enemy1.png")
const SLUG_SCRIPT := preload("res://Scripts/rail_slug.gd")

@export_group("Rail shot")
@export var slug_damage: int = 100
## He fires when the player is closer than this (pixels, horizontally)...
@export var attack_range: float = 620.0
## ...and further than this (closer: he backs away first).
@export var min_distance: float = 280.0
## Max height difference (pixels) to fire.
@export var max_shoot_height: float = 160.0
## Seconds the rifle charges before firing (the warning).
@export var charge_time: float = 0.8
@export var aim_color: Color = Color(1.0, 0.25, 0.85, 0.55)

@onready var muzzle: Marker2D = $Muzzle

var muzzle_offset: float = 0.0
## "", "charge" or "fire"
var shot_state: String = ""
var charge_left: float = 0.0
var aim_dir := Vector2.RIGHT
var aim_line: Line2D = null


func _ready() -> void:
	sprite.sprite_frames = SheetFrames.build("phase2_enemy1", SHEET, Vector2i(64, 64), {
		&"idle": [SheetFrames.row(0, 0, 7), 8.0, true],
		&"run": [SheetFrames.row(1, 0, 7), 10.0, true],
		&"jump": [[Vector2i(3, 1)], 5.0, true],
		&"fall": [[Vector2i(1, 1)], 5.0, true],
		&"charge": [SheetFrames.row(2, 0, 3), 4.0 / charge_time, false],
		&"attack": [SheetFrames.row(2, 4, 7), 10.0, false],
		&"hit": [[Vector2i(0, 3), Vector2i(1, 3), Vector2i(0, 3)], 12.0, false],
		&"death": [SheetFrames.row(3, 2, 7), 10.0, false],
	})
	muzzle_offset = muzzle.position.x
	aim_line = Line2D.new()
	aim_line.width = 2.0
	aim_line.default_color = aim_color
	aim_line.texture_mode = Line2D.LINE_TEXTURE_NONE
	aim_line.top_level = true
	aim_line.visible = false
	add_child(aim_line)
	super()


func reset_enemy() -> void:
	shot_state = ""
	double_tap_pending = false
	if aim_line != null:
		aim_line.visible = false
	super()


func _physics_process(delta: float) -> void:
	super(delta)
	if shot_state == "fire" and not is_attacking:
		shot_state = ""  # the shot is done (or a hit cut the recoil short)
	if shot_state == "charge":
		charge_left -= delta
		if not is_attacking or is_dead:
			cancel_shot()  # a hit interrupted him
		elif charge_left <= 0:
			fire()
		else:
			update_aim_line()


func think() -> void:
	if not find_player():
		return
	var to_player := player.global_position - get_body_centre()
	var in_range := absf(to_player.x) <= attack_range
	var same_height := absf(to_player.y) <= max_shoot_height

	if in_range and same_height and has_clear_shot(muzzle.global_position):
		if absf(to_player.x) < min_distance and back_away():
			return
		face_player()
		if cooldown_left <= 0:
			start_charge()
		return
	move_towards_player()


func has_clear_shot(from: Vector2) -> bool:
	if coliseum == null:
		return true
	return coliseum.has_line_of_sight(from, player.global_position)


## Walks away from the player (false if there is no floor behind him, or
## stepping back would hide the player behind a wall).
func back_away() -> bool:
	var dir := -1 if player.global_position.x > global_position.x else 1
	if coliseum != null:
		var my_cell := coliseum.get_standing_cell(global_position)
		if not coliseum.is_standable(my_cell.x + dir, my_cell.y):
			return false
		if not has_clear_shot(get_body_centre() + Vector2(dir * TILE_SIZE_PX, 0)):
			return false
	walk(dir)
	return true


func start_charge() -> void:
	is_attacking = true
	shot_state = "charge"
	charge_left = charge_time
	aim_dir = (player.global_position - muzzle.global_position).normalized()
	sprite.play("charge")
	sprite.frame = 0
	Audio.play("boss_beam_warn")
	update_aim_line()
	aim_line.visible = true


## The aim line from the muzzle along the locked aim, up to the first wall.
func update_aim_line() -> void:
	var from := muzzle.global_position
	var length := 900.0
	if coliseum != null:
		var step := 24.0
		var travelled := step
		while travelled < length and not coliseum.is_solid_at(from + aim_dir * travelled):
			travelled += step
		length = travelled
	aim_line.clear_points()
	# It blinks in the last part of the charge: about to fire
	var blink := charge_left < charge_time * 0.35 and int(charge_left * 20.0) % 2 == 0
	aim_line.default_color = Color(aim_color, 0.9) if blink else aim_color
	aim_line.points = PackedVector2Array([from, from + aim_dir * length])


func fire() -> void:
	Audio.play("plasma_shot")
	var slug := Area2D.new()
	slug.set_script(SLUG_SCRIPT)
	get_tree().current_scene.add_child(slug)
	slug.global_position = muzzle.global_position
	slug.call("launch", aim_dir, slug_damage)

	# IMPOSSIBLE: Double tap. A quick second charge, re-aimed, with its own line.
	if Difficulty.is_impossible() and not double_tap_pending and player != null:
		double_tap_pending = true
		shot_state = "charge"
		charge_left = DOUBLE_TAP_CHARGE
		face_player()
		aim_dir = (player.global_position - muzzle.global_position).normalized()
		sprite.play("charge")
		sprite.frame = 0
		Audio.play("boss_beam_warn")
		update_aim_line()
		return
	double_tap_pending = false
	shot_state = "fire"
	aim_line.visible = false
	sprite.play("attack")
	sprite.frame = 0


const DOUBLE_TAP_CHARGE := 0.35
var double_tap_pending: bool = false


func cancel_shot() -> void:
	shot_state = ""
	double_tap_pending = false
	aim_line.visible = false


func _on_animation_finished() -> void:
	if sprite.animation == "attack":
		shot_state = ""
	super()


func die() -> void:
	cancel_shot()
	super()


func set_facing(new_facing: int) -> void:
	super(new_facing)
	muzzle.position.x = muzzle_offset * facing
