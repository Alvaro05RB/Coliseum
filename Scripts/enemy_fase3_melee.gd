extends Enemy
## Phase 3 swordsman (melee).
## Chases the player across the coliseum (see enemy_base.gd) and, when close,
## swings his sword ONCE: a slow, readable windup and a single heavy slash
## (one hit that hurts more than the two quick slashes of an Adrian).

@export_group("Melee attack")
## Damage of the slash.
@export var slash_damage: int = 140
## He attacks when the player is closer than this (pixels).
@export var attack_range: float = 120.0
## Max height difference (pixels) to attack.
@export var max_attack_height: float = 110.0
## Frame of the "attack" animation where the sword hits (0-2 are the windup).
@export var hit_frame: int = 3

@onready var attack_hitbox: Area2D = $AttackHitbox

var hitbox_offset: float = 0.0


func _ready() -> void:
	hitbox_offset = attack_hitbox.position.x
	super()  # the rest of _ready() is in enemy_base.gd


func think() -> void:
	if not find_player():
		return

	var to_player := player.global_position - get_body_centre()
	var close := absf(to_player.x) <= attack_range and absf(to_player.y) <= max_attack_height
	if close and can_reach(player):
		face_player()
		if cooldown_left <= 0:
			start_attack()
		return

	move_towards_player()


func set_facing(new_facing: int) -> void:
	super(new_facing)
	attack_hitbox.position.x = hitbox_offset * facing


func on_attack_frame(frame: int) -> void:
	if frame != hit_frame:
		return
	Audio.play("enemy_slash")
	for body in attack_hitbox.get_overlapping_bodies():
		if body.has_method("take_damage") and can_reach(body):
			body.call("take_damage", slash_damage)
	if Difficulty.is_impossible():
		send_sword_wave()


## True if no wall stands between him and the body (the sword's hitbox
## sticks out far enough to poke through a thin wall or pillar).
func can_reach(body: Node2D) -> bool:
	return Coliseum.reaches(self, get_body_centre(), body)


# ---------------------------------------------------------------------------
# IMPOSSIBLE: Sword wave. Each slash also sends a crescent along the floor.
# ---------------------------------------------------------------------------

const WAVE_SCENE := preload("res://Scenes/plasma_bolt.tscn")
const WAVE_SPEED := 460.0
const WAVE_DAMAGE := 70


func send_sword_wave() -> void:
	var wave := WAVE_SCENE.instantiate() as Node2D
	wave.modulate = Color(1.4, 1.2, 0.6)
	wave.set("wobble_angle", 0.0)
	get_tree().current_scene.add_child(wave)
	wave.global_position = get_body_centre() + Vector2(facing * 40.0, 18.0)
	var look := wave.get_node_or_null("Sprite2D") as Sprite2D
	if look != null:
		look.scale *= Vector2(0.7, 1.8)  # tall and thin: a crescent
		wave.set("sprite_scale", look.scale)
	wave.call("launch", Vector2(facing, 0), WAVE_SPEED, WAVE_DAMAGE)
