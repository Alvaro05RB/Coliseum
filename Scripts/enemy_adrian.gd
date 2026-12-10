extends AnimatedSprite2D


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	var animaciones := ["idle", "run", "attack", "death"]
	
	while is_inside_tree():
		for anim in animaciones:
			if sprite_frames.has_animation(anim):
				play(anim)
				print("Reproduciendo: ", anim)
				await get_tree().create_timer(1).timeout


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
