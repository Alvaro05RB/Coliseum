extends Node2D
## Warning shown where a boss is about to appear (see boss_unstuck.gd): a
## pulsing ring on the floor and a column of light, for "life" seconds.

var color := Color(1.0, 0.4, 0.9)
var life: float = 0.7
var width: float = 70.0
var time: float = 0.0


func _ready() -> void:
	z_index = 2


func _process(delta: float) -> void:
	time += delta
	if time >= life:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := time / life  # 0 -> 1
	var blink := 0.55 + 0.45 * sin(time * 30.0)
	var ring := color
	ring.a = blink
	# Ring on the floor, shrinking onto the spot
	var r := width * (1.6 - 0.6 * k)
	draw_arc(Vector2(0, -6), r, 0.0, TAU, 32, ring, 4.0)
	# Column of light, growing
	var col := color
	col.a = 0.25 * blink
	var h := 170.0 * k
	draw_rect(Rect2(-width * 0.45, -h, width * 0.9, h), col)
