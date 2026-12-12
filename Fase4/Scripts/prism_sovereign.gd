extends CharacterBody2D

@export_group("Health")
@export var target_fight_time: float = 55.0
@export var attack_uptime: float = 0.35
@export var min_hp: int = 2000
@export var exposed_damage_multiplier: float = 1.6
@export var score_value: int = 1500

@export_group("Movement")
@export var fly_speed: float = 150.0
@export var acceleration: float = 2.0
@export var hover_height: float = 175.0

@export_group("Attacks")
@export var bolt_scene: PackedScene = preload("res://Scenes/plasma_bolt.tscn")
@export var beam_scene: PackedScene = preload("res://Scenes/boss_beam.tscn")
@export var spike_scene: PackedScene = preload("res://Fase4/Scenes/crystal_spike.tscn")
@export var explosion_scene: PackedScene = preload("res://Scenes/projectile_impact.tscn")
@export var bolt_damage: int = 120
@export var bolt_speed: float = 320.0
@export var orb_damage: int = 90
@export var spike_damage: int = 110
@export var beam_damage: int = 120
@export var contact_damage: int = 80
@export var hover_time: float = 2.0
@export var expose_time: float = 3.0

const CYCLE_ONE := ["spikes", "beams", "nova"]
const CYCLE_TWO := ["barrage", "spikes", "beams", "orbs"]
const CYCLE_THREE := ["beams", "barrage", "nova", "spikes", "orbs"]
const BASE_TINT := Color(0.55, 0.9, 1.0)
const ENRAGED_TINT := Color(1.0, 0.82, 0.45)

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var muzzle: Marker2D = $Muzzle
@onready var aura: Sprite2D = $Aura

var max_hp: int = 3000
var hp: int = 3000
var phase: int = 1
var state: String = "intro"
var state_time_left: float = 0.0
var attack_index: int = 0
var action_token: int = 0
var is_dead: bool = false
var exposed: bool = false
var contact_cooldown: float = 0.0
var time_alive: float = 0.0
var muzzle_offset: Vector2 = Vector2.ZERO
var player: Node2D = null
var coliseum: Coliseum = null
var boss_bar: ProgressBar = null
var boss_panel: Control = null


func _ready() -> void:
	add_to_group("flying_enemies")
	player = Players.nearest(get_tree(), global_position)
	coliseum = get_tree().get_first_node_in_group("coliseum") as Coliseum
	muzzle_offset = muzzle.position

	if player != null:
		global_position = player.global_position + Vector2(0, -hover_height - 190.0)
		if coliseum != null:
			var area := coliseum.get_inner_rect()
			global_position = global_position.clamp(area.position + Vector2(140, 150), area.end - Vector2(140, 150))

	setup_boss_panel()
	calculate_max_hp()
	hp = max_hp
	update_boss_bar()

	sprite.modulate = BASE_TINT
	aura.modulate = Color(0.4, 0.9, 1.0, 0.4)
	sprite.play("idle")
	state = "intro"
	state_time_left = 1.8


func setup_boss_panel() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	boss_panel = scene.find_child("BossPanel", true, false) as Control
	if boss_panel != null:
		boss_bar = boss_panel.get_node_or_null("Bar") as ProgressBar
		var name_label := boss_panel.get_node_or_null("Name") as Label
		if name_label != null:
			name_label.text = "THE PRISM SOVEREIGN"
		if boss_bar != null:
			var fill := boss_bar.get_theme_stylebox("fill")
			if fill is StyleBoxFlat:
				var cyan: StyleBoxFlat = fill.duplicate()
				cyan.bg_color = Color(0.35, 0.9, 1.0, 0.85)
				boss_bar.add_theme_stylebox_override("fill", cyan)
		boss_panel.visible = true
		boss_panel.modulate = Color.WHITE

	var banner := scene.find_child("BossBanner", true, false) as Label
	if banner != null:
		banner.text = "!!  THE PRISM SOVEREIGN  !!"


