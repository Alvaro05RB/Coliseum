class_name Coliseum
extends Node2D
## Procedural futuristic coliseum.
##
## How it works:
##   1. A "logic grid" (grid[y][x]) is filled using a seeded random generator.
##   2. The grid is validated: closed limits, no obstructed platforms and
##      every surface reachable from the spawn point.
##   3. The grid is painted on the TileMapLayers.
## The same seed always gives the same coliseum.
##
## Keys while running:  F3 = toggle debug view.

# Values stored in the logic grid
const EMPTY := 0
const SOLID := 1
const PLATFORM := 2

# Tileset info (see Tilesets/coliseum_tileset.tres)
const TILE_SIZE := 64
## Tile themes: each one is a different image source in the TileSet (same
## tiles and collisions, different art). Their order matches the TileSet.
const THEME_NAMES := ["Neon Grid", "Ember Forge", "Toxic Lab", "Crystal Vault", "Royal Arena"]
const WALL_TILE := Vector2i(0, 0)
const FLOOR_TILE := Vector2i(1, 0)
const PLATFORM_TILE := Vector2i(2, 0)
const PILLAR_TILE := Vector2i(3, 0)
const BACKGROUND_TILE := Vector2i(0, 1)
const BACKGROUND_LIGHT_TILE := Vector2i(1, 1)
const GROUND_SPAWNER_TILE := Vector2i(2, 1)
const AIR_SPAWNER_TILE := Vector2i(3, 1)
const NAV_WALK_COST: float = 1.0
const NAV_JUMP_BASE_COST: float = 1.05
const NAV_JUMP_TILE_COST: float = 0.15
const NAV_JUMP_RISE_COST: float = 0.08
const NAV_JUMP_DROP_COST: float = 0.04
const NAV_FALL_BASE_COST: float = 1.8
const NAV_FALL_TILE_COST: float = 0.12
const NAV_COST_EPSILON: float = 0.0001
const NAV_INFINITY: float = 1.0e20

@export_group("Seed")
## Seed of the coliseum. 0 = pick a random one (it is printed in the Output).
@export var map_seed: int = 0
## If greater than 0, tests seeds 1..N on start and prints the results.
@export var batch_test_count: int = 0

@export_group("Look")
## Tile theme: -1 = a random one every time the game starts, or 0 to 4 to
## always use the same one (see THEME_NAMES).
@export var tile_theme: int = -1

@export_group("Arena size (tiles)")
@export var width: int = 40
@export var height: int = 22

@export_group("Player abilities (tiles)")
@export var max_jump_height: int = 3
@export var max_jump_distance: int = 4
@export var player_height_tiles: int = 2

@export_group("Layout")
@export var platform_tiers: int = 4
@export var min_platforms_per_tier: int = 1
@export var max_platforms_per_tier: int = 3
@export var min_platform_length: int = 3
@export var max_platform_length: int = 6
@export var pillar_count: int = 2
## Builds the left half and mirrors it, like a real coliseum.
@export var symmetric: bool = true

@export_group("Spawners")
@export var ground_spawner_scene: PackedScene = preload("res://Scenes/ground_spawner.tscn")
@export var air_spawner_scene: PackedScene = preload("res://Scenes/air_spawner.tscn")
@export var ground_spawner_count: int = 4
@export var air_spawner_count: int = 2
## Spawners are never closer than this (in tiles) to the player spawn.
@export var spawner_min_distance_to_player: int = 6
## Every this many seconds, some spawners move to a new place.
@export var relocate_interval: float = 10.0
## How many spawners move each time.
@export var spawners_to_move: int = 2

@export_group("Power-ups")
@export var power_up_scene: PackedScene = preload("res://Scenes/power_up.tscn")
## Every this many seconds a random power-up appears on a floor or platform.
@export var power_up_interval: float = 12.0
## Never more than this many power-ups on the map at the same time.
@export var max_power_ups: int = 3

@export_group("Traps")
@export var trap_scene: PackedScene = preload("res://Scenes/arena_trap.tscn")
@export var trap_count: int = 2

@export_group("Testing")
@export var max_attempts: int = 10
@export var show_debug: bool = false  # F3 toggles it (debug builds only)

@export_group("Player")
## Player to move to the spawn point after generating.
@export var player: Node2D
## Distance in pixels from the player's origin to its feet.
@export var player_feet_offset: float = 64.0

@onready var background: TileMapLayer = $Background
@onready var ground: TileMapLayer = $Ground
@onready var spawners: Node2D = $Spawners
@onready var power_ups: Node2D = $PowerUps
@onready var traps: Node2D = $Traps

var rng := RandomNumberGenerator.new()
var theme_source: int = 0  # TileSet source used to paint (the chosen theme)
var grid: Array = []
var current_seed: int = 0

# Results of the last validation
var reachable: Dictionary = {}  # Vector2i -> true
var problem_cells: Array = []   # Vector2i cells that failed
var errors: Array = []          # error messages
var last_attempts: int = 0
var last_used_fallback: bool = false

# Cells where spawners go
var ground_spawner_cells: Array = []
var air_spawner_cells: Array = []
var relocate_time_left: float = 0.0

# Pathfinding for enemies (see "Pathfinding for enemies" below)
var nav_moves: Dictionary = {}     # cell -> cells reachable with one move
var nav_incoming: Dictionary = {}  # cell -> cells that reach it with one move
var nav_fields: Dictionary = {}    # goal cell -> estimated movement-cost field

var power_up_time_left: float = 0.0


func _ready() -> void:
	add_to_group("coliseum")  # so enemies can find it
	choose_theme()
	if batch_test_count > 0:
		run_batch_test(batch_test_count)

	var start_seed := map_seed
	if start_seed == 0:
		start_seed = randi_range(1, 999999)
	if not generate(start_seed):
		push_error("Coliseum: generation failed; check the exported layout settings")


