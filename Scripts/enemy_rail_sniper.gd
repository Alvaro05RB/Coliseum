extends Enemy
## EnemyRailSniper: Round 2 futuristic long-range marksman.
## Keeps distance from the player, climbs/navigates the coliseum for a clear
## line of sight, projects a telegraphed magenta laser sight while charging,
## and fires a high-velocity straight rail bolt.

@export_group("Ranged attack")
@export var projectile_scene: PackedScene = preload("res://Scenes/rail_bolt.tscn")
@export var projectile_damage: int = 140
@export var projectile_speed: float = 620.0
@export var attack_range: float = 760.0
@export var min_distance: float = 250.0
@export var max_shoot_height: float = 160.0
## Frame of the "attack" animation where the railgun fires.
@export var shoot_frame: int = 4
## Frames before shoot_frame during which the laser sight tracks the player.
@export var lock_frame: int = 3

@onready var muzzle: Marker2D = $Muzzle
@onready var laser_sight: Line2D = $LaserSight

var muzzle_offset: float = 0.0
var locked_direction: Vector2 = Vector2.RIGHT


func _ready() -> void:
	muzzle_offset = muzzle.position.x
	super()
	laser_sight.visible = false


func reset_enemy() -> void:
	super()
	if laser_sight != null:
		laser_sight.visible = false
	locked_direction = Vector2(facing, 0)


func _physics_process(delta: float) -> void:
	super(delta)
	update_laser_sight()


func think() -> void:
	if not find_player():
		return

	var to_player := player.global_position - get_body_centre()
	var in_range := absf(to_player.x) <= attack_range
	var good_height := absf(to_player.y) <= max_shoot_height

	if in_range and good_height and has_clear_shot(get_body_centre()):
		if absf(to_player.x) < min_distance and back_away():
			return
		face_player()
		if cooldown_left <= 0:
			locked_direction = (player.global_position - muzzle.global_position).normalized()
			start_attack()
		return

	move_towards_player()


func has_clear_shot(from: Vector2) -> bool:
	if coliseum == null:
		return true
	return coliseum.has_line_of_sight(from, player.global_position)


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
	if frame < lock_frame and find_player():
		face_player()
		locked_direction = (player.global_position - muzzle.global_position).normalized()
	elif frame == shoot_frame:
		laser_sight.visible = false
		fire_rail_bolt()


func update_laser_sight() -> void:
	if is_dead or is_hurt or not is_attacking or sprite.animation != "attack" or sprite.frame >= shoot_frame:
		laser_sight.visible = false
		return

	if sprite.frame < lock_frame and find_player():
		locked_direction = (player.global_position - muzzle.global_position).normalized()

	var end_pos := muzzle.global_position + locked_direction * 900.0
	if coliseum != null:
		var step := 16.0
		var max_steps := 56
		for i in range(1, max_steps):
			var test_pos := muzzle.global_position + locked_direction * (i * step)
			if coliseum.is_solid_at(test_pos):
				end_pos = test_pos
				break

	laser_sight.visible = true
	laser_sight.clear_points()
	laser_sight.add_point(laser_sight.to_local(muzzle.global_position))
	laser_sight.add_point(laser_sight.to_local(end_pos))

	# Bright flash right before firing on lock_frame
	if sprite.frame >= lock_frame:
		laser_sight.width = 3.5
		laser_sight.default_color = Color(1.0, 0.75, 1.0, 0.95)
	else:
		laser_sight.width = 1.8
		laser_sight.default_color = Color(1.0, 0.2, 0.8, 0.65)


func fire_rail_bolt() -> void:
	Audio.play("bolt_shoot")
	var bolt := projectile_scene.instantiate() as Node2D
	get_tree().current_scene.add_child(bolt)
	bolt.global_position = muzzle.global_position
	var direction := locked_direction if locked_direction.length() > 0.1 else Vector2(facing, 0)
	bolt.call("launch", direction.normalized(), projectile_speed, projectile_damage)


func play_hit() -> void:
	laser_sight.visible = false
	super()


func die() -> void:
	laser_sight.visible = false
	super()
