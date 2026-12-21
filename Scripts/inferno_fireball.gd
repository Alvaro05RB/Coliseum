extends Area2D
## Inferno fireball: INFERNO RIDER's main shot (phase 2 boss).
##
## It flies slowly and GROWS while it flies (the 4 fireball frames of
## Phase2_Boss_Fireball.webp). Then it EXPLODES:
##   - when its fuse runs out ("fuse_time"), or
##   - when it touches a player or something solid.
## The blast is as big as the fireball got: from "min_blast_radius" (it
## exploded right away) to "max_blast_radius" (full fuse). So the longer it
## flies, the further the player has to be when it goes off.
## With "split" on (the boss's later phases) the blast also throws 3 small
## fire bolts at the nearest player.
##
## The RunManager may call explode() to clear it (no damage then).

const SHEET := preload("res://Sprites/Phase2_Boss_Fireball.webp")
const CELL := 128
## Where the flame's head is in each growth frame (pixels from the cell's left).
const HEAD_X := [87.0, 98.0, 108.0, 118.0]

@export var fuse_time: float = 1.6
@export var min_blast_radius: float = 90.0
@export var max_blast_radius: float = 170.0
@export var min_damage: int = 100
@export var max_damage: int = 145
@export var bolt_scene: PackedScene = preload("res://Scenes/plasma_bolt.tscn")
@export var bolt_damage: int = 45
@export var bolt_speed: float = 330.0

var direction := Vector2.RIGHT
var speed: float = 210.0
var split: bool = false
## Bolts thrown by the split (3; 5 for the boss's last phase on Impossible).
var split_count: int = 3
var time_alive: float = 0.0
var growth: float = 0.0  # 0 = just fired, 1 = full size
var exploding: bool = false
var blast_radius: float = 90.0
var coliseum: Coliseum = null
var sprite: Sprite2D = null
var atlas: AtlasTexture = null
var blast_frame: int = 0
var blast_time: float = 0.0


func _ready() -> void:
	add_to_group("projectiles")  # the RunManager clears enemy shots when a boss comes
	collision_layer = 0
	collision_mask = 2  # (only read by the RunManager: hits are checked by distance)
	monitoring = false
	monitorable = false
	z_index = 3
	coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum
	atlas = AtlasTexture.new()
	atlas.atlas = SHEET
	sprite = Sprite2D.new()
	sprite.texture = atlas
	add_child(sprite)
	set_frame(0, 0)


## Called by the boss right after creating it.
func launch(new_direction: Vector2, new_speed: float, can_split: bool) -> void:
	direction = new_direction.normalized()
	speed = new_speed
	split = can_split
	update_looks()


func _physics_process(delta: float) -> void:
	if exploding:
		update_blast(delta)
		return
	time_alive += delta
	growth = clampf(time_alive / fuse_time, 0.0, 1.0)
	position += direction * speed * delta
	update_looks()

	var touch_radius := lerpf(18.0, 42.0, growth)
	var touched := false
	for target in Players.alive(get_tree()):
		if target.global_position.distance_to(global_position) <= touch_radius + 20.0:
			touched = true
	var hit_wall := coliseum != null and coliseum.is_solid_at(global_position)
	if hit_wall:
		# Explode on the near side of the wall (not inside it), so the
		# blast can't reach players behind it
		for i in 4:
			position -= direction * 8.0
			if not coliseum.is_solid_at(global_position):
				break
	if touched or hit_wall or time_alive >= fuse_time:
		detonate()


func update_looks() -> void:
	var frame := mini(int(growth * 4.0), 3)
	set_frame(frame, 0)
	rotation = direction.angle()
	# The art is drawn with the flame's head on the right: put the head on
	# the node's position, so what you see is where it hurts
	sprite.offset = Vector2(CELL / 2.0 - HEAD_X[frame] + 14.0, 0)
	sprite.scale = Vector2.ONE * lerpf(0.75, 1.0, growth)
	sprite.flip_v = direction.x < 0  # keep the flames upright when flying left


func set_frame(column: int, row: int) -> void:
	atlas.region = Rect2(column * CELL, row * CELL, CELL, CELL)


## The real explosion: hurts players in the blast, then plays the burst.
func detonate() -> void:
	if exploding:
		return
	exploding = true
	blast_radius = lerpf(min_blast_radius, max_blast_radius, growth)
	var damage := int(lerpf(min_damage, max_damage, growth))
	for target in Players.alive(get_tree()):
		if target.global_position.distance_to(global_position) > blast_radius:
			continue
		if coliseum != null and not coliseum.blast_reaches(global_position, target.global_position):
			continue  # behind a wall
		target.call("take_damage", damage)
	Audio.play("explosion")
	if split:
		throw_bolts()
	start_blast()


## Three small fire bolts at the nearest player (a fan of -25, 0, +25 degrees).
func throw_bolts() -> void:
	var target := Players.nearest(get_tree(), global_position)
	if target == null or bolt_scene == null:
		return
	if coliseum != null and not coliseum.has_line_of_sight(global_position, target.global_position):
		return  # they would only hit the wall
	var aim := (target.global_position - global_position).normalized()
	var angles: Array = [-25.0, 0.0, 25.0]
	if split_count >= 5:
		angles = [-40.0, -20.0, 0.0, 20.0, 40.0]
	for angle in angles:
		var bolt := bolt_scene.instantiate() as Node2D
		get_tree().current_scene.add_child(bolt)
		bolt.global_position = global_position
		bolt.modulate = Color(1.3, 0.6, 0.3)
		bolt.call("launch", aim.rotated(deg_to_rad(angle)), bolt_speed, bolt_damage)


## The explosion frames (second row of the sheet), sized to the blast.
func start_blast() -> void:
	rotation = 0.0
	sprite.offset = Vector2.ZERO
	sprite.flip_v = false
	# The explosion art fills about 100 of the 128 pixels
	sprite.scale = Vector2.ONE * (blast_radius * 2.0 / 100.0)
	blast_frame = 0
	blast_time = 0.0
	set_frame(0, 1)


func update_blast(delta: float) -> void:
	blast_time += delta
	var frame := int(blast_time * 14.0)
	if frame >= 4:
		queue_free()
		return
	set_frame(frame, 1)


## Cleared by the RunManager (a boss arriving): just vanishes in a puff.
func explode() -> void:
	if exploding:
		return
	exploding = true
	blast_radius = 40.0
	start_blast()
