extends Enemy
## EnemyCyberLancer: Round 2 futuristic melee vanguard.
## Chases the player using coliseum pathfinding, performs a jet-boosted
## plasma lunge when closing medium gaps on the same level, and unleashes a
## 2-hit plasma glaive combo.

@export_group("Melee attack")
@export var damage_per_hit: int = 65
@export var attack_range: float = 135.0
@export var max_attack_height: float = 115.0
@export var attack_hit_frames: Array[int] = [2, 5]

@export_group("Cyber Lunge")
@export var lunge_speed: float = 540.0
@export var lunge_duration: float = 0.22
@export var lunge_cooldown: float = 2.6
@export var lunge_min_range: float = 155.0
@export var lunge_max_range: float = 320.0
@export var lunge_ghost_color: Color = Color(0.2, 0.9, 1.0, 0.55)

@onready var attack_hitbox: Area2D = $AttackHitbox

var hitbox_offset: float = 0.0
var is_lunging: bool = false
var lunge_dir: int = 1
var lunge_time_left: float = 0.0
var lunge_cooldown_left: float = 0.0
var ghost_time_left: float = 0.0


func _ready() -> void:
	hitbox_offset = attack_hitbox.position.x
	super()


func reset_enemy() -> void:
	is_lunging = false
	lunge_time_left = 0.0
	lunge_cooldown_left = 0.6
	ghost_time_left = 0.0
	super()


func _physics_process(delta: float) -> void:
	lunge_cooldown_left -= delta
	if is_lunging:
		update_lunge(delta)
		return
	super(delta)


func think() -> void:
	if not find_player():
		return

	var to_player := player.global_position - get_body_centre()
	if absf(to_player.x) <= attack_range and absf(to_player.y) <= max_attack_height:
		face_player()
		if cooldown_left <= 0:
			start_attack()
		return

	# Jet-boosted cyber lunge on the same floor when in medium range
	if lunge_cooldown_left <= 0 and cooldown_left <= 0 and absf(to_player.y) <= 72.0:
		var dist_x := absf(to_player.x)
		if dist_x >= lunge_min_range and dist_x <= lunge_max_range and can_lunge_towards_player():
			start_lunge(1 if to_player.x > 0 else -1)
			return

	move_towards_player()


func can_lunge_towards_player() -> bool:
	if coliseum == null:
		return true
	if not coliseum.has_line_of_sight(get_body_centre(), player.global_position):
		return false
	var dir := 1 if player.global_position.x > global_position.x else -1
	var my_cell := coliseum.get_standing_cell(global_position)
	# Ensure at least 2 tiles of floor ahead so he doesn't jet off a ledge
	return coliseum.is_standable(my_cell.x + dir, my_cell.y) and coliseum.is_standable(my_cell.x + dir * 2, my_cell.y)


func start_lunge(dir: int) -> void:
	is_lunging = true
	lunge_dir = dir
	lunge_time_left = lunge_duration
	lunge_cooldown_left = lunge_cooldown
	ghost_time_left = 0.0
	set_facing(dir)
	Audio.play("dash")
	sprite.play("run")


func update_lunge(delta: float) -> void:
	if is_dead or is_hurt:
		is_lunging = false
		return
	if not is_on_floor():
		velocity += get_gravity() * delta

	velocity.x = lunge_dir * lunge_speed
	move_and_slide()

	ghost_time_left -= delta
	if ghost_time_left <= 0.0:
		ghost_time_left = 0.035
		spawn_afterimage()

	lunge_time_left -= delta

	# Stop early if about to step off a ledge or if we reached melee range
	var reached_player := find_player() and absf(player.global_position.x - global_position.x) <= attack_range * 0.8
	var edge_ahead := false
	if coliseum != null:
		var next_cell := coliseum.get_standing_cell(global_position + Vector2(lunge_dir * 32.0, 0))
		if not coliseum.is_standable(next_cell.x, next_cell.y):
			edge_ahead = true

	if lunge_time_left <= 0.0 or is_on_wall() or reached_player or edge_ahead:
		is_lunging = false
		velocity.x = 0.0
		if find_player() and absf(player.global_position.x - global_position.x) <= attack_range * 1.15:
			face_player()
			start_attack()


func spawn_afterimage() -> void:
	var ghost := Sprite2D.new()
	ghost.texture = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	ghost.flip_h = sprite.flip_h
	ghost.scale = sprite.scale
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ghost.global_position = sprite.global_position
	ghost.modulate = lunge_ghost_color
	get_parent().add_child(ghost)
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.2)
	tween.tween_callback(ghost.queue_free)


func set_facing(new_facing: int) -> void:
	super(new_facing)
	attack_hitbox.position.x = hitbox_offset * facing


func on_attack_frame(frame: int) -> void:
	if attack_hit_frames.has(frame):
		Audio.play("enemy_slash")
		for body in attack_hitbox.get_overlapping_bodies():
			if body.has_method("take_damage"):
				body.call("take_damage", damage_per_hit)


func play_hit() -> void:
	is_lunging = false
	super()


func die() -> void:
	is_lunging = false
	super()
