class_name Player
extends CharacterBody2D
## Player: platformer movement, attack and health.
## Controls: A/D or arrows to move, W/Up/Space to jump, J or left click to attack.
## Debug: F4 = take 100 damage (to test the HP bar).
##
## The player has two forms, "Melee" and "Ranged". Every animation is called
## <form>_<action> (Melee_Run, Ranged_Hit...), so changing "form" changes all
## the animations. Only Melee can damage for now (Ranged has no projectile yet).
##
## The jump is tuned to match the coliseum generator
## (max_jump_height = 3 tiles, max_jump_distance = 4 tiles).

@export_group("Movement")
@export var speed: float = 300.0
@export var jump_velocity: float = -640.0
## Releasing jump early keeps only this part of the upward speed (short hop).
@export var jump_cut: float = 0.5

@export_group("Combat")
## "Melee" or "Ranged".
@export_enum("Melee", "Ranged") var form: String = "Melee"
@export var max_hp: int = 1000
@export var attack_damage: int = 25
## Frame of "Melee_Attack" where the sword hits (the big slash).
@export var attack_hit_frame: int = 5
## Distance from the player's centre to the sword hitbox.
@export var hitbox_offset: float = 55.0

## Distance in pixels from the player's origin to his feet.
@export var feet_offset: float = 60.0

@export_group("UI")
@export var hp_bar: ProgressBar

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var sword_hitbox: Area2D = $SwordHitbox

var hp: int = 0
var facing: int = 1  # 1 = right, -1 = left
var is_attacking: bool = false
var is_hurt: bool = false  # playing the hit animation
var is_dead: bool = false
## Goes up by 1 on every swing (enemies use it to react once per swing).
var attack_count: int = 0


func _ready() -> void:
	add_to_group("player")  # so enemies can find him
	if hp_bar == null:
		hp_bar = get_node_or_null("../HUD/HPBar") as ProgressBar
	hp = max_hp
	update_hp_bar()

	sprite.animation_finished.connect(_on_animation_finished)
	sprite.frame_changed.connect(_on_frame_changed)


func _physics_process(delta: float) -> void:
	# Gravity (uses the project gravity, 980 by default)
	if not is_on_floor():
		velocity += get_gravity() * delta

	if is_dead:
		velocity.x = 0
		move_and_slide()
		return

	# Jump
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity
	if Input.is_action_just_released("jump") and velocity.y < 0:
		velocity.y *= jump_cut

	# Attack (not while recovering from a hit)
	if Input.is_action_just_pressed("attack") and not is_attacking and not is_hurt:
		start_attack()

	# Left / right
	var direction := Input.get_axis("move_left", "move_right")
	velocity.x = direction * speed

	# Turn around (not in the middle of a swing)
	if direction != 0 and not is_attacking:
		set_facing(1 if direction > 0 else -1)

	move_and_slide()
	update_animation(direction)


# ---------------------------------------------------------------------------
# Animation
# ---------------------------------------------------------------------------

## Plays "<form>_<action>", for example play_action("Run") -> "Melee_Run".
func play_action(action: String) -> void:
	sprite.play(form + "_" + action)


## True if the current animation is "<form>_<action>".
func is_playing_action(action: String) -> bool:
	return sprite.animation == form + "_" + action


func update_animation(direction: float) -> void:
	if is_attacking or is_hurt:
		return  # those animations play until they finish
	if not is_on_floor():
		if velocity.y < 0:
			play_action("Jump")
		else:
			play_action("Fall")
	elif direction != 0:
		play_action("Run")
	else:
		play_action("Idle")


func set_facing(new_facing: int) -> void:
	facing = new_facing
	sprite.flip_h = facing < 0
	sword_hitbox.position.x = hitbox_offset * facing


func _on_animation_finished() -> void:
	if is_playing_action("Attack"):
		is_attacking = false
	elif is_playing_action("Hit"):
		is_hurt = false
	elif is_playing_action("Die"):
		# Wait a moment and restart the level
		await get_tree().create_timer(1.5).timeout
		get_tree().reload_current_scene()


# ---------------------------------------------------------------------------
# Attack
# ---------------------------------------------------------------------------

func start_attack() -> void:
	is_attacking = true
	attack_count += 1
	play_action("Attack")
	sprite.frame = 0


## The damage is done on one specific frame, when the sword is in front.
func _on_frame_changed() -> void:
	if form == "Melee" and is_playing_action("Attack") and sprite.frame == attack_hit_frame:
		hit_enemies()
	# Ranged: shooting will go here when projectiles exist


func hit_enemies() -> void:
	for body in sword_hitbox.get_overlapping_bodies():
		if body == self:
			continue
		# Any enemy with a take_damage(amount) function gets hit
		if body.has_method("take_damage"):
			body.call("take_damage", attack_damage)


# ---------------------------------------------------------------------------
# Health
# ---------------------------------------------------------------------------

func take_damage(amount: int) -> void:
	if is_dead:
		return
	hp = maxi(hp - amount, 0)
	update_hp_bar()

	# Quick red flash
	sprite.modulate = Color(1, 0.4, 0.4)
	create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.25)

	if hp == 0:
		die()
	else:
		play_hit()


## Short flinch. It interrupts an attack, but he can still move.
func play_hit() -> void:
	is_attacking = false
	is_hurt = true
	play_action("Hit")
	sprite.frame = 0


## Where the player's feet are (used by enemies to know where he stands).
func get_feet_position() -> Vector2:
	return global_position + Vector2(0, feet_offset)


func heal(amount: int) -> void:
	if is_dead:
		return
	hp = mini(hp + amount, max_hp)
	update_hp_bar()


func die() -> void:
	is_dead = true
	is_attacking = false
	is_hurt = false
	play_action("Die")


func update_hp_bar() -> void:
	if hp_bar == null:
		return
	hp_bar.max_value = max_hp
	hp_bar.value = hp


# Debug key to test the HP bar
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F4:
		take_damage(100)