## Picks the tile theme for this game. It uses Godot's normal random numbers
## (not the map seed), so the same seed always gives the same layout, just
## maybe with a different look.
func choose_theme() -> void:
	var theme_count := ground.tile_set.get_source_count()
	var index := tile_theme
	if index < 0 or index >= theme_count:
		index = randi_range(0, theme_count - 1)
	# The source's ID in the TileSet (normally the same as its position)
	theme_source = ground.tile_set.get_source_id(index)
	if index < THEME_NAMES.size():
		print("Coliseum theme: ", THEME_NAMES[index])
	Audio.play_music(index)  # each theme has its own music


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F3 and OS.is_debug_build():
			show_debug = not show_debug
			queue_redraw()


# ---------------------------------------------------------------------------
# Main function
# ---------------------------------------------------------------------------

## Builds, validates and paints a coliseum. Returns true if it is valid.
func generate(new_seed: int, verbose: bool = true) -> bool:
	current_seed = new_seed
	last_attempts = 0
	last_used_fallback = false
	if not validate_settings():
		if verbose:
			print_report(false)
		return false

	rng.seed = new_seed

	var ok := false
	while last_attempts < max_attempts and not ok:
		last_attempts += 1
		build_layout()
		ok = validate()

	# Last resort: remove whatever is broken
	if not ok:
		last_used_fallback = true
		build_fallback_layout()
		ok = validate()
	if not ok:
		if verbose:
			print_report(false)
		return false

	clear_navigation()  # new map: the enemies need a new graph
	choose_spawner_cells()
	paint_tiles()
	create_spawners()
	create_traps()
	relocate_time_left = relocate_interval
	clear_power_ups()
	place_player()
	queue_redraw()

	if verbose:
		print_report(ok)
	return ok


func validate_settings() -> bool:
	var problems: Array[String] = []
	var min_width := 2 * max_platform_length + 8 if symmetric else max_platform_length + 4
	var min_height := maxi(8, max_jump_height + player_height_tiles + 4)
	if width < min_width:
		problems.append("width must be at least %d for the configured platform size" % min_width)
	if height < min_height:
		problems.append("height must be at least %d for the configured jump and player height" % min_height)
	if max_jump_height < 1 or max_jump_distance < 1:
		problems.append("jump height and distance must be at least 1 tile")
	if player_height_tiles < 1:
		problems.append("player_height_tiles must be at least 1")
	if platform_tiers < 0 or min_platforms_per_tier < 0 or max_platforms_per_tier < min_platforms_per_tier:
		problems.append("platform tier counts must be non-negative and max must be at least min")
	if min_platform_length < 1 or max_platform_length < min_platform_length:
		problems.append("platform lengths must be positive and max must be at least min")
	if pillar_count < 0 or ground_spawner_count < 0 or air_spawner_count < 0:
		problems.append("pillar and spawner counts must be non-negative")
	if ground_spawner_count > 0 and ground_spawner_scene == null:
		problems.append("ground_spawner_scene is required when ground_spawner_count is positive")
	if air_spawner_count > 0 and air_spawner_scene == null:
		problems.append("air_spawner_scene is required when air_spawner_count is positive")
	if spawner_min_distance_to_player < 0:
		problems.append("spawner_min_distance_to_player must be non-negative")
	if relocate_interval <= 0.0 or power_up_interval <= 0.0:
		problems.append("relocate_interval and power_up_interval must be greater than zero")
	if spawners_to_move < 0 or max_power_ups < 0 or trap_count < 0:
		problems.append("spawners_to_move, max_power_ups and trap_count must be non-negative")
	if player_feet_offset < 0.0:
		problems.append("player_feet_offset must be non-negative")
	if max_attempts < 1:
		problems.append("max_attempts must be at least 1")
	if not problems.is_empty():
		errors = problems
		return false
	return true


func build_fallback_layout() -> void:
	grid = []
	for y in height:
		var row: Array[int] = []
		for x in width:
			row.append(EMPTY)
		grid.append(row)
	fill_borders()
	reachable = find_reachable_cells()


func print_report(ok: bool) -> void:
	var text := "Coliseum seed %d: " % current_seed
	if ok:
		text += "validation OK"
	else:
		text += "validation FAILED"
	text += " (attempts: %d" % last_attempts
	if last_used_fallback:
		text += ", repaired"
	text += ")"
	print(text)
	for i in mini(errors.size(), 10):
		print("    ", errors[i])


# ---------------------------------------------------------------------------
# Building the layout
# ---------------------------------------------------------------------------

func build_layout() -> void:
	grid = []
	for y in height:
		var row := []
		for x in width:
			row.append(EMPTY)
		grid.append(row)

	fill_borders()
	place_pillars()
	place_platforms()


## Walls, ceiling and a floor 2 tiles thick. They are always there.
func fill_borders() -> void:
	for x in width:
		grid[0][x] = SOLID
		grid[height - 2][x] = SOLID
		grid[height - 1][x] = SOLID
	for y in height:
		grid[y][0] = SOLID
		grid[y][width - 1] = SOLID


## Small blocks on the floor to make the ground less flat.
func place_pillars() -> void:
	var floor_y := height - 2
	var center := get_spawn_cell().x
	var placed := 0
	var tries := 0

	while placed < pillar_count and tries < 50:
		tries += 1
		var pillar_width := rng.randi_range(1, 2)
		var pillar_height := rng.randi_range(1, mini(2, max_jump_height))
		var last_x := width - 4 - pillar_width
		if symmetric:
			last_x = center - 4 - pillar_width
		var x := rng.randi_range(3, last_x)
		var x_end := x + pillar_width - 1
		var top := floor_y - pillar_height

		# Keep the spawn zone free
		if x_end >= center - 3 and x <= center + 3:
			continue
		# Leave space around it and room to stand on top
		if not is_area_empty(x - 1, top - player_height_tiles, x_end + 1, floor_y - 1):
			continue

		fill_area(x, top, x_end, floor_y - 1, SOLID)
		if symmetric:
			fill_area(mirror_x(x_end), top, mirror_x(x), floor_y - 1, SOLID)
		placed += 1