func calculate_max_hp() -> void:
	if player == null:
		max_hp = 3000
		return
	var melee_dps := get_attack_dps("Melee_Attack", player.get("attack_damage"))
	var ranged_dps := get_attack_dps("Ranged_Attack", player.get("ranged_damage"))
	var average_dps := (melee_dps + ranged_dps) / 2.0
	var hp_needed := average_dps * attack_uptime * target_fight_time * Players.hp_scale()
	max_hp = maxi(int(round(hp_needed / 50.0)) * 50, min_hp)
	print("Prism Sovereign HP: %d" % max_hp)


func get_attack_dps(animation: String, damage: int) -> float:
	if player == null:
		return 0.0
	var animated := player.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if animated == null or animated.sprite_frames == null:
		return 0.0
	var frames := animated.sprite_frames
	var seconds := frames.get_frame_count(animation) / frames.get_animation_speed(animation)
	if seconds <= 0:
		return 0.0
	return damage / seconds


func _physics_process(delta: float) -> void:
	time_alive += delta
	contact_cooldown -= delta
	state_time_left -= delta
	player = Players.nearest(get_tree(), global_position)
	if is_dead or player == null or player.get("is_dead"):
		velocity = velocity.lerp(Vector2.ZERO, 3.0 * delta)
		move_and_slide()
		return

	match state:
		"intro":
			float_towards(get_hover_target(), delta)
			if state_time_left <= 0:
				start_hover()
		"hover":
			float_towards(get_hover_target(), delta)
			if state_time_left <= 0:
				start_next_attack()
		"vent":
			update_vent(delta)
		_:
			var factor := 0.15 if state == "spikes" else 0.3
			float_towards(get_hover_target(), delta * factor)

	move_and_slide()
	keep_inside_coliseum()
	face_player()
	check_contact_damage()
	aura.modulate.a = 0.3 + sin(time_alive * 3.0) * 0.1


func get_hover_target() -> Vector2:
	var sway := sin(time_alive * 0.8) * 110.0
	return player.global_position + Vector2(sway, -hover_height)


func float_towards(target: Vector2, delta: float) -> void:
	var wanted := (target - global_position).limit_length(fly_speed)
	velocity = velocity.lerp(wanted, acceleration * delta)


func keep_inside_coliseum() -> void:
	if coliseum == null:
		return
	var area := coliseum.get_inner_rect()
	var margin := Vector2(100, 100)
	global_position = global_position.clamp(area.position + margin, area.end - margin)


func face_player() -> void:
	var dir := 1 if player.global_position.x > global_position.x else -1
	sprite.flip_h = dir < 0
	muzzle.position = Vector2(absf(muzzle_offset.x) * dir, muzzle_offset.y)


func check_contact_damage() -> void:
	if exposed or contact_cooldown > 0:
		return
	for target in Players.alive(get_tree()):
		if global_position.distance_to(target.global_position) < 95:
			contact_cooldown = 1.0
			target.call("take_damage", contact_damage)


func get_cycle() -> Array:
	if phase == 1:
		return CYCLE_ONE
	if phase == 2:
		return CYCLE_TWO
	return CYCLE_THREE


func start_hover() -> void:
	state = "hover"
	state_time_left = hover_time
	sprite.play("idle")


func start_next_attack() -> void:
	var cycle := get_cycle()
	var attack: String = cycle[attack_index % cycle.size()]
	attack_index += 1
	action_token += 1
	var token := action_token
	match attack:
		"spikes":
			attack_spikes(token)
		"beams":
			attack_beams(token)
		"nova":
			attack_nova(token)
		"barrage":
			attack_barrage(token)
		"orbs":
			attack_orbs(token)


func can_continue(token: int) -> bool:
	return is_inside_tree() and not is_dead and token == action_token


func finish_attack(token: int) -> void:
	if not can_continue(token):
		return
	if attack_index % 3 == 0:
		start_vent()
	else:
		start_hover()


func attack_spikes(token: int) -> void:
	state = "spikes"
	sprite.play("attack")
	Audio.play("boss_charge")
	var offsets: Array = [-160.0, 0.0, 160.0]
	if phase == 2:
		offsets = [-220.0, 0.0, 220.0]
	elif phase == 3:
		offsets = [-280.0, -160.0, 0.0, 160.0, 280.0]
	var floor_y := get_floor_y()
	var target_x := player.global_position.x
	for offset in offsets:
		if not can_continue(token):
			return
		spawn_spike(target_x + offset, floor_y)
		await get_tree().create_timer(0.12).timeout
	await get_tree().create_timer(0.9).timeout
	finish_attack(token)


