extends Node2D
## Small flash + burst of sparks where a projectile hits something.
## The projectile sets "modulate" to tint it. It deletes itself when done.

@onready var flash: Sprite2D = $Flash
@onready var burst: CPUParticles2D = $Burst


func _ready() -> void:
	burst.emitting = true

	# The flash grows and fades out at the same time
	flash.scale = Vector2(0.4, 0.4)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(flash, "scale", Vector2(1.6, 1.6), 0.25)
	tween.tween_property(flash, "modulate:a", 0.0, 0.25)

	await get_tree().create_timer(burst.lifetime + 0.1, false).timeout
	queue_free()