## Floating platforms in tiers. Each tier is one jump above the previous one,
## and every platform is placed close to a platform of the tier below.
func place_platforms() -> void:
	var floor_y := height - 2
	var previous_tier: Array = []  # Vector2i(start_x, length) of the tier below

	for tier in range(1, platform_tiers + 1):
		var y := floor_y - tier * max_jump_height
		if y - player_height_tiles < 1:
			break  # no room left under the ceiling

		var current_tier: Array = []
		var amount := rng.randi_range(min_platforms_per_tier, max_platforms_per_tier)
		var tries := 0
		while current_tier.size() < amount and tries < 30:
			tries += 1
			var length := rng.randi_range(min_platform_length, max_platform_length)
			var last_x := width - 2 - length
			if symmetric:
				last_x = get_spawn_cell().x - 2 - length

			var x := 0
			if tier == 1:
				x = rng.randi_range(2, last_x)  # the floor is below, anywhere is fine
			else:
				var parent: Vector2i = previous_tier[rng.randi_range(0, previous_tier.size() - 1)]
				var min_x := parent.x - length - max_jump_distance + 2
				var max_x := parent.x + parent.y + max_jump_distance - 2
				x = rng.randi_range(min_x, max_x)
			x = clampi(x, 2, last_x)

			if try_place_platform(x, y, length):
				current_tier.append(Vector2i(x, length))

		if current_tier.is_empty():
			break  # nothing to jump from for the next tier
		previous_tier = current_tier


func try_place_platform(x: int, y: int, length: int) -> bool:
	var x_end := x + length - 1
	# Free space around the platform: above to stand on it, below to stand under it
	if not is_area_empty(x - 1, y - player_height_tiles, x_end + 1, y + player_height_tiles):
		return false

	fill_area(x, y, x_end, y, PLATFORM)
	if symmetric:
		fill_area(mirror_x(x_end), y, mirror_x(x), y, PLATFORM)
	return true


# ---------------------------------------------------------------------------
# Validation
# ---------------------------------------------------------------------------

func validate() -> bool:
	errors = []
	problem_cells = []

	# 1. The limits must be closed
	for x in width:
		if grid[0][x] != SOLID or grid[height - 1][x] != SOLID:
			errors.append("Hole in ceiling/floor at column %d" % x)
	for y in height:
		if grid[y][0] != SOLID or grid[y][width - 1] != SOLID:
			errors.append("Hole in the walls at row %d" % y)

	# 2. Every cell the player can reach from the spawn
	reachable = find_reachable_cells()

	# 3. Every surface (floor, pillar top, platform) must be free and reachable
	for y in range(1, height):
		for x in range(1, width - 1):
			if grid[y][x] == EMPTY or grid[y - 1][x] != EMPTY:
				continue  # not a surface
			var stand := Vector2i(x, y - 1)
			if not is_standable(stand.x, stand.y):
				errors.append("Obstructed surface at %s" % stand)
				problem_cells.append(stand)
			elif not reachable.has(stand):
				errors.append("Unreachable surface at %s" % stand)
				problem_cells.append(stand)

	return errors.is_empty()


## Breadth-first search over the cells where the player can stand.
func find_reachable_cells() -> Dictionary:
	var visited := {}
	var start := get_spawn_cell()
	if not is_standable(start.x, start.y):
		errors.append("Spawn cell %s is blocked" % start)
		return visited

	var queue: Array = [start]
	visited[start] = true
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for next in get_moves(cell):
			if not visited.has(next):
				visited[next] = true
				queue.append(next)
	return visited


## All the cells the player can get to from "cell" in one move.
func get_moves(cell: Vector2i) -> Array:
	var moves: Array = []

	# Walk left/right, or walk off a ledge and fall
	for dir in [-1, 1]:
		var x: int = cell.x + dir
		if is_standable(x, cell.y):
			moves.append(Vector2i(x, cell.y))
		elif body_fits(x, cell.y):
			var landing := fall_from(x, cell.y)
			if landing.x != -1:
				moves.append(landing)

	# Jump to any standable cell in range with a clear path
	for dy in range(-max_jump_height, max_jump_height + 1):
		for dx in range(-max_jump_distance, max_jump_distance + 1):
			if dx == 0 and dy == 0:
				continue
			var target := Vector2i(cell.x + dx, cell.y + dy)
			if not moves.has(target) and is_standable(target.x, target.y) and jump_path_clear(cell, target):
				moves.append(target)

	return moves


## Jumps longer than max_jump_distance, for enemy navigation only (the map
## validation keeps the safe limit). Enemies jump like the player, and a
## jump crosses a 4-tile gap (5 cells, up to 2 tiles higher): without these,
## enemies walked down and around instead of jumping it.
## (Worked out from enemy_base.gd's jump(): max jump speed 640, air speed
## 360, gravity 980; tested in game. 6 cells sometimes fell short.)
## The arc goes higher than a short jump, so it needs one more tile of
## headroom along the way.
func get_long_jumps(cell: Vector2i, known: Array) -> Array:
	var jumps: Array = []
	for dx in [-5, 5]:
		for dy in range(-2, max_jump_height + 1):
			var target := Vector2i(cell.x + dx, cell.y + dy)
			if known.has(target) or not is_standable(target.x, target.y):
				continue
			if jump_path_clear(cell, target) and long_jump_headroom(cell, target):
				jumps.append(target)
	return jumps


## The tile above the body is free all along the sideways part of the jump.
func long_jump_headroom(from: Vector2i, to: Vector2i) -> bool:
	var row := mini(from.y, to.y) - player_height_tiles
	var step := 1 if to.x > from.x else -1
	var x := from.x
	while x != to.x:
		x += step
		if not is_inside(x, row) or grid[row][x] == SOLID:
			return false
	return true