func attack_beams(token: int) -> void:
	state = "beams"
	var target_x := player.global_position.x
	var xs: Array = [target_x]
	if phase == 2:
		xs = [target_x - 200.0, target_x + 200.0]
	elif phase == 3:
		xs = [target_x - 260.0, target_x, target_x + 260.0]
	for x in xs:
		if not can_continue(token):
			return
		spawn_beam(x)
		await get_tree().create_timer(0.25).timeout
	await get_tree().create_timer(1.2).timeout
	finish_attack(token)


func attack_nova(token: int) -> void:
	state = "nova"
	sprite.play("attack")
	Audio.play("boss_charge")
	var count := 10
	if phase == 2:
		count = 14
	elif phase == 3:
		count = 18
	var offset_angle := randf_range(0.0, TAU)
	Audio.play("plasma_shot")
	for i in count:
		var angle := offset_angle + TAU * float(i) / float(count)
		spawn_bolt(Vector2.from_angle(angle), bolt_speed * 0.75, bolt_damage, false)
	await get_tree().create_timer(0.8).timeout
	finish_attack(token)


func attack_barrage(token: int) -> void:
	state = "barrage"
	sprite.play("attack")
	Audio.play("boss_charge")
	await get_tree().create_timer(0.45).timeout
	if not can_continue(token):
		return
	var count := 5
	var spread := deg_to_rad(45.0)
	if phase == 2:
		count = 7
		spread = deg_to_rad(65.0)
	elif phase == 3:
		count = 9
		spread = deg_to_rad(85.0)
	var aim := (player.global_position - muzzle.global_position).angle()
	Audio.play("plasma_shot")
	for i in count:
		var angle := aim - spread / 2.0 + spread * float(i) / float(count - 1)
		spawn_bolt(Vector2.from_angle(angle), bolt_speed, bolt_damage, false)
	await get_tree().create_timer(0.7).timeout
	finish_attack(token)


func attack_orbs(token: int) -> void:
	state = "orbs"
	var count := 2
	if phase == 2:
		count = 3
	elif phase == 3:
		count = 4
	for i in count:
		if not can_continue(token):
			return
		sprite.play("attack")
		var aim := (player.global_position - muzzle.global_position).normalized()
		spawn_bolt(aim.rotated(randf_range(-0.5, 0.5)), 180.0, orb_damage, true)
		Audio.play("plasma_shot")
		await get_tree().create_timer(0.4).timeout
	finish_attack(token)


func start_vent() -> void:
	action_token += 1
	state = "vent"
	state_time_left = expose_time + 1.0
	exposed = true
	sprite.play("idle")
	Audio.play("boss_charge")
	create_tween().tween_property(sprite, "modulate", Color(1.0, 0.95, 0.65), 0.3)
	aura.modulate = Color(1.0, 0.75, 0.35, 0.55)


func update_vent(delta: float) -> void:
	var target := Vector2(global_position.x, get_floor_y())
	velocity = velocity.lerp((target - global_position).limit_length(fly_speed * 2.4), 4.0 * delta)
	var flash := 0.5 + 0.5 * sin(time_alive * 14.0)
	sprite.self_modulate = Color(1.0, 0.8 + 0.2 * flash, 0.5 + 0.5 * flash)
	if state_time_left <= 0:
		exposed = false
		sprite.self_modulate = Color.WHITE
		sprite.modulate = get_phase_tint()
		aura.modulate = Color(0.4, 0.9, 1.0, 0.4)
		start_hover()


func get_floor_y() -> float:
	if coliseum == null:
		return global_position.y + 300.0
	return coliseum.get_inner_rect().end.y - 110.0


func get_phase_tint() -> Color:
	if phase >= 3:
		return ENRAGED_TINT
	if phase == 2:
		return Color(0.7, 0.95, 1.0)
	return BASE_TINT


