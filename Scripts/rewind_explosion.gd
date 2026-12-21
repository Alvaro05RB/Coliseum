extends Node2D
## Purple explosion shown when the player rewinds to his shadow.
## Only for looks: the player script does the damage. The shockwave ring grows
## to "radius" so you can see exactly the area that got hit.
## It deletes itself when the effect is over.

## Set by the player to his rewind damage radius (pixels).
@export var radius: float = 150.0

@onready var flash: Sprite2D = $Flash
@onready var ring: Sprite2D = $Ring
@onready var burst: CPUParticles2D = $Burst
@onready var embers: CPUParticles2D = $Embers

# The ring texture is 128 px wide and its bright circle is at about
# 54 px from the centre, so scale = radius / 54 makes it reach "radius".
const RING_RADIUS_IN_TEXTURE := 54.0


func _ready() -> void:
	# Make the particles reach exactly "radius", so what you see is the area
	# that got hit. A particle with speed v that slows down by "damping" every
	# second travels v * v / (2 * damping) pixels, so v = sqrt(2 * damping * radius).
	var fastest := sqrt(2.0 * burst.damping_max * radius)
	burst.initial_velocity_max = fastest
	burst.initial_velocity_min = fastest * 0.55
	embers.emission_sphere_radius = radius * 0.5

	burst.emitting = true
	embers.emitting = true

	# Flash: big and bright, fading fast
	flash.scale = Vector2(1.0, 1.0)
	var flash_tween := create_tween().set_parallel(true)
	flash_tween.tween_property(flash, "scale", Vector2(4.0, 4.0), 0.25)
	flash_tween.tween_property(flash, "modulate:a", 0.0, 0.3)

	# Shockwave ring: grows to the damage radius, then fades
	var final_scale := radius / RING_RADIUS_IN_TEXTURE
	ring.scale = Vector2(0.2, 0.2)
	var ring_tween := create_tween()
	ring_tween.tween_property(ring, "scale", Vector2(final_scale, final_scale), 0.3) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	ring_tween.tween_property(ring, "modulate:a", 0.0, 0.25)

	await get_tree().create_timer(embers.lifetime + 0.2, false).timeout
	queue_free()
