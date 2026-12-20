class_name CoopCamera
extends Camera2D

@export var min_zoom: float = 0.6
@export var max_zoom: float = 1.0
@export var margin: Vector2 = Vector2(280.0, 200.0)
@export var clamp_margin: float = 70.0
@export var zoom_speed: float = 4.0

var coliseum: Coliseum = null
var shake_strength: float = 0.0
var shake_time_left: float = 0.0
var shake_duration: float = 0.0


func _ready() -> void:
	add_to_group("coop_camera")
	position_smoothing_enabled = true
	position_smoothing_speed = 9.0
	make_current()


## Shakes the view: "strength" pixels at first, fading out over "duration".
func shake(strength: float, duration: float) -> void:
	if strength >= shake_strength * (shake_time_left / maxf(shake_duration, 0.001)):
		shake_strength = strength
		shake_duration = duration
		shake_time_left = duration


func update_shake(delta: float) -> void:
	if shake_time_left <= 0.0:
		offset = Vector2.ZERO
		return
	shake_time_left -= delta
	var k := maxf(shake_time_left, 0.0) / shake_duration
	offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake_strength * k


func _physics_process(delta: float) -> void:
	update_shake(delta)
	if coliseum == null:
		coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum
	apply_limits()

	var targets := Players.alive(get_tree())
	if targets.is_empty():
		targets = Players.all(get_tree())
	if targets.is_empty():
		return

	var rect := Rect2(targets[0].global_position, Vector2.ZERO)
	for target in targets:
		rect = rect.expand(target.global_position)
	global_position = rect.get_center()

	var view := get_viewport_rect().size
	var needed := rect.size + margin * 2.0
	var wanted := clampf(minf(view.x / needed.x, view.y / needed.y), min_zoom, max_zoom)
	zoom = zoom.lerp(Vector2(wanted, wanted), minf(zoom_speed * delta, 1.0))

	if Players.count > 1:
		if Players.duel_mode:
			constrain_duel_players()
		keep_players_in_view()


func apply_limits() -> void:
	if coliseum == null:
		return
	var top_left := coliseum.to_global(coliseum.get_grid_offset())
	limit_left = int(top_left.x)
	limit_top = int(top_left.y)
	limit_right = int(top_left.x) + coliseum.width * Coliseum.TILE_SIZE
	limit_bottom = int(top_left.y) + coliseum.height * Coliseum.TILE_SIZE


func keep_players_in_view() -> void:
	var size := get_viewport_rect().size / zoom
	var centre := get_screen_center_position()
	var low := centre - size / 2.0 + Vector2(clamp_margin, clamp_margin)
	var high := centre + size / 2.0 - Vector2(clamp_margin, clamp_margin)
	for target in Players.alive(get_tree()):
		var clamped: Vector2 = target.global_position.clamp(low, high)
		if clamped == target.global_position:
			continue
		if target is CharacterBody2D and clamped.x != target.global_position.x:
			target.velocity.x = 0.0
		target.global_position = clamped


func constrain_duel_players() -> void:
	if coliseum == null:
		return
	var rect := coliseum.get_duel_rect()
	for target in Players.alive(get_tree()):
		var safe_x := clampf(target.global_position.x, rect.position.x + 28.0, rect.end.x - 28.0)
		if safe_x != target.global_position.x:
			target.global_position.x = safe_x
			if target is CharacterBody2D:
				target.velocity.x = 0.0
