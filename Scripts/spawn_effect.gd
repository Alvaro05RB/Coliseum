extends Node2D
## Summoning effect of the spawners: a red beam of light, particles rising
## through it, a ring of sparks and a flash at the end.
## Only for looks. It deletes itself when it's over.

@onready var beam: Sprite2D = $Beam
@onready var flash: Sprite2D = $Flash
@onready var rising: CPUParticles2D = $Rising
@onready var ring: CPUParticles2D = $Ring


func _ready() -> void:
	rising.emitting = true

	# The beam opens (grows wide), stays a moment and closes again
	beam.scale.x = 0.0
	var beam_scale_y := beam.scale.y
	var tween := create_tween()
	tween.tween_property(beam, "scale", Vector2(0.9, beam_scale_y), 0.25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.3)
	# Burst when the enemy appears (about when the spawner's summon_time ends)
	tween.tween_callback(burst)
	tween.tween_property(beam, "scale", Vector2(0.0, beam_scale_y), 0.25)

	await get_tree().create_timer(1.4, false).timeout
	queue_free()


func burst() -> void:
	ring.emitting = true
	flash.scale = Vector2(0.5, 0.5)
	flash.modulate.a = 1.0
	var tween := create_tween().set_parallel(true)
	tween.tween_property(flash, "scale", Vector2(2.5, 2.5), 0.25)
	tween.tween_property(flash, "modulate:a", 0.0, 0.3)
