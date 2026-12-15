extends Enemy
## EnemyAdrian: melee demon.
## Chases the player across the coliseum (see enemy_base.gd) and swings his
## blades when he is close. The attack animation has 2 slashes, each one hits.

@export_group("Melee attack")
## Damage of EACH hit. The attack animation has 2 slashes: 2 x 75 = 150.
@export var damage_per_hit: int = 75
## He attacks when the player is closer than this (pixels).
@export var attack_range: float = 130.0
## Max height difference (pixels) to attack.
@export var max_attack_height: float = 120.0
## Frames of the "attack" animation where a blade hits (the two slashes).
@export var attack_hit_frames: Array[int] = [2, 5]

@onready var attack_hitbox: Area2D = $AttackHitbox

var hitbox_offset: float = 0.0


func _ready() -> void:
	hitbox_offset = attack_hitbox.position.x
	super()  # the rest of _ready() is in enemy_base.gd


func think() -> void:
	if not find_player():
		return

	# Close enough: attack
	var to_player := player.global_position - get_body_centre()
	if absf(to_player.x) <= attack_range and absf(to_player.y) <= max_attack_height:
		face_player()
		if cooldown_left <= 0:
			start_attack()
		return

	move_towards_player()


func set_facing(new_facing: int) -> void:
	super(new_facing)
	attack_hitbox.position.x = hitbox_offset * facing


func on_attack_frame(frame: int) -> void:
	if attack_hit_frames.has(frame):
		Audio.play("enemy_slash")  # one swoosh per slash
		for body in attack_hitbox.get_overlapping_bodies():
			if body.has_method("take_damage") and Coliseum.reaches(self, get_body_centre(), body):
				body.call("take_damage", damage_per_hit)
