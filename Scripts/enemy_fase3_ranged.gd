extends Enemy
## Phase 3 archer (ranged).
## Like EnemyLuis he never goes into melee: he moves around the coliseum
## (see enemy_base.gd) until he is in range, at the player's height and with
## nothing solid in between, then stays there and shoots. If the player gets
## too close he backs away (if there is floor behind him).
## His arrows fly fast and STRAIGHT (no homing): step out of the line.

@export_group("Bow")
@export var arrow_scene: PackedScene = preload("res://Scenes/plasma_bolt.tscn")
@export var arrow_damage: int = 90
@export var arrow_speed: float = 600.0
## He shoots when the player is closer than this (pixels, horizontally).
@export var attack_range: float = 560.0
## If the player is closer than this, he backs away.
@export var min_distance: float = 220.0
## Max height difference (pixels) to shoot.
@export var max_shoot_height: float = 100.0
## Frame of the "attack" animation where the arrow leaves the bow.
@export var shoot_frame: int = 4
@export var arrow_color: Color = Color(1.4, 0.45, 0.95)

@onready var muzzle: Marker2D = $Muzzle

var muzzle_offset: float = 0.0
var aim := Vector2.RIGHT  # chosen when the bow is drawn


func _ready() -> void:
	muzzle_offset = muzzle.position.x
	super()  # the rest of _ready() is in enemy_base.gd


func think() -> void:
	if not find_player():
		return

	var to_player := player.global_position - get_body_centre()
	var in_range := absf(to_player.x) <= attack_range
	var same_height := absf(to_player.y) <= max_shoot_height

	if in_range and same_height and has_clear_shot(get_body_centre()):
		if absf(to_player.x) < min_distance and back_away():
			return
		face_player()
		if cooldown_left <= 0:
			start_attack()
		return

	move_towards_player()


## True if nothing solid (pillar, wall) is between "from" and the player.
func has_clear_shot(from: Vector2) -> bool:
	if coliseum == null:
		return true
	return coliseum.has_line_of_sight(from, player.global_position)


## Walks away from the player. Returns false if he can't (edge or wall
## behind him, or stepping back would block his shot).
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


func set_facing(new_facing: int) -> void:
	super(new_facing)
	muzzle.position.x = muzzle_offset * facing


func on_attack_frame(frame: int) -> void:
	if frame == 0 or frame == shoot_frame - 1:
		# Aim while drawing the bow; the last aim (one frame before the
		# release) is where the arrow goes, so a late dodge still works
		if player != null:
			aim = (player.global_position - muzzle.global_position).normalized()
	if frame == shoot_frame:
		shoot_arrow()
		if Difficulty.is_impossible():
			shoot_volley()


## IMPOSSIBLE: Volley. Two more arrows, 0.15 s apart, each one re-aimed.
func shoot_volley() -> void:
	for i in 2:
		await get_tree().create_timer(0.15, false).timeout
		if not is_inside_tree() or is_dead or is_hurt or not visible:
			return
		if player != null:
			aim = (player.global_position - muzzle.global_position).normalized()
		shoot_arrow()


func shoot_arrow() -> void:
	if arrow_scene == null:
		return
	Audio.play("bolt_shoot")
	var arrow := arrow_scene.instantiate() as Node2D
	get_tree().current_scene.add_child(arrow)
	arrow.global_position = muzzle.global_position
	arrow.modulate = arrow_color
	arrow.set("wobble_angle", 0.0)
	arrow.set("pulse_amount", 0.05)
	# Long and thin: stretch the bolt's sprite (the bolt turns to face its
	# flight by itself, and it resets its own scale when it pops in)
	var look := arrow.get_node_or_null("Sprite2D") as Sprite2D
	if look != null:
		look.scale *= Vector2(1.8, 0.55)
		arrow.set("sprite_scale", look.scale)
	arrow.call("launch", aim, arrow_speed, arrow_damage)
