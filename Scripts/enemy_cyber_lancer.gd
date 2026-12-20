extends Enemy
## EnemyCyberLancer (phase 2): melee, a plasma glaive with a DOUBLE attack.
## Chases the player across the coliseum (see enemy_base.gd). When the player
## is in front of him, on his level and within the glaive's long reach:
##   1. "glint":  stops, the glaive flashes cyan (the warning, 0.45 s).
##   2. "thrust": steps forward with a long straight poke. Far reach, but
##                only at body height: jumping over it is the answer...
##   3. "arc":    ...which is why the second hit is a rising sweep that hits
##                ABOVE him and on BOTH sides (it punishes jumping over him).
##   4. "recover": a short pause, the moment to punish him.
## Different from Adrian (two slashes in place, short reach) and the Ninja
## (a dash through the player): one long poke, then an anti-air sweep.
## A hit during the glint or the thrust stops the combo (normal flinch).

const SHEET := preload("res://Sprites/Phase2_Enemy2.png")

@export_group("Glaive combo")
@export var thrust_damage: int = 65
@export var arc_damage: int = 75
## He starts the combo when the player is closer than this (pixels, horizontally)...
@export var attack_range: float = 210.0
## ...and less than this far up or down.
@export var max_attack_height: float = 110.0
@export var glint_time: float = 0.4
## Forward speed during the thrust step (pixels/second).
@export var thrust_step_speed: float = 320.0
## The poke's hit area, in front of him: from his centre to this far...
@export var thrust_reach: float = 190.0
## ...and this tall.
@export var thrust_height: float = 70.0
## The rising sweep's hit area: this far to each side...
@export var arc_half_width: float = 120.0
## ...from his feet up to this high.
@export var arc_height: float = 230.0
@export var recover_time: float = 0.45
## He stops this far (pixels) from the end of his platform when stepping.
@export var edge_margin: float = 24.0
@export var glint_color: Color = Color(0.6, 1.8, 2.0)

## "", "glint", "thrust", "arc" or "recover"
var combo_state: String = ""
var state_left: float = 0.0
var hit_done: bool = false
var step_limit_x: float = 0.0
## Last hit area, only drawn for a moment (shows the arc's reach).
var flash_rect := Rect2()
var flash_left: float = 0.0


func _ready() -> void:
	sprite.sprite_frames = SheetFrames.build("phase2_enemy2", SHEET, Vector2i(64, 64), {
		&"idle": [SheetFrames.row(0, 0, 7), 8.0, true],
		&"run": [SheetFrames.row(1, 0, 7), 11.0, true],
		&"jump": [[Vector2i(3, 1)], 5.0, true],
		&"fall": [[Vector2i(1, 1)], 5.0, true],
		&"glint": [[Vector2i(0, 2), Vector2i(7, 2)], 6.0, true],
		&"thrust": [SheetFrames.row(2, 4, 6), 12.0, false],
		&"arc": [SheetFrames.row(2, 1, 3), 11.0, false],
		&"recover": [[Vector2i(7, 2)], 4.0, false],
		&"attack": [SheetFrames.row(2, 0, 7), 12.0, false],  # unused, base needs it
		&"hit": [[Vector2i(0, 3), Vector2i(1, 3), Vector2i(0, 3)], 12.0, false],
		&"death": [SheetFrames.row(3, 2, 7), 10.0, false],
	})
	super()


func reset_enemy() -> void:
	combo_state = ""
	flash_left = 0.0
	super()


func _physics_process(delta: float) -> void:
	super(delta)
	flash_left -= delta
	if flash_left > -0.1:
		queue_redraw()
	if combo_state == "" or is_dead:
		return
	if not is_attacking:
		end_combo()  # a hit interrupted him
		return
	state_left -= delta
	match combo_state:
		"glint":
			if state_left <= 0:
				start_thrust()
		"thrust":
			if not hit_done and sprite.frame >= 1:
				hit_area(get_thrust_rect(), thrust_damage)
			if state_left <= 0:
				start_arc()
		"arc":
			if not hit_done and sprite.frame >= 1:
				hit_area(get_arc_rect(), arc_damage)
			if state_left <= 0:
				combo_state = "recover"
				state_left = recover_time
				sprite.play("recover")
		"recover":
			if state_left <= 0:
				end_combo()


