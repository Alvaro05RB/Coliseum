extends Enemy
## EnemyNinja (phase 5): melee, attacks with a dash.
## Chases the player across the coliseum (see enemy_base.gd). When the player
## is on his level, in range and with nothing solid in between, he:
##   1. "windup":  stops and glows red for a moment (the warning),
##   2. "dash":    dashes through the player, hurting him once,
##   3. "recover": finishes with a slash and stands still for a moment.
##
## He never dashes off an edge or into a wall: before dashing he asks the
## coliseum for the stretch of floor he stands on (get_floor_run) and the
## dash stops at its end.

@export_group("Dash attack")
@export var dash_damage: int = 160
## He dashes when the player is closer than this (pixels, horizontally)...
@export var dash_range: float = 420.0
## ...and less than this far up or down.
@export var max_dash_height: float = 70.0
@export var dash_speed: float = 1150.0
## How far past the player he keeps dashing (pixels).
@export var dash_overshoot: float = 120.0
## Seconds of warning before the dash.
@export var windup_time: float = 0.28
## The dash never lasts more than this (seconds).
@export var max_dash_time: float = 0.6
## He stops this far (pixels) from the end of his platform.
@export var edge_margin: float = 24.0
@export var windup_color: Color = Color(1.6, 0.5, 0.5)

@onready var attack_hitbox: Area2D = $AttackHitbox

## "", "windup", "dash" or "recover"
var dash_state: String = ""
var dash_dir: int = 1
var dash_target_x: float = 0.0
var dash_time_left: float = 0.0
var dash_hit_done: bool = false
var return_cut_done: bool = false


func reset_enemy() -> void:
	dash_state = ""
	return_cut_done = false
	super()


func _physics_process(delta: float) -> void:
	super(delta)
	if is_dead:
		return
	match dash_state:
		"windup":
			dash_time_left -= delta
			if not is_attacking:
				end_dash_attack()  # a hit interrupted him
			elif dash_time_left <= 0:
				start_dash()
		"dash":
			dash_time_left -= delta
			hit_player_once()
			var arrived := (dash_target_x - global_position.x) * dash_dir <= 0
			if not is_attacking or arrived or dash_time_left <= 0 or is_on_wall() or not is_on_floor():
				finish_dash()
		"recover":
			if not is_attacking:
				end_dash_attack()


func think() -> void:
	if not find_player():
		return
	var to_player := player.global_position - get_body_centre()
	var same_level := absf(player.get_feet_position().y - global_position.y) <= max_dash_height
	if same_level and absf(to_player.x) <= dash_range and cooldown_left <= 0 and has_clear_path():
		start_windup()
		return
	move_towards_player()


## Nothing solid between him and the player.
func has_clear_path() -> bool:
	if coliseum == null:
		return true
	return coliseum.has_line_of_sight(get_body_centre(), player.global_position)


func start_windup() -> void:
	face_player()
	dash_dir = facing
	is_attacking = true
	dash_state = "windup"
	dash_time_left = windup_time
	sprite.play("dash_windup")
	sprite.modulate = windup_color  # glows red: the warning
	create_tween().tween_property(sprite, "modulate", Color.WHITE, windup_time)


func start_dash() -> void:
	# Aim past where the player is NOW, but never past the end of this floor
	dash_target_x = player.global_position.x + dash_dir * dash_overshoot if player != null else global_position.x + dash_dir * 300.0
	if coliseum != null:
		var run := coliseum.get_floor_run(coliseum.get_standing_cell(global_position))
		var left_x := coliseum.cell_to_world(Vector2i(run.x, 0)).x - TILE_SIZE_PX / 2.0 + edge_margin
		var right_x := coliseum.cell_to_world(Vector2i(run.y, 0)).x + TILE_SIZE_PX / 2.0 - edge_margin
		dash_target_x = clampf(dash_target_x, left_x, right_x)
	dash_state = "dash"
	dash_time_left = max_dash_time
	dash_hit_done = false
	sprite.play("dash")
	Audio.play("enemy_slash")


## Slash at the end of the dash (can still hit if the dash missed).
func finish_dash() -> void:
	if not is_attacking:
		end_dash_attack()
		return
	dash_state = "recover"
	sprite.play("dash_end")
	hit_player_once()


func end_dash_attack() -> void:
	dash_state = ""
	return_cut_done = false
	is_attacking = false
	cooldown_left = attack_cooldown


func get_attack_velocity_x() -> float:
	if dash_state == "dash":
		return dash_dir * dash_speed
	return 0.0


## Hurts whoever is in the hitbox, only once per dash.
func hit_player_once() -> void:
	if dash_hit_done:
		return
	for body in attack_hitbox.get_overlapping_bodies():
		if body.has_method("take_damage") and not body.get("is_dead") \
				and Coliseum.reaches(self, get_body_centre(), body):
			body.call("take_damage", dash_damage)
			dash_hit_done = true


func _on_animation_finished() -> void:
	if sprite.animation == "dash_end":
		# IMPOSSIBLE: Return cut, a second dash back through the player
		if Difficulty.is_impossible() and not return_cut_done and can_return_cut():
			return_cut_done = true
			start_windup()
			return
		end_dash_attack()
		return
	super()


func set_facing(new_facing: int) -> void:
	super(new_facing)
	# The hitbox covers his body and a bit in front
	attack_hitbox.position.x = 20.0 * facing


func update_animation() -> void:
	if dash_state != "":
		return
	super()


## The player is still on his level, within reach, nothing in between.
func can_return_cut() -> bool:
	if not find_player():
		return false
	var same_level := absf(player.get_feet_position().y - global_position.y) <= max_dash_height
	return same_level and absf(player.global_position.x - global_position.x) <= dash_range and has_clear_path()