## Drops straight down from (x, y). Returns the landing cell or (-1, -1).
func fall_from(x: int, y: int) -> Vector2i:
	var feet := y
	while feet + 1 < height and grid[feet + 1][x] == EMPTY:
		feet += 1
	if is_standable(x, feet):
		return Vector2i(x, feet)
	return Vector2i(-1, -1)


## Simplified jump: go up, move sideways at the top, come down on the target.
## Platforms are one-way, so only SOLID cells block the way.
func jump_path_clear(from: Vector2i, to: Vector2i) -> bool:
	var top := mini(from.y, to.y)

	# 1. Up from the start
	for y in range(top, from.y + 1):
		if not body_passable(from.x, y):
			return false

	# 2. Sideways at the top of the jump
	var step := 1
	if to.x < from.x:
		step = -1
	var x := from.x
	while x != to.x:
		x += step
		if not body_passable(x, top):
			return false

	# 3. Down to the target, without landing on something else first
	for y in range(top, to.y):
		if grid[y + 1][to.x] != EMPTY:
			return false

	return true


# ---------------------------------------------------------------------------
# Repair (only used when every attempt failed)
# ---------------------------------------------------------------------------

func repair_layout() -> void:
	for i in 10:
		if validate():
			return
		for cell in problem_cells:
			if not is_standable(cell.x, cell.y):
				# Obstructed: clear the space the player needs
				for h in player_height_tiles:
					clear_cell(cell.x, cell.y - h)
			else:
				# Unreachable: remove the surface the player can't get to
				clear_cell(cell.x, cell.y + 1)


func clear_cell(x: int, y: int) -> void:
	if is_inside(x, y) and not is_border(x, y):
		grid[y][x] = EMPTY


# ---------------------------------------------------------------------------
# Painting the TileMapLayers
# ---------------------------------------------------------------------------

func paint_tiles() -> void:
	ground.clear()
	background.clear()
	# Move both layers so the floor centre ends up at (0, 0)
	ground.position = get_grid_offset()
	background.position = get_grid_offset()

	for y in height:
		for x in width:
			var cell := Vector2i(x, y)
			if grid[y][x] == SOLID:
				ground.set_cell(cell, theme_source, get_solid_tile(x, y))
			elif grid[y][x] == PLATFORM:
				ground.set_cell(cell, theme_source, PLATFORM_TILE)

			if not is_border(x, y):
				refresh_background_cell(cell)


## Paints the background tile of one cell: a spawner tile if a spawner is
## there, otherwise a plain (or lit) panel. Used again when spawners move.
func refresh_background_cell(cell: Vector2i) -> void:
	var bg_tile := BACKGROUND_TILE
	if posmod(hash(Vector3i(cell.x, cell.y, current_seed)), 11) == 0:
		bg_tile = BACKGROUND_LIGHT_TILE
	if ground_spawner_cells.has(cell):
		bg_tile = GROUND_SPAWNER_TILE
	elif air_spawner_cells.has(cell):
		bg_tile = AIR_SPAWNER_TILE
	background.set_cell(cell, theme_source, bg_tile)


func get_solid_tile(x: int, y: int) -> Vector2i:
	if y >= height - 2 and x > 0 and x < width - 1:
		return FLOOR_TILE
	if is_border(x, y):
		return WALL_TILE
	return PILLAR_TILE


# ---------------------------------------------------------------------------
# Spawners
# ---------------------------------------------------------------------------

## Picks the cells for the spawners (after validation, so we know which
## cells the player can reach). Uses the seeded rng: same seed, same spawners.
func choose_spawner_cells() -> void:
	ground_spawner_cells = []
	air_spawner_cells = []
	var player_x := get_spawn_cell().x  # the player starts here

	for i in ground_spawner_count:
		var cell := pick_ground_spawner_cell(player_x, Vector2i(-100, -100))
		if cell.x != -1:
			ground_spawner_cells.append(cell)
	for i in air_spawner_count:
		var cell := pick_air_spawner_cell(player_x, Vector2i(-100, -100))
		if cell.x != -1:
			air_spawner_cells.append(cell)


## A random reachable floor/platform spot for a ground spawner, far from the
## player's column, from other spawners and from "avoid_cell".
## Returns (-1, -1) if none was found.
func pick_ground_spawner_cell(player_x: int, avoid_cell: Vector2i) -> Vector2i:
	var candidates: Array = []
	for cell in reachable:
		if absi(cell.x - player_x) >= spawner_min_distance_to_player:
			candidates.append(cell)
	if candidates.is_empty():
		return Vector2i(-1, -1)

	for tries in 100:
		var cell: Vector2i = candidates[rng.randi_range(0, candidates.size() - 1)]
		if is_far_from_spawners(cell) and not is_near(cell, avoid_cell):
			return cell
	return Vector2i(-1, -1)


## A random spot in open air (3x3 empty area) in the upper part of the
## arena for an air spawner. Same rules as pick_ground_spawner_cell().
func pick_air_spawner_cell(player_x: int, avoid_cell: Vector2i) -> Vector2i:
	for tries in 100:
		var cell := Vector2i(rng.randi_range(2, width - 3), rng.randi_range(2, int(height / 2.0)))
		if absi(cell.x - player_x) < spawner_min_distance_to_player:
			continue
		if not is_area_empty(cell.x - 1, cell.y - 1, cell.x + 1, cell.y + 1):
			continue
		if is_far_from_spawners(cell) and not is_near(cell, avoid_cell):
			return cell
	return Vector2i(-1, -1)


## True if no other spawner is within 4 tiles of this cell.
func is_far_from_spawners(cell: Vector2i) -> bool:
	for other in ground_spawner_cells + air_spawner_cells:
		if is_near(cell, other):
			return false
	return true


## True if two cells are less than 4 tiles apart (in both directions).
func is_near(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) < 4 and absi(a.y - b.y) < 4