func think() -> void:
	if not find_player():
		return
	var to_player := player.global_position - get_body_centre()
	if absf(to_player.x) <= attack_range and absf(to_player.y) <= max_attack_height and cooldown_left <= 0:
		if coliseum == null or coliseum.has_line_of_sight(get_body_centre(), player.global_position):
			start_glint()
			return
	move_towards_player()


func start_glint() -> void:
	face_player()
	is_attacking = true
	combo_state = "glint"
	state_left = glint_time
	sprite.play("glint")
	sprite.modulate = glint_color  # the glaive flashes: the warning
	create_tween().tween_property(sprite, "modulate", Color.WHITE, glint_time)
	Audio.play("sword_swing")


func start_thrust() -> void:
	combo_state = "thrust"
	hit_done = false
	sprite.play("thrust")
	state_left = 3.0 / 12.0 + 0.05
	Audio.play("enemy_slash")
	# The step never goes past the end of his platform
	step_limit_x = global_position.x + facing * 200.0
	if coliseum != null:
		var run := coliseum.get_floor_run(coliseum.get_standing_cell(global_position))
		var end_cell := run.y if facing > 0 else run.x
		step_limit_x = coliseum.cell_to_world(Vector2i(end_cell, 0)).x + facing * (TILE_SIZE_PX / 2.0 - edge_margin)


func start_arc() -> void:
	combo_state = "arc"
	hit_done = false
	sprite.play("arc")
	state_left = 3.0 / 11.0 + 0.05
	Audio.play("enemy_slash")
	# IMPOSSIBLE: Arc wave, the sweep also sends a plasma bolt out each side
	if Difficulty.is_impossible():
		for dir in [-1, 1]:
			var bolt := ARC_BOLT_SCENE.instantiate() as Node2D
			bolt.modulate = Color(0.4, 1.0, 1.0)
			get_tree().current_scene.add_child(bolt)
			bolt.global_position = get_body_centre() + Vector2(dir * 40.0, 0.0)
			bolt.call("launch", Vector2(dir, 0), 380.0, int(arc_damage * 0.5))


const ARC_BOLT_SCENE := preload("res://Scenes/plasma_bolt.tscn")


func end_combo() -> void:
	combo_state = ""
	if is_attacking:
		is_attacking = false
	cooldown_left = attack_cooldown


func get_attack_velocity_x() -> float:
	if combo_state == "thrust" and sprite.frame <= 1 and (step_limit_x - global_position.x) * facing > 0:
		return facing * thrust_step_speed
	return 0.0


## The poke: a long, low box in front of him.
func get_thrust_rect() -> Rect2:
	var centre := get_body_centre()
	var x := centre.x if facing > 0 else centre.x - thrust_reach
	return Rect2(x, centre.y - thrust_height / 2.0, thrust_reach, thrust_height)


## The rising sweep: both sides and above him.
func get_arc_rect() -> Rect2:
	return Rect2(global_position.x - arc_half_width, global_position.y - arc_height,
		arc_half_width * 2.0, arc_height)


## Hurts every player whose body touches "area" (once per hit).
func hit_area(area: Rect2, damage: int) -> void:
	hit_done = true
	flash_rect = area
	flash_left = 0.12
	var grown := area.grow(22.0)  # roughly the player's half width
	for target in Players.alive(get_tree()):
		if grown.has_point(target.global_position) and Coliseum.reaches(self, get_body_centre(), target):
			target.call("take_damage", damage)


## A quick cyan streak over the area that was just hit (shows the reach).
func _draw() -> void:
	if flash_left <= 0:
		return
	var local := Rect2(to_local(flash_rect.position), flash_rect.size)
	draw_rect(local, Color(0.3, 0.95, 1.0, 0.18 * flash_left / 0.12))
	draw_rect(local, Color(0.6, 1.0, 1.0, 0.5 * flash_left / 0.12), false, 2.0)


func update_animation() -> void:
	if combo_state != "":
		return
	super()
