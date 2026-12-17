extends Area2D
## A power-up lying on the map. The coliseum places them at random.
## It floats up and down with a glow. When the player touches it, it calls
## the player's apply_power_up(kind) and disappears with a flash.
## If nobody takes it, it blinks for the last seconds and disappears.
##
## Kinds:
##   shield      - Magic shield: blocks the next 2 hits
##   first_aid   - First aid: heals 25% of max HP
##   piercing    - Piercing shots: Ranged bolts go through every enemy (10 s)
##   blood_hunt  - Blood hunt: Melee heals 50% of the damage done (10 s)
##   explosive   - Explosive hits: Melee and Ranged hits explode, hurting
##                 the enemies around the target (10 s)

@export_enum("shield", "first_aid", "piercing", "blood_hunt", "explosive", "slow_motion") var kind: String = "first_aid"
## Seconds it stays on the map if nobody takes it.
@export var lifetime: float = 20.0
@export var pickup_effect_scene: PackedScene = preload("res://Scenes/projectile_impact.tscn")

## Position of each icon in Sprites/power_ups.png (64 x 64 each).
const ICON_INDEX := {"shield": 0, "first_aid": 1, "piercing": 2, "blood_hunt": 3, "explosive": 4, "slow_motion": 4}
## Glow / sparkle colour of each kind.
const COLORS := {
	"shield": Color(0.35, 0.6, 1.0),
	"first_aid": Color(0.4, 1.0, 0.5),
	"piercing": Color(0.3, 0.9, 1.0),
	"blood_hunt": Color(1.0, 0.2, 0.25),
	"explosive": Color(1.0, 0.55, 0.15),
	"slow_motion": Color(0.7, 0.45, 1.0),
}

@onready var icon: Sprite2D = $Icon
@onready var glow: Sprite2D = $Glow
@onready var sparkles: CPUParticles2D = $Sparkles

var time_alive: float = 0.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	icon.region_rect = Rect2(ICON_INDEX[kind] * 64, 0, 64, 64)
	if kind == "slow_motion":
		icon.hide()
		queue_redraw()
	var color: Color = COLORS[kind]
	glow.modulate = Color(color.r, color.g, color.b, 0.6)
	sparkles.color = color


func _process(delta: float) -> void:
	time_alive += delta

	# Float up and down, and pulse the glow
	icon.position.y = sin(time_alive * 3.0) * 5.0
	glow.scale = Vector2.ONE * (1.1 + sin(time_alive * 5.0) * 0.12)

	# Blink during the last 3 seconds, then disappear
	if time_alive > lifetime - 3.0:
		modulate.a = 0.3 if int(time_alive * 8.0) % 2 == 0 else 1.0
	if time_alive >= lifetime:
		queue_free()


func _draw() -> void:
	if kind != "slow_motion":
		return
	draw_arc(Vector2.ZERO, 15.0, 0.35, 5.9, 24, COLORS[kind], 4.0, true)
	draw_line(Vector2(0, -12), Vector2(0, 12), Color.WHITE, 3.0, true)
	draw_line(Vector2(-8, -8), Vector2(8, 8), Color.WHITE, 2.0, true)


## Only the player is in this Area2D's collision mask.
func _on_body_entered(body: Node2D) -> void:
	if is_queued_for_deletion() or not body.has_method("apply_power_up"):
		return
	body.call("apply_power_up", kind)

	if pickup_effect_scene != null:
		var effect := pickup_effect_scene.instantiate() as Node2D
		get_tree().current_scene.add_child(effect)
		effect.global_position = global_position
		effect.modulate = COLORS[kind]
		effect.scale = Vector2(1.8, 1.8)
	queue_free()