## Deletes the old spawners (and their enemies) and creates the new ones.
func create_spawners() -> void:
	for old in spawners.get_children():
		old.queue_free()

	for cell in ground_spawner_cells:
		add_spawner(ground_spawner_scene, cell, true)
	for cell in air_spawner_cells:
		add_spawner(air_spawner_scene, cell, false)


func create_traps() -> void:
	for old in traps.get_children():
		old.queue_free()
	if trap_scene == null or trap_count <= 0:
		return
	var used: Array[Vector2i] = []
	var spawn := get_spawn_cell()
	for _index in trap_count:
		var candidates: Array = []
		for cell in reachable:
			if ground_spawner_cells.has(cell) or air_spawner_cells.has(cell):
				continue
			if absi(cell.x - spawn.x) < 5 or not is_far_from_spawners(cell):
				continue
			var too_close := false
			for other in used:
				if absi(cell.x - other.x) < 5 and absi(cell.y - other.y) < 3:
					too_close = true
					break
			if not too_close:
				candidates.append(cell)
		if candidates.is_empty():
			return
		var cell: Vector2i = candidates[rng.randi_range(0, candidates.size() - 1)]
		used.append(cell)
		var trap := trap_scene.instantiate() as Node2D
		traps.add_child(trap)
		trap.global_position = cell_to_world(cell) - Vector2(0, 10)


func add_spawner(scene: PackedScene, cell: Vector2i, on_floor: bool) -> Node2D:
	if scene == null:
		return null
	var spawner := scene.instantiate() as Node2D
	# Ground enemies have their feet at their origin: put them on the floor
	# surface (bottom of the cell). Flying enemies go in the centre of the cell.
	var local := Vector2(cell.x * TILE_SIZE + TILE_SIZE / 2.0, cell.y * TILE_SIZE + TILE_SIZE / 2.0)
	if on_floor:
		local.y += TILE_SIZE / 2.0
	spawner.position = get_grid_offset() + local
	spawner.set("cell", cell)  # so we know which tile to clear when it moves
	spawners.add_child(spawner)
	return spawner


# ---------------------------------------------------------------------------
# Moving spawners during the game
# ---------------------------------------------------------------------------

## Every "relocate_interval" seconds, a few spawners move to a new place.
## Also, every "power_up_interval" seconds a power-up appears.
func _process(delta: float) -> void:
	relocate_time_left -= delta
	if relocate_time_left <= 0:
		relocate_time_left = relocate_interval
		relocate_spawners()

	power_up_time_left -= delta
	if power_up_time_left <= 0:
		power_up_time_left = get_power_up_interval()
		spawn_power_up()


# ---------------------------------------------------------------------------
# Power-ups
# ---------------------------------------------------------------------------

## Puts a random power-up on a random floor or platform spot the player can
## reach (not on a spawner, not where another power-up already is).
func spawn_power_up() -> void:
	var run := get_tree().get_first_node_in_group("run")
	var max_count := max_power_ups if run == null else int(run.call("get_max_power_ups"))
	if power_up_scene == null or power_ups.get_child_count() >= max_count:
		return

	# Spots already taken by other power-ups
	var taken: Array = []
	for other in power_ups.get_children():
		# They float 36 px above the cell bottom: +30 lands back inside the same cell
		taken.append(world_to_cell(other.global_position + Vector2(0, 30)))

	var candidates: Array = []
	for cell in reachable:
		if ground_spawner_cells.has(cell) or taken.has(cell):
			continue
		candidates.append(cell)
	if candidates.is_empty():
		return

	var cell: Vector2i = candidates[rng.randi_range(0, candidates.size() - 1)]
	var kinds := ["shield", "first_aid", "piercing", "blood_hunt", "explosive", "slow_motion"]
	var power_up := power_up_scene.instantiate() as Node2D
	if run != null:
		power_up.set("kind", run.call("pick_power_up_kind"))  # depends on the phase
	else:
		power_up.set("kind", kinds[rng.randi_range(0, kinds.size() - 1)])
	power_ups.add_child(power_up)
	# Floating a bit above the floor of that cell
	power_up.global_position = cell_to_world(cell) - Vector2(0, 36)


## Puts a power-up of "kind" on the reachable floor/platform spot closest to
## "where" (e.g. where a boss died in the air), even if the map already has
## max_power_ups.
func drop_power_up(kind: String, where: Vector2) -> void:
	if power_up_scene == null or reachable.is_empty():
		return
	var best_cell: Vector2i = reachable.keys()[0]
	var best_distance := INF
	for cell in reachable:
		var distance := cell_to_world(cell).distance_squared_to(where)
		if distance < best_distance:
			best_distance = distance
			best_cell = cell
	var power_up := power_up_scene.instantiate() as Node2D
	power_up.set("kind", kind)
	power_ups.add_child(power_up)
	power_up.global_position = cell_to_world(best_cell) - Vector2(0, 36)


## Removes every power-up (for a new map).
func clear_power_ups() -> void:
	for power_up in power_ups.get_children():
		power_up.queue_free()
	power_up_time_left = get_power_up_interval()


## Seconds between power-ups: the RunManager decides (more often in later
## phases and endless mode), or "power_up_interval" without one.
func get_power_up_interval() -> float:
	if not is_inside_tree():
		return power_up_interval
	var run := get_tree().get_first_node_in_group("run")
	if run == null:
		return power_up_interval
	return run.call("get_power_up_interval")


