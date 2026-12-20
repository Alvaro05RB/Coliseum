extends Node2D
## Aegis shield: the green bubble an Aegis Drone (phase 2) puts on another
## enemy. It is a child of that enemy, called "AegisShield".
##
## It soaks up "hp" damage (Enemy.absorb_with_shield() asks it first), then
## breaks. It also disappears when its time runs out, when the drone that
## made it dies (the drone calls pop()), or when the enemy dies or goes back
## to its spawner's pool.

const COLOR := Color(0.35, 1.0, 0.55)

var hp: int = 60
var max_hp: int = 60
var radius: float = 62.0
## When it runs out (real time, so it can't survive in a spawner's pool).
var expire_msec: int = 0
var flash: float = 0.0
var time: float = 0.0
var popping: bool = false


## Called right after it is added to the enemy.
func setup(shield_hp: int, seconds: float, bubble_radius: float, centre: Vector2) -> void:
	hp = shield_hp
	max_hp = shield_hp
	radius = bubble_radius
	position = centre
	expire_msec = Time.get_ticks_msec() + int(seconds * 1000.0)
	var holder := get_parent()
	if holder is CanvasItem:
		(holder as CanvasItem).visibility_changed.connect(pop)  # back to the pool
	scale = Vector2(0.2, 0.2)
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.18)
	Audio.play("shield_block")


func is_active() -> bool:
	return not popping and hp > 0 and Time.get_ticks_msec() < expire_msec


## Takes as much of "amount" as it can. Returns the damage that gets through.
func absorb(amount: int) -> int:
	if not is_active():
		return amount
	var taken := mini(amount, hp)
	hp -= taken
	flash = 1.0
	Audio.play("shield_block")
	if hp <= 0:
		if Difficulty.is_impossible():
			burst()
		else:
			pop()
	return amount - taken


## IMPOSSIBLE: Reactive shield. Broken by damage, it flashes white for a
## moment (the warning), then bursts and hurts players close to it.
const BURST_RADIUS := 120.0
const BURST_DAMAGE := 80
const BURST_WARNING := 0.3

func burst() -> void:
	if popping:
		return
	popping = true
	var tween := create_tween()
	tween.tween_property(self, "modulate", Color(3.0, 3.0, 3.0, 1.0), BURST_WARNING)
	tween.tween_callback(hurt_players_nearby)
	tween.set_parallel(true)
	tween.tween_property(self, "scale", Vector2.ONE * BURST_RADIUS / radius, 0.15)
	tween.tween_property(self, "modulate:a", 0.0, 0.2)
	tween.chain().tween_callback(queue_free)


func hurt_players_nearby() -> void:
	Audio.play("enemy_death")
	for target in Players.alive(get_tree()):
		if global_position.distance_to(target.global_position) <= BURST_RADIUS + 30.0 \
				and Coliseum.reaches(self, global_position, target):
			target.call("take_damage", BURST_DAMAGE)


## Breaks with a small burst and deletes itself.
func pop() -> void:
	if popping:
		return
	popping = true
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "scale", Vector2(1.4, 1.4), 0.15)
	tween.tween_property(self, "modulate:a", 0.0, 0.15)
	tween.chain().tween_callback(queue_free)


func _process(delta: float) -> void:
	time += delta
	flash = maxf(flash - delta * 4.0, 0.0)
	var holder := get_parent()
	if not popping and (Time.get_ticks_msec() >= expire_msec or holder == null or holder.get("is_dead")):
		pop()
	queue_redraw()


func _draw() -> void:
	var strength := 0.35 + 0.65 * float(hp) / max_hp
	var wobble := 1.0 + sin(time * 6.0) * 0.03
	var fill := COLOR
	fill.a = 0.12 + flash * 0.25
	draw_circle(Vector2.ZERO, radius * wobble, fill)
	var ring := COLOR.lerp(Color.WHITE, flash)
	ring.a = 0.5 * strength + 0.3
	draw_arc(Vector2.ZERO, radius * wobble, 0, TAU, 40, ring, 3.0, true)
	# A few hexagon "plates" turning slowly
	for i in 6:
		var angle := time * 0.8 + i * TAU / 6.0
		var p := Vector2.from_angle(angle) * radius * 0.72 * wobble
		draw_arc(p, 9.0, 0, TAU, 6, Color(ring, ring.a * 0.6), 1.5)