func spawn_bolt(direction: Vector2, speed: float, damage: int, homing: bool) -> void:
	if bolt_scene == null:
		return
	var bolt := bolt_scene.instantiate() as Node2D
	if homing:
		bolt.set("homing_time", 2.5)
		bolt.set("turn_speed", 2.2)
		bolt.set("lifetime", 6.0)
		bolt.modulate = Color(0.6, 0.9, 1.0)
	get_tree().current_scene.add_child(bolt)
	bolt.global_position = muzzle.global_position
	bolt.call("launch", direction, speed, damage)


func spawn_beam(x: float) -> void:
	if coliseum == null or beam_scene == null:
		return
	var area := coliseum.get_inner_rect()
	var beam := beam_scene.instantiate() as Node2D
	beam.call("setup", clampf(x, area.position.x + 40, area.end.x - 40), area.position.y, area.end.y)
	beam.set("damage", beam_damage)
	get_tree().current_scene.add_child(beam)


func spawn_spike(x: float, floor_y: float) -> void:
	if spike_scene == null:
		return
	var area := Rect2()
	if coliseum != null:
		area = coliseum.get_inner_rect()
	var safe_x := x
	if coliseum != null:
		safe_x = clampf(x, area.position.x + 50, area.end.x - 50)
	var spike := spike_scene.instantiate() as Node2D
	spike.call("setup", safe_x, floor_y, 0.75, spike_damage)
	get_tree().current_scene.add_child(spike)


func take_damage(amount: int) -> void:
	if is_dead or state == "intro":
		return
	var damage := amount
	if exposed:
		damage = int(amount * exposed_damage_multiplier)
	hp = maxi(hp - damage, 0)
	update_boss_bar()
	Audio.play("enemy_hit")

	if not exposed:
		sprite.self_modulate = Color(2.0, 2.0, 2.0)
		create_tween().tween_property(sprite, "self_modulate", Color.WHITE, 0.15)

	check_phase()
	if hp == 0:
		die()


func check_phase() -> void:
	var ratio := float(hp) / float(max_hp)
	if phase == 1 and ratio <= 0.6:
		enter_phase(2)
	elif phase == 2 and ratio <= 0.3:
		enter_phase(3)


func enter_phase(new_phase: int) -> void:
	phase = new_phase
	action_token += 1
	Audio.play("boss_roar")
	sprite.modulate = get_phase_tint()
	fly_speed *= 1.15
	hover_time = maxf(0.7, hover_time * 0.75)
	var tween := create_tween()
	for i in 6:
		tween.tween_property(sprite, "position:x", 9.0 * (1 if i % 2 == 0 else -1), 0.05)
	tween.tween_property(sprite, "position:x", 0.0, 0.05)
	start_vent()


func update_boss_bar() -> void:
	if boss_bar != null:
		boss_bar.max_value = max_hp
		boss_bar.value = hp


func die() -> void:
	is_dead = true
	state = "dying"
	exposed = false
	collision_layer = 0
	Audio.play("boss_death")
	sprite.self_modulate = Color.WHITE
	sprite.play("death")
	get_tree().call_group("run", "boss_defeated", score_value, global_position)

	await get_tree().create_timer(0.4).timeout
	for i in 8:
		if not is_inside_tree():
			return
		spawn_explosion(global_position + Vector2(randf_range(-120, 120), randf_range(-90, 80)), 2.6)
		await get_tree().create_timer(0.22).timeout
	spawn_explosion(global_position, 6.5)
	if boss_panel != null:
		boss_panel.create_tween().tween_property(boss_panel, "modulate:a", 0.0, 0.6)
	await get_tree().create_timer(0.7).timeout
	if boss_panel != null:
		boss_panel.visible = false
		boss_panel.modulate = Color.WHITE
	queue_free()


func spawn_explosion(where: Vector2, size: float) -> void:
	if explosion_scene == null:
		return
	var explosion := explosion_scene.instantiate() as Node2D
	get_tree().current_scene.add_child(explosion)
	explosion.global_position = where
	explosion.modulate = Color(0.55, 0.95, 1.0)
	explosion.scale = Vector2(size, size)
