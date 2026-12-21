class_name BossUnstuck
extends RefCounted
## Gets a walking boss out of a pit. Players could lure a boss between two
## walls it can't climb and attack it from outside, safe.
##
## The boss calls update() every physics frame. A boss is "trapped" when it
## stands on a floor closed by a wall on BOTH sides, the player it chases is
## not on that floor, and this has lasted "trap_time" seconds (in that time
## it may still climb out by itself). Then, when it is free to choose its
## next move, it asks is_trapped() and gets out:
##   - with find_spot() it picks a floor spot near the player, and
##   - warp() hides it, shows a warning where it will come out (for
##     "warn_time" seconds) and then puts it there.

const MARKER_SCRIPT := preload("res://Scripts/warp_marker.gd")

## Seconds trapped before it warps out.
var trap_time: float = 3.0
## Seconds the warning shows before it comes out.
var warn_time: float = 0.75
var trapped_for: float = 0.0
var warping: bool = false


func update(boss: CharacterBody2D, target: Node2D, delta: float) -> void:
	if warping or not boss.is_on_floor():
		return  # in the air (maybe trying to jump out): keep counting later
	if in_pit(boss, target):
		trapped_for += delta
	else:
		trapped_for = 0.0


func is_trapped() -> bool:
	return not warping and trapped_for >= trap_time


## True if the boss stands on a floor with walls at both ends (at least 2
## tiles high, so it is a real wall, not a step), and the target isn't on it.
func in_pit(boss: Node2D, target: Node2D) -> bool:
	var coliseum := get_coliseum(boss)
	if coliseum == null or target == null or not is_instance_valid(target):
		return false
	var cell := coliseum.get_standing_cell(boss.global_position)
	if not coliseum.is_standable(cell.x, cell.y):
		return false
	var run := coliseum.get_floor_run(cell)
	if not is_wall(coliseum, run.x - 1, cell.y) or not is_wall(coliseum, run.y + 1, cell.y):
		return false
	# The target on the same floor: it can walk to them
	var feet: Vector2 = target.global_position
	if target.has_method("get_feet_position"):
		feet = target.call("get_feet_position")
	var target_cell := coliseum.get_standing_cell(feet)
	return not (target_cell.y == cell.y and target_cell.x >= run.x and target_cell.x <= run.y)


func is_wall(coliseum: Coliseum, x: int, y: int) -> bool:
	return is_solid(coliseum, x, y) and is_solid(coliseum, x, y - 1)


func is_solid(coliseum: Coliseum, x: int, y: int) -> bool:
	return not coliseum.is_inside(x, y) or coliseum.grid[y][x] == Coliseum.SOLID


## A floor spot near the target with room for a big body (3 tiles wide, 3
## high), not in the pit it is leaving, from where it sees the target.
## Same floor as the target first. Vector2.INF if there is none.
func find_spot(boss: Node2D, target: Node2D) -> Vector2:
	var coliseum := get_coliseum(boss)
	if coliseum == null or target == null:
		return Vector2.INF
	var feet: Vector2 = target.global_position
	if target.has_method("get_feet_position"):
		feet = target.call("get_feet_position")
	var target_cell := coliseum.get_standing_cell(feet)
	var my_run := coliseum.get_floor_run(coliseum.get_standing_cell(boss.global_position))
	var my_row := coliseum.get_standing_cell(boss.global_position).y
	var best := Vector2.INF
	var best_score := INF
	for key in coliseum.reachable:
		var cell: Vector2i = key
		if cell.y == my_row and cell.x >= my_run.x and cell.x <= my_run.y:
			continue  # still in the pit
		var run := coliseum.get_floor_run(cell)
		if cell.x - run.x < 1 or run.y - cell.x < 1:
			continue  # room on both sides for the body
		var roomy := true
		for x in [cell.x - 1, cell.x, cell.x + 1]:
			if not coliseum.is_empty(x, cell.y - 2):
				roomy = false
		if not roomy:
			continue
		var where := coliseum.cell_to_world(cell)
		var dx := absf(where.x - feet.x)
		if dx < 150.0 or dx > 450.0:
			continue
		var score := absi(cell.y - target_cell.y) * 6.0 + absf(dx - 260.0) / 64.0
		if not coliseum.blast_reaches(where + Vector2(0, -80), target.global_position):
			score += 20.0
		if score < best_score:
			best_score = score
			best = where
	return best


## Hides the boss, shows the warning at "to", then puts the boss there.
## "on_arrive" is called once it is out (to choose what it does next).
func warp(boss: CharacterBody2D, to: Vector2, color: Color, on_arrive: Callable) -> void:
	warping = true
	trapped_for = 0.0
	var tree := boss.get_tree()
	var marker := Node2D.new()
	marker.set_script(MARKER_SCRIPT)
	marker.set("color", color)
	marker.set("life", warn_time)
	tree.current_scene.add_child(marker)
	marker.global_position = to
	var layer := boss.collision_layer
	boss.collision_layer = 0  # can't be hit while gone
	boss.visible = false
	boss.velocity = Vector2.ZERO
	boss.set_physics_process(false)
	await tree.create_timer(warn_time, false).timeout
	if not is_instance_valid(boss):
		return
	boss.global_position = to + Vector2(0, -2)
	boss.visible = true
	boss.collision_layer = layer
	boss.set_physics_process(true)
	warping = false
	on_arrive.call()


static func get_coliseum(node: Node) -> Coliseum:
	return node.get_tree().get_first_node_in_group("coliseum") as Coliseum
