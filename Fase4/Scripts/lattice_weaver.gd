extends Enemy

@export_group("Ranged attack")
@export var projectile_scene: PackedScene = preload("res://Fase4/Scenes/crystal_shard.tscn")
@export var projectile_damage: int = 45
@export var projectile_speed: float = 250.0
@export var attack_range: float = 480.0
@export var min_distance: float = 210.0
@export var max_shoot_height: float = 120.0
@export var shard_count: int = 3
@export var shard_spread_degrees: float = 18.0
@export var shoot_frame: int = 2

@export_group("Mines")
@export var mine_scene: PackedScene = preload("res://Fase4/Scenes/crystal_mine.tscn")
@export var mine_damage: int = 90
@export var mine_range: float = 260.0
@export var mine_cooldown: float = 7.0
@export var max_mines: int = 3

@onready var muzzle: Marker2D = $Muzzle

var muzzle_offset: float = 0.0
var mine_cooldown_left: float = 0.0
var my_mines: Array = []
var next_attack_is_mine: bool = false


func _ready() -> void:
	muzzle_offset = muzzle.position.x
	super()


func reset_enemy() -> void:
	super()
	mine_cooldown_left = mine_cooldown * 0.5
	my_mines.clear()
	next_attack_is_mine = false


func _physics_process(delta: float) -> void:
	mine_cooldown_left -= delta
	super(delta)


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
			next_attack_is_mine = can_place_mine() and absf(to_player.x) <= mine_range
			start_attack()
		return

	move_towards_player()


func set_facing(new_facing: int) -> void:
	super(new_facing)
	muzzle.position.x = muzzle_offset * facing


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


func can_place_mine() -> bool:
	if mine_cooldown_left > 0 or mine_scene == null or not is_on_floor():
		return false
	var alive: Array = []
	for mine in my_mines:
		if is_instance_valid(mine):
			alive.append(mine)
	my_mines = alive
	return my_mines.size() < max_mines


func place_mine() -> void:
	if mine_scene == null:
		return
	var mine := mine_scene.instantiate() as Node2D
	get_tree().current_scene.add_child(mine)
	mine.global_position = global_position + Vector2(-facing * 8, -6)
	mine.call("setup", mine_damage)
	my_mines.append(mine)
	mine_cooldown_left = mine_cooldown


func on_attack_frame(frame: int) -> void:
	if frame != shoot_frame:
		return
	if next_attack_is_mine:
		next_attack_is_mine = false
		place_mine()
		Audio.play("card_throw")
		return
	throw_shards()


func throw_shards() -> void:
	if projectile_scene == null or player == null:
		return
	Audio.play("plasma_shot")
	var aim := (player.global_position - muzzle.global_position).normalized()
	var count := maxi(1, shard_count)
	var spread := deg_to_rad(shard_spread_degrees)
	for i in count:
		var t := 0.5
		if count > 1:
			t = float(i) / float(count - 1)
		var angle := aim.angle() + lerpf(-spread, spread, t)
		var shard := projectile_scene.instantiate() as Node2D
		get_tree().current_scene.add_child(shard)
		shard.global_position = muzzle.global_position
		shard.call("launch", Vector2.from_angle(angle), projectile_speed, projectile_damage)