## Retires "spawners_to_move" random spawners and creates new ones of the
## same type (ground or air) somewhere else, away from the player.
func relocate_spawners() -> void:
	var movable := get_working_spawners()
	var player_x := get_player_cell_x()

	for i in mini(spawners_to_move, movable.size()):
		var old: Node2D = movable.pop_at(rng.randi_range(0, movable.size() - 1))
		var old_cell: Vector2i = old.get("cell")
		var is_air := air_spawner_cells.has(old_cell)

		# Remove the old one: forget its cell, repaint its tile, retire it
		ground_spawner_cells.erase(old_cell)
		air_spawner_cells.erase(old_cell)
		refresh_background_cell(old_cell)
		old.call("retire")

		# Create the new one somewhere else
		var new_cell := Vector2i(-1, -1)
		if is_air:
			new_cell = pick_air_spawner_cell(player_x, old_cell)
		else:
			new_cell = pick_ground_spawner_cell(player_x, old_cell)
		if new_cell.x == -1:
			continue  # no good spot this time: one spawner less until next time

		var new_spawner: Node2D = null
		if is_air:
			air_spawner_cells.append(new_cell)
			new_spawner = add_spawner(air_spawner_scene, new_cell, false)
		else:
			ground_spawner_cells.append(new_cell)
			new_spawner = add_spawner(ground_spawner_scene, new_cell, true)
		refresh_background_cell(new_cell)
		if new_spawner != null:
			new_spawner.call("show_effect")  # it appears with a flash


## Spawners that are still summoning (not the retiring ones).
## Only real spawners count: the "Spawners" node also holds their summon
## effects for a moment, and those must be skipped.
func get_working_spawners() -> Array:
	var result: Array = []
	for child in spawners.get_children():
		if child.has_method("retire") and not child.get("retiring"):
			result.append(child)
	return result


## Column where the player is now (or the starting column if there is none).
func get_player_cell_x() -> int:
	if player == null:
		return get_spawn_cell().x
	return world_to_cell(player.global_position).x


# ---------------------------------------------------------------------------
# Player
# ---------------------------------------------------------------------------

func get_spawn_cell() -> Vector2i:
	return Vector2i(int(width / 2.0), height - 3)


## Where the top-left corner of the grid goes, so that the Coliseum's origin
## (0, 0) is the centre of the floor surface.
func get_grid_offset() -> Vector2:
	return Vector2(-width * TILE_SIZE / 2.0, -(height - 2) * TILE_SIZE)


## Global position for the player: centre of the floor (the Coliseum's origin),
## raised so the feet touch the floor. The spawn zone is always kept clear.
func get_spawn_position() -> Vector2:
	return to_global(Vector2(0, -player_feet_offset))


func place_player() -> void:
	if player == null:
		# Not assigned in the Inspector: look for a sibling called "Player"
		player = get_parent().get_node_or_null("Player") as Node2D
	if player == null:
		push_warning("Coliseum: no player assigned, it won't be moved to the spawn")
		return

	player.global_position = get_spawn_position()
	if player is CharacterBody2D:
		player.velocity = Vector2.ZERO  # don't keep falling speed after regenerating
	if player.has_method("clear_rewind_history"):
		player.call("clear_rewind_history")  # the shadow must not stay in the old map

	var offset := 0
	for other in get_tree().get_nodes_in_group("player"):
		if other == player:
			continue
		offset += 1
		other.global_position = get_spawn_position() + Vector2(90.0 * offset, 0)
		if other is CharacterBody2D:
			other.velocity = Vector2.ZERO
		if other.has_method("clear_rewind_history"):
			other.call("clear_rewind_history")

	var camera := get_tree().get_first_node_in_group("coop_camera") as Camera2D
	if camera == null:
		camera = player.get_node_or_null("Camera2D") as Camera2D
	if camera != null:
		var top_left := to_global(get_grid_offset())
		camera.limit_left = int(top_left.x)
		camera.limit_top = int(top_left.y)
		camera.limit_right = int(top_left.x) + width * TILE_SIZE
		camera.limit_bottom = int(top_left.y) + height * TILE_SIZE


# ---------------------------------------------------------------------------
# Batch test
# ---------------------------------------------------------------------------

func run_batch_test(count: int) -> void:
	print("=== Coliseum batch test: seeds 1 to %d ===" % count)
	var passed := 0
	var repaired := 0
	for s in range(1, count + 1):
		var ok := generate(s, false)
		var text := "  seed %d: " % s
		if ok:
			passed += 1
			text += "OK"
		else:
			text += "FAIL"
		text += " (attempts: %d" % last_attempts
		if last_used_fallback:
			repaired += 1
			text += ", repaired"
		text += ")"
		if not ok:
			text += " -> " + str(errors[0])
		print(text)
	print("=== %d / %d valid, %d needed repair ===" % [passed, count, repaired])


# ---------------------------------------------------------------------------
# Grid helpers
# ---------------------------------------------------------------------------

func is_inside(x: int, y: int) -> bool:
	return x >= 0 and x < width and y >= 0 and y < height


func is_border(x: int, y: int) -> bool:
	return x == 0 or x == width - 1 or y == 0 or y >= height - 2


func is_empty(x: int, y: int) -> bool:
	return is_inside(x, y) and grid[y][x] == EMPTY


## The player's body (player_height_tiles tall, feet at y) fits in empty cells.
func body_fits(x: int, feet_y: int) -> bool:
	for i in player_height_tiles:
		if not is_empty(x, feet_y - i):
			return false
	return true


## Like body_fits, but one-way platforms can be passed through.
func body_passable(x: int, feet_y: int) -> bool:
	for i in player_height_tiles:
		var y := feet_y - i
		if not is_inside(x, y) or grid[y][x] == SOLID:
			return false
	return true


## The player can stand here: the body fits and there is ground below.
func is_standable(x: int, y: int) -> bool:
	if not body_fits(x, y) or not is_inside(x, y + 1):
		return false
	var below: int = grid[y + 1][x]
	return below == SOLID or below == PLATFORM


func is_area_empty(x1: int, y1: int, x2: int, y2: int) -> bool:
	for y in range(y1, y2 + 1):
		for x in range(x1, x2 + 1):
			if not is_empty(x, y):
				return false
	return true


func fill_area(x1: int, y1: int, x2: int, y2: int, value: int) -> void:
	for y in range(y1, y2 + 1):
		for x in range(x1, x2 + 1):
			grid[y][x] = value


func mirror_x(x: int) -> int:
	return width - 1 - x


