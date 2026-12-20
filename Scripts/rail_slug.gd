extends Area2D
## Rail slug: the Rail Sniper's shot (phase 2).
##
## A heavy magenta slug that leaves the rifle slowly and keeps speeding up
## (so it is easy to see coming, hard to outrun late). It flies straight and
## breaks on solid blocks (unlike the Lizard's laser, which crosses the map).
##
## It can be answered:
##   - Melee: a sword swing next to it PARRIES it (the player calls parry()).
##     It turns cyan, flies back the other way at full speed and hurts
##     ENEMIES instead, for double damage.
##   - Ranged: a player bolt that touches it shoots it down.
## Everything is drawn in code (_draw), no textures.

const SLUG_COLOR := Color(1.0, 0.25, 0.85)
const PARRIED_COLOR := Color(0.35, 0.95, 1.0)

@export var start_speed: float = 230.0
@export var max_speed: float = 780.0
## Pixels per second gained every second.
@export var acceleration: float = 950.0
@export var lifetime: float = 4.0
## Damage to enemies is multiplied by this after a parry.
@export var parry_damage_multiplier: float = 2.0
@export var impact_scene: PackedScene = preload("res://Scenes/projectile_impact.tscn")

var direction := Vector2.RIGHT
var speed: float = 230.0
var damage: int = 90
var time_alive: float = 0.0
var parried: bool = false
var hit_targets: Array = []
var trail: Array = []  # recent positions, for the streak behind it
var coliseum: Coliseum = null


func _ready() -> void:
	add_to_group("projectiles")  # the RunManager clears enemy shots when a boss comes
	add_to_group("parryable")
	collision_layer = 0
	collision_mask = 2  # players
	monitorable = false
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 12.0
	shape.shape = circle
	add_child(shape)
	body_entered.connect(_on_body_entered)
	coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum
	z_index = 3


## Called by the sniper right after creating it.
func launch(new_direction: Vector2, new_damage: int) -> void:
	direction = new_direction.normalized()
	speed = start_speed
	damage = new_damage
	rotation = direction.angle()


func _physics_process(delta: float) -> void:
	time_alive += delta
	speed = minf(speed + acceleration * delta, max_speed)
	position += direction * speed * delta
	trail.push_front(global_position)
	if trail.size() > 8:
		trail.pop_back()

	if time_alive >= lifetime:
		queue_free()
	elif coliseum != null and coliseum.is_solid_at(global_position):
		explode()
	elif not parried:
		check_player_bolts()
	queue_redraw()


## A player's bolt touching it shoots it down (both break).
func check_player_bolts() -> void:
	for other in get_tree().get_nodes_in_group("projectiles"):
		if other == self or other.is_queued_for_deletion():
			continue
		var mask = other.get("collision_mask")
		if mask == null or not (mask & 4):
			continue  # only the players' bolts (they hit enemies)
		if other.global_position.distance_to(global_position) <= 30.0:
			other.call("explode")
			explode()
			return


## A player's sword hit it: back the other way, now hurting enemies.
func parry(by_player: Node2D) -> void:
	if parried:
		return
	parried = true
	remove_from_group("parryable")
	# Straight back the way it came: towards the sniper that fired it
	direction = -direction
	rotation = direction.angle()
	speed = max_speed
	damage = int(damage * parry_damage_multiplier)
	time_alive = 0.0
	hit_targets.clear()
	set_deferred("collision_mask", 4)  # enemies now
	var player_id = by_player.get("player_id")
	if player_id != null:
		Players.last_hitter = player_id
	Players.last_hit_melee = true
	Audio.play("shield_block")
	show_impact(global_position, PARRIED_COLOR)


func _on_body_entered(body: Node2D) -> void:
	if is_queued_for_deletion() or hit_targets.has(body):
		return
	if Players.duel_mode and body.is_in_group("player") and body.has_method("try_block_projectile") \
			and body.call("try_block_projectile", self, true):
		return
	if not body.has_method("take_damage") or body.get("is_dead"):
		return
	hit_targets.append(body)
	body.call("take_damage", damage)
	explode()


## Breaks with a small burst (also called by the RunManager when a boss comes).
func explode() -> void:
	if is_queued_for_deletion():
		return
	show_impact(global_position, PARRIED_COLOR if parried else SLUG_COLOR)
	queue_free()


func show_impact(where: Vector2, color: Color) -> void:
	if impact_scene == null:
		return
	var impact := impact_scene.instantiate() as Node2D
	get_tree().current_scene.add_child(impact)
	impact.global_position = where
	impact.modulate = color


func _draw() -> void:
	var color := PARRIED_COLOR if parried else SLUG_COLOR
	# Streak behind it (trail points are world positions)
	for i in range(trail.size() - 1, 0, -1):
		var a := to_local(trail[i])
		var b := to_local(trail[i - 1])
		var fade := 1.0 - float(i) / trail.size()
		draw_line(a, b, Color(color, 0.5 * fade), 14.0 * fade + 2.0)
	# Glow, body and hot core (the shape grows a bit with speed)
	var stretch := 1.0 + speed / max_speed
	draw_circle(Vector2.ZERO, 18.0, Color(color, 0.25))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(stretch, 1.0))
	draw_circle(Vector2.ZERO, 10.0, color)
	draw_circle(Vector2(2, 0), 5.0, Color(1, 1, 1, 0.95))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
