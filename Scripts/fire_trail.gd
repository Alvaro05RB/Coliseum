extends Node2D
## Fire trail: burning ground left behind INFERNO RIDER's bike (phase 2 boss,
## from its second phase on).
##
## One node per ride. The boss calls add_flame(where) as it rides; each flame
## burns for "burn_time" seconds. A player standing in the fire (feet close
## to a flame) takes "damage" every "tick" seconds. The node deletes itself
## when every flame is out.
## Positions are world positions (the node stays at the origin).

@export var burn_time: float = 3.0
@export var damage: int = 25
@export var tick: float = 0.5
## A player's feet this close (pixels) to a flame are burning.
@export var reach := Vector2(30, 34)

var flames: Array = []      # [position, time_left]
var next_tick: Dictionary = {}  # player -> seconds until he can be burnt again
var time: float = 0.0
var done_adding: bool = false


func _ready() -> void:
	z_index = 1
	top_level = true
	global_position = Vector2.ZERO


func add_flame(where: Vector2) -> void:
	flames.append([where, burn_time])


## The boss stopped riding: once the flames are out, this node goes away.
func finish() -> void:
	done_adding = true


func _physics_process(delta: float) -> void:
	time += delta
	for flame in flames:
		flame[1] -= delta
	flames = flames.filter(func(f: Array) -> bool: return f[1] > 0.0)
	if flames.is_empty() and done_adding:
		queue_free()
		return

	for target in Players.alive(get_tree()):
		var left: float = next_tick.get(target, 0.0) - delta
		next_tick[target] = left
		if left > 0:
			continue
		var feet: Vector2 = target.call("get_feet_position")
		for flame in flames:
			var offset: Vector2 = feet - flame[0]
			if absf(offset.x) <= reach.x and absf(offset.y) <= reach.y \
					and Coliseum.reaches(self, flame[0] + Vector2(0, -20), target):
				target.call("take_damage", damage)
				next_tick[target] = tick
				break
	queue_redraw()


func _draw() -> void:
	for flame in flames:
		var where: Vector2 = flame[0]
		var life: float = clampf(flame[1] / burn_time, 0.0, 1.0)
		var seed_x := where.x * 0.07
		var h := (22.0 + 10.0 * sin(time * 12.0 + seed_x)) * (0.4 + 0.6 * life)
		var w := 18.0
		var outer := Color(1.0, 0.35, 0.05, 0.75 * life + 0.1)
		var inner := Color(1.0, 0.85, 0.3, 0.8 * life)
		draw_colored_polygon(PackedVector2Array([where + Vector2(-w, 0), where + Vector2(0, -h), where + Vector2(w, 0)]), outer)
		draw_colored_polygon(PackedVector2Array([where + Vector2(-w * 0.5, 0), where + Vector2(0, -h * 0.55), where + Vector2(w * 0.5, 0)]), inner)