# ---------------------------------------------------------------------------
# Navigation helpers for enemies
# They use the same grid and jump rules as the validation, so enemies only
# try jumps the validator also considers possible.
# ---------------------------------------------------------------------------

## Grid cell that contains a world position.
func world_to_cell(world_position: Vector2) -> Vector2i:
	var local := to_local(world_position) - get_grid_offset()
	return Vector2i(floori(local.x / TILE_SIZE), floori(local.y / TILE_SIZE))


## Cell where someone with their feet at "feet_position" is standing.
## Bodies are almost 1 tile wide, so the centre can be over a hole while the
## body still rests on the edge of a platform. In that case this returns the
## platform cell next to it (on the side the body is closer to).
func get_standing_cell(feet_position: Vector2) -> Vector2i:
	var cell := world_to_cell(feet_position - Vector2(0, 8))
	if is_standable(cell.x, cell.y):
		return cell

	# Where inside the cell is the centre? 0 = left side, 1 = right side
	var local_x := to_local(feet_position).x - get_grid_offset().x
	var inside := local_x / TILE_SIZE - cell.x
	var closer_side := -1
	if inside >= 0.5:
		closer_side = 1

	if is_standable(cell.x + closer_side, cell.y):
		return Vector2i(cell.x + closer_side, cell.y)
	if is_standable(cell.x - closer_side, cell.y):
		return Vector2i(cell.x - closer_side, cell.y)
	return cell


## The stretch of floor/platform someone standing on "cell" can walk along
## without falling or hitting a wall: Vector2i(first column, last column).
## Used by enemies that dash, so they never dash off an edge.
func get_floor_run(cell: Vector2i) -> Vector2i:
	if not is_standable(cell.x, cell.y):
		return Vector2i(cell.x, cell.x)
	var left := cell.x
	while is_standable(left - 1, cell.y):
		left -= 1
	var right := cell.x
	while is_standable(right + 1, cell.y):
		right += 1
	return Vector2i(left, right)


## True if a world position is inside a solid block (wall, floor, pillar).
## One-way platforms don't count.
func is_solid_at(world_position: Vector2) -> bool:
	var cell := world_to_cell(world_position)
	return not is_inside(cell.x, cell.y) or grid[cell.y][cell.x] == SOLID


## True if a straight line between two world positions doesn't cross any
## solid block. Checks points along the line every 16 pixels.
## (One-way platforms don't block: projectiles fly through them.)
func has_line_of_sight(from: Vector2, to: Vector2) -> bool:
	# At least the middle point is checked (a line under 32 px had none)
	var steps := maxi(int(from.distance_to(to) / 16.0), 2)
	for i in range(1, steps):
		var point := from.lerp(to, float(i) / steps)
		if is_solid_at(point):
			return false
	return true


## True if a blast at "from" can reach a body at "body": no wall between
## them (checked to its middle and to its head, so a low step won't shield it).
func blast_reaches(from: Vector2, body: Vector2) -> bool:
	# A blast centred right on the floor: start it just above the floor
	for i in 4:
		if not is_solid_at(from):
			break
		from.y -= 12.0
	return has_line_of_sight(from, body) or has_line_of_sight(from, body + Vector2(0, -40))


## True if an attack from "from" can reach "target": no wall in between.
## Measures to the target's body (ground enemies have their origin at the
## feet) and to its origin, so a body half behind a wall can still be hit.
## True when there is no coliseum (testing in another scene).
static func reaches(any_node: Node, from: Vector2, target: Node2D) -> bool:
	var coliseum := any_node.get_tree().get_first_node_in_group("coliseum") as Coliseum
	if coliseum == null or not is_instance_valid(target):
		return true
	if target.has_method("get_body_centre"):
		var centre: Vector2 = target.call("get_body_centre")
		if coliseum.blast_reaches(from, centre):
			return true
	return coliseum.blast_reaches(from, target.global_position)


## The open space inside the coliseum (without walls, ceiling and floor),
## in world coordinates. Used to keep flying enemies inside.
func get_inner_rect() -> Rect2:
	var top_left := to_global(get_grid_offset() + Vector2(TILE_SIZE, TILE_SIZE))
	var size := Vector2((width - 2) * TILE_SIZE, (height - 3) * TILE_SIZE)
	return Rect2(top_left, size)


## World position of the bottom-centre of a cell (where feet go).
func cell_to_world(cell: Vector2i) -> Vector2:
	var local := Vector2(cell.x * TILE_SIZE + TILE_SIZE / 2.0, (cell.y + 1) * TILE_SIZE)
	return to_global(get_grid_offset() + local)


# ---------------------------------------------------------------------------
# Pathfinding for enemies
#
# 1. Navigation graph: every cell the player can stand on, and the cells it
#    can get to with ONE move (walk, fall or jump, from get_moves()). Built
#    once per map, the first time an enemy asks.
# 2. Cost field: for a goal cell (where the player stands), the estimated
#    movement cost from every cell to it. Dijkstra starts at the goal and
#    searches backwards. One search serves every enemy.
# 3. Each enemy takes the move that lowers its cost. Dead ends (like a
#    pillar top with no way up) are never "closer", so they are never chosen.
# ---------------------------------------------------------------------------

## Forgets the graph (called for every new map).
func clear_navigation() -> void:
	nav_moves = {}
	nav_incoming = {}
	nav_fields = {}


func build_navigation() -> void:
	for cell in reachable:
		var moves := get_moves(cell)
		moves.append_array(get_long_jumps(cell, moves))
		nav_moves[cell] = moves
		# Also remember the moves backwards (needed by the distance field)
		for target in moves:
			if not nav_incoming.has(target):
				nav_incoming[target] = []
			nav_incoming[target].append(cell)


