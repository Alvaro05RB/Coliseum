extends Area2D

@export var damage: int = 110
@export var warning_time: float = 0.8
@export var active_time: float = 0.45

@onready var spike: Polygon2D = $Spike
@onready var warning: Polygon2D = $Warning

var time_alive: float = 0.0
var fired: bool = false
var has_hit: bool = false
var hit_ids: Array = []
var player: Node2D = null


func _ready() -> void:
	player = get_tree().get_first_node_in_group("player") as Node2D
	spike.scale = Vector2(1.0, 0.05)
	spike.visible = false
	body_entered.connect(_on_body_entered)


func setup(x: float, floor_y: float, delay: float, new_damage: int) -> void:
	global_position = Vector2(x, floor_y)
	warning_time = delay
	damage = new_damage
	Audio.play("boss_beam_warn")


func _process(delta: float) -> void:
	time_alive += delta

	if not fired:
		warning.modulate.a = 0.25 + 0.5 * absf(sin(time_alive * (10.0 + time_alive * 20.0)))
		scale.x = 1.0 + 0.06 * sin(time_alive * 22.0)
		if time_alive >= warning_time:
			fire()
		return

	if not has_hit:
		check_hit()
	if time_alive >= warning_time + active_time + 0.25:
		queue_free()


func fire() -> void:
	fired = true
	warning.visible = false
	spike.visible = true
	scale.x = 1.0
	Audio.play("boss_slam")
	var tween := create_tween()
	tween.tween_property(spike, "scale:y", 1.0, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(active_time)
	tween.tween_property(spike, "modulate:a", 0.0, 0.2)


func check_hit() -> void:
	for target in Players.alive(get_tree()):
		if hit_ids.has(target.get_instance_id()):
			continue
		var feet: Vector2 = target.global_position
		if target.has_method("get_feet_position"):
			feet = target.call("get_feet_position")
		if absf(feet.x - global_position.x) < 46.0 and absf(feet.y - global_position.y) < 90.0:
			hit_ids.append(target.get_instance_id())
			target.call("take_damage", damage)


func _on_body_entered(body: Node2D) -> void:
	if not fired or has_hit or not body.has_method("take_damage"):
		return
	has_hit = true
	body.call("take_damage", damage)
