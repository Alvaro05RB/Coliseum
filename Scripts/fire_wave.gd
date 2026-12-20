extends Node2D
## Fire wave: a wall of flame that runs along the floor, left by INFERNO
## RIDER's wheelie slam (phase 2 boss, last phase). Jump over it.
##
## It moves "speed" pixels per second in "direction" (-1 or 1) and dies after
## "max_distance" or at a wall / the end of the floor. It hurts each player
## once, if his feet are low (on that floor) and inside it.

@export var speed: float = 520.0
@export var max_distance: float = 380.0
@export var damage: int = 100
@export var height: float = 56.0
@export var half_width: float = 20.0
## Outer and inner flame colours (OMEGA-X's Impossible shockwave is pink).
@export var outer_color: Color = Color(1.0, 0.35, 0.05, 0.85)
@export var inner_color: Color = Color(1.0, 0.9, 0.4, 0.9)

var direction: int = 1
var travelled: float = 0.0
var hit_players: Array = []
var time: float = 0.0
var coliseum: Coliseum = null


func _ready() -> void:
	z_index = 2
	coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum


func _physics_process(delta: float) -> void:
	time += delta
	var step := speed * delta
	position.x += direction * step
	travelled += step
	var fade := 1.0 - travelled / max_distance
	# Stop at walls, and where the floor ends
	if coliseum != null:
		var ahead := global_position + Vector2(direction * half_width, -20)
		var below := global_position + Vector2(0, 8)
		if coliseum.is_solid_at(ahead) or not coliseum.is_solid_at(below) and not is_on_platform(below):
			queue_free()
			return
	if fade <= 0:
		queue_free()
		return

	for target in Players.alive(get_tree()):
		if hit_players.has(target):
			continue
		var feet: Vector2 = target.call("get_feet_position")
		if absf(feet.x - global_position.x) <= half_width + 14.0 and feet.y > global_position.y - height * fade and feet.y < global_position.y + 12.0:
			hit_players.append(target)
			target.call("take_damage", damage)
	queue_redraw()


## One-way platforms aren't "solid" for the coliseum, but the wave runs on them.
func is_on_platform(point: Vector2) -> bool:
	var cell := coliseum.world_to_cell(point)
	return coliseum.is_inside(cell.x, cell.y) and coliseum.grid[cell.y][cell.x] == Coliseum.PLATFORM


func _draw() -> void:
	var fade := clampf(1.0 - travelled / max_distance, 0.0, 1.0)
	var h := height * (0.5 + 0.5 * fade) * (1.0 + 0.1 * sin(time * 30.0))
	var w := half_width
	draw_colored_polygon(PackedVector2Array([Vector2(-w, 0), Vector2(-w * 0.4, -h * 0.7), Vector2(0, -h), Vector2(w * 0.5, -h * 0.6), Vector2(w, 0)]), outer_color)
	draw_colored_polygon(PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(0, -h * 0.6), Vector2(w * 0.5, 0)]), inner_color)