## Estimated movement cost from each cell to "goal" (unreachable cells are
## not in the Dictionary). Results are remembered for each goal.
func get_distance_field(goal: Vector2i) -> Dictionary:
	if nav_moves.is_empty():
		build_navigation()
	if nav_fields.has(goal):
		return nav_fields[goal]

	var field: Dictionary = {goal: 0.0}
	var queue: Array[Dictionary] = []
	navigation_heap_push(queue, {"cell": goal, "cost": 0.0})
	while not queue.is_empty():
		var current: Dictionary = navigation_heap_pop(queue)
		var cell: Vector2i = current["cell"]
		var cost: float = current["cost"]
		if cost > float(field.get(cell, NAV_INFINITY)) + NAV_COST_EPSILON:
			continue
		for previous in nav_incoming.get(cell, []):
			var next_cost: float = cost + navigation_move_cost(previous, cell)
			if next_cost + NAV_COST_EPSILON < float(field.get(previous, NAV_INFINITY)):
				field[previous] = next_cost
				navigation_heap_push(queue, {"cell": previous, "cost": next_cost})

	if nav_fields.size() > 100:
		nav_fields.clear()  # don't keep too many old fields
	nav_fields[goal] = field
	return field


## The next cell on the lowest-cost path from "from" to "goal". Returns
## (-1, -1) if already there or no path exists.
func get_next_move(from: Vector2i, goal: Vector2i, prefer_jump: bool = false) -> Vector2i:
	var field := get_distance_field(goal)
	if from == goal or not field.has(from):
		return Vector2i(-1, -1)

	var best := Vector2i(-1, -1)
	var best_total_cost: float = NAV_INFINITY
	var best_edge_cost: float = NAV_INFINITY
	var best_gap := 999999
	for move in nav_moves.get(from, []):
		if not field.has(move):
			continue
		var edge_cost: float = navigation_move_cost(from, move)
		var total_cost: float = edge_cost + float(field[move])
		var gap := absi(move.x - goal.x)  # tie-break: closer to the goal sideways
		var improves_path := total_cost + NAV_COST_EPSILON < best_total_cost
		var same_path_cost := absf(total_cost - best_total_cost) <= NAV_COST_EPSILON
		var improves_edge := edge_cost + NAV_COST_EPSILON < best_edge_cost
		var same_edge_cost := absf(edge_cost - best_edge_cost) <= NAV_COST_EPSILON
		if improves_path or (same_path_cost and (improves_edge or (same_edge_cost and gap < best_gap))):
			best_total_cost = total_cost
			best_edge_cost = edge_cost
			best_gap = gap
			best = move
	if prefer_jump:
		var jump_choice := Vector2i(-1, -1)
		var jump_rise := -1
		for move in nav_moves.get(from, []):
			if not field.has(move) or not is_navigation_jump(from, move):
				continue
			var total_cost := navigation_move_cost(from, move) + float(field[move])
			if total_cost > best_total_cost + 0.75 or float(field[move]) >= float(field[from]):
				continue
			var rise: int = from.y - move.y
			if rise > jump_rise or (rise == jump_rise and total_cost < best_total_cost + 0.01):
				jump_choice = move
				jump_rise = rise
		if jump_choice.x != -1:
			return jump_choice
	return best


func is_navigation_jump(from: Vector2i, to: Vector2i) -> bool:
	var horizontal_tiles := absi(to.x - from.x)
	return not (to.y == from.y and horizontal_tiles == 1) \
		and not (to.y > from.y and horizontal_tiles == 1 and fall_from(to.x, from.y) == to)


func navigation_move_cost(from: Vector2i, to: Vector2i) -> float:
	var horizontal_tiles := absi(to.x - from.x)
	if to.y == from.y and horizontal_tiles == 1:
		return NAV_WALK_COST
	if to.y > from.y and horizontal_tiles == 1 and fall_from(to.x, from.y) == to:
		return NAV_FALL_BASE_COST + float(to.y - from.y) * NAV_FALL_TILE_COST
	var horizontal_extra := maxf(float(horizontal_tiles - 1), 0.0)
	var rise_tiles := maxf(float(from.y - to.y), 0.0)
	var drop_tiles := maxf(float(to.y - from.y), 0.0)
	return NAV_JUMP_BASE_COST + horizontal_extra * NAV_JUMP_TILE_COST + rise_tiles * NAV_JUMP_RISE_COST + drop_tiles * NAV_JUMP_DROP_COST


func navigation_heap_push(heap: Array[Dictionary], item: Dictionary) -> void:
	heap.append(item)
	var index: int = heap.size() - 1
	while index > 0:
		var parent_index: int = floori(float(index - 1) / 2.0)
		if float(heap[parent_index]["cost"]) <= float(item["cost"]):
			break
		heap[index] = heap[parent_index]
		index = parent_index
	heap[index] = item


func navigation_heap_pop(heap: Array[Dictionary]) -> Dictionary:
	var first: Dictionary = heap[0]
	var last: Dictionary = heap.pop_back()
	if heap.is_empty():
		return first
	var index: int = 0
	var size: int = heap.size()
	while true:
		var left_index: int = index * 2 + 1
		if left_index >= size:
			break
		var right_index: int = left_index + 1
		var child_index: int = left_index
		if right_index < size and float(heap[right_index]["cost"]) < float(heap[left_index]["cost"]):
			child_index = right_index
		if float(heap[child_index]["cost"]) >= float(last["cost"]):
			break
		heap[index] = heap[child_index]
		index = child_index
	heap[index] = last
	return first


# ---------------------------------------------------------------------------
# Debug view: green = reachable spot, red = problem
# ---------------------------------------------------------------------------

func _draw() -> void:
	if not show_debug:
		return
	var offset := get_grid_offset()
	for cell in reachable:
		draw_rect(Rect2(offset.x + cell.x * TILE_SIZE + 24, offset.y + cell.y * TILE_SIZE + 24, 16, 16), Color(0, 1, 0, 0.5))
	for cell in problem_cells:
		draw_rect(Rect2(offset.x + cell.x * TILE_SIZE + 8, offset.y + cell.y * TILE_SIZE + 8, 48, 48), Color(1, 0, 0, 0.6))
