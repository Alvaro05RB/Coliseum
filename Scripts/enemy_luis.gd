extends Enemy
## EnemyLuis: ranged card thrower.
## He never goes into melee. He moves around the coliseum (see enemy_base.gd)
## only until he is in range, at the player's height and with nothing solid
## in between, then stays there and throws cards (they follow the player for
## a few seconds, see card_projectile.gd). If the player gets too close he backs away (if there is
## floor behind him), otherwise he keeps throwing.

@export_group("Ranged attack")
@export var projectile_scene: PackedScene = preload("res://Scenes/card_projectile.tscn")
@export var projectile_damage: int = 100
@export var projectile_speed: float = 280.0
## He throws when the player is closer than this (pixels, horizontally).
@export var attack_range: float = 450.0
## If the player is closer than this, he backs away.
@export var min_distance: float = 200.0
## Max height difference (pixels) to throw. Further up or down, he moves
## to the player's level first.
@export var max_shoot_height: float = 100.0
## Frame of the "attack" animation where the cards leave his hand.
@export var shoot_frame: int = 2

@onready var muzzle: Marker2D = $Muzzle

var muzzle_offset: float = 0.0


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
		# Too close: step back first (only if there is floor behind him)
		if absf(to_player.x) < min_distance and back_away():
			return
		# Stay here and throw
		face_player()
		if cooldown_left <= 0:
			start_attack()
		return

	# Not in a good spot yet (too far, wrong height, or something solid in
	# the way): move towards the player. On the same level this walks up to
	# the obstacle and jumps over it; on other levels it climbs or drops.
	move_towards_player()


## True if nothing solid (pillar, wall) is between "from" and the player.
func has_clear_shot(from: Vector2) -> bool:
	if coliseum == null:
		return true
	return coliseum.has_line_of_sight(from, player.global_position)


## Walks away from the player. Returns false if he can't: an edge or a wall
## behind him, or stepping back would put an obstacle between them.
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
	if frame == shoot_frame:
		throw_cards()


func throw_cards() -> void:
	Audio.play("card_throw")
	# Aim at the player's body (or straight ahead if he's gone)
	var direction := Vector2(facing, 0)
	if player != null:
		direction = (player.global_position - muzzle.global_position).normalized()
	# IMPOSSIBLE: Full house, a fan of 3 cards
	var angles: Array = [0.0]
	if Difficulty.is_impossible():
		angles = [0.0, deg_to_rad(-18.0), deg_to_rad(18.0)]
	for angle in angles:
		var card := projectile_scene.instantiate() as Node2D
		get_tree().current_scene.add_child(card)
		card.global_position = muzzle.global_position
		card.call("launch", direction.rotated(angle), projectile_speed, projectile_damage)
