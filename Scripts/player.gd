class_name Player
extends CharacterBody2D
## Player: platformer movement, dash, attack, health and rewind.
## Controls: A/D or arrows to move, W/Up/Space to jump, Shift to dash,
## J or left click to attack, C to rewind.
## Debug: F4 = take 100 damage (to test the HP bar).
##
## The player has two forms, "Melee" (sword) and "Ranged" (energy bolts).
## Every animation is called <form>_<action> (Melee_Run, Ranged_Hit...), so
## changing "form" changes all the animations.
##
## REWIND (C): the game remembers where the player was during the last
## "rewind_time" seconds. A purple shadow shows where he was that long ago,
## doing exactly what he did then. Pressing C teleports him to the shadow,
## gives back all the HP he lost since then and switches his form.
##
## The jump is tuned to match the coliseum generator
## (max_jump_height = 3 tiles, max_jump_distance = 4 tiles).

@export_group("Movement")
@export var speed: float = 300.0
@export var jump_velocity: float = -640.0
## Releasing jump early keeps only this part of the upward speed (short hop).
@export var jump_cut: float = 0.5

@export_group("Dash")
@export var dash_speed: float = 900.0
## Seconds the dash lasts (900 x 0.18 = about 160 pixels, 2.5 tiles).
@export var dash_time: float = 0.18
## Seconds before he can dash again.
@export var dash_cooldown: float = 0.5
## If true, nothing can hurt him while dashing (dash through attacks).
@export var dash_invulnerable: bool = true
## Forgiveness: he stays invulnerable this many seconds AFTER the dash ends,
## so a hit that arrives just too late (like coyote time for jumps) is ignored.
@export var dash_grace_time: float = 0.15
## Seconds between afterimages (the "ghosts" left behind while dashing).
@export var afterimage_interval: float = 0.03
@export var afterimage_color: Color = Color(0.3, 0.9, 1.0, 0.6)
## Melee form only: the dash hurts every enemy it passes through (once each)
## and leaves red particles and red afterimages to show it.
@export var dash_damage: int = 25
@export var dash_damage_color: Color = Color(1.0, 0.3, 0.25, 0.6)

@export_group("Combat")
## "Melee" or "Ranged".
@export_enum("Melee", "Ranged") var form: String = "Melee"
@export var max_hp: int = 1000
@export var attack_damage: int = 50
## Frame of "Melee_Attack" where the sword hits (the big slash).
@export var attack_hit_frame: int = 5
## Distance from the player's centre to the sword hitbox.
@export var hitbox_offset: float = 75.0

## Distance in pixels from the player's origin to his feet.
@export var feet_offset: float = 60.0

@export_group("Sword aura")
## Where the blade is held in idle / run poses (from the centre, looking right).
@export var aura_offset: Vector2 = Vector2(16, 40)
## Size of the glowing slash shown when the sword hits (matches the hitbox reach).
@export var slash_radius: float = 120.0
## Seconds the slash (and the aura riding along it) lasts.
@export var slash_time: float = 0.3
## Where the blade is on each frame of "Melee_Attack" (measured from the
## sprite sheet, from the centre, looking right). The aura follows it.
@export var attack_blade_offsets: Array[Vector2] = [
	Vector2(24, 28), Vector2(-62, 7), Vector2(-18, -26), Vector2(-66, 12),
	Vector2(28, 26), Vector2(35, 16), Vector2(16, -1), Vector2(-27, 4),
]

@export_group("Ranged form")
## Set in game.tscn (not preloaded here: the bolt's script refers to the
## player, and preloading it from this script would make them load each other).
@export var ranged_projectile_scene: PackedScene
## Damage of each bolt. A bolt is destroyed after hitting ONE enemy.
@export var ranged_damage: int = 50
@export var ranged_projectile_speed: float = 750.0
## Frame of "Ranged_Attack" where the gun fires (the muzzle flash).
@export var ranged_shoot_frame: int = 2
## Where the gun barrel is, from the player's centre (when looking right).
@export var muzzle_offset: Vector2 = Vector2(60, -19)

@export_group("Rewind")
## How many seconds back in time the shadow (and the rewind) goes.
@export var rewind_time: float = 2.0
## Seconds before he can rewind again.
@export var rewind_cooldown: float = 10.0
## Seconds he can't be hurt after rewinding.
@export var rewind_grace_time: float = 0.5
@export var rewind_color: Color = Color(0.6, 0.35, 1.0, 0.7)
## Arriving at the shadow makes an explosion that hurts every enemy around.
@export var rewind_damage: int = 100
@export var rewind_radius: float = 190.0
@export var rewind_explosion_scene: PackedScene = preload("res://Scenes/rewind_explosion.tscn")
## The purple shadow (an AnimatedSprite2D with the same animations).
@export var rewind_shadow: AnimatedSprite2D
## Glowing line from the shadow to the player (with dots flowing along it).
@export var rewind_tether: Line2D
## Flash effect used where he leaves and where he arrives.
@export var flash_scene: PackedScene = preload("res://Scenes/projectile_impact.tscn")

@export_group("UI")
@export var hp_bar: ProgressBar
## Bar behind the HP bar showing the HP a rewind would give back.
@export var recover_bar: ProgressBar
@export var rewind_label: Label

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var sword_hitbox: Area2D = $SwordHitbox
@onready var dash_hitbox: Area2D = $DashHitbox
@onready var dash_particles: CPUParticles2D = $DashParticles
@onready var sword_aura: Node2D = $SwordAura
@onready var slash_arc: Line2D = $SlashArc

var hp: int = 0
var facing: int = 1  # 1 = right, -1 = left
var is_attacking: bool = false
var is_hurt: bool = false  # playing the hit animation
var is_dead: bool = false
## Goes up by 1 on every swing (enemies use it to react once per swing).
var attack_count: int = 0

# Dash
var is_dashing: bool = false
var dash_direction: int = 1
var dash_time_left: float = 0.0
var dash_cooldown_left: float = 0.0
var can_air_dash: bool = true   # only one dash per jump
var afterimage_time_left: float = 0.0
var grace_time_left: float = 0.0  # invulnerable time left (dash or rewind)
var dash_hit_list: Array = []  # enemies already hurt by this dash
var slash_time_left: float = 0.0  # while > 0 the aura rides along the slash

# Rewind
## Snapshots of the last "rewind_time" seconds, oldest first. Each one is a
## Dictionary: time, position, sprite_position, animation, frame, flip, hp.
var history: Array = []
var clock: float = 0.0  # seconds since the game started (for the snapshots)
var rewind_cooldown_left: float = 0.0


func _ready() -> void:
	add_to_group("player")  # so enemies can find him
	if hp_bar == null:
		hp_bar = get_node_or_null("../HUD/HPBar") as ProgressBar
	if recover_bar == null:
		recover_bar = get_node_or_null("../HUD/HPRecoverBar") as ProgressBar
	if rewind_label == null:
		rewind_label = get_node_or_null("../HUD/RewindLabel") as Label
	if rewind_shadow == null:
		rewind_shadow = get_node_or_null("../RewindShadow") as AnimatedSprite2D
	if rewind_tether == null:
		rewind_tether = get_node_or_null("../RewindTether") as Line2D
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

	# Rewind: remember this moment, move the shadow, maybe go back in time
	update_rewind(delta)
	update_sword_aura(delta)

	# Dash
	dash_cooldown_left -= delta
	grace_time_left -= delta
	# A bit see-through while he can't be hurt, so the player can tell
	sprite.self_modulate.a = 0.6 if is_invulnerable() else 1.0
	if is_on_floor():
		can_air_dash = true
	if Input.is_action_just_pressed("dash") and can_dash():
		start_dash()
	if is_dashing:
		update_dash(delta)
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
# Dash
# ---------------------------------------------------------------------------

## He can dash when the cooldown is over, and only once per jump in the air.
func can_dash() -> bool:
	return not is_dashing and dash_cooldown_left <= 0 and (is_on_floor() or can_air_dash)


func start_dash() -> void:
	# Dash where he is pressing, or where he is looking if nothing is pressed
	var input := Input.get_axis("move_left", "move_right")
	dash_direction = facing
	if input != 0:
		dash_direction = 1 if input > 0 else -1
	set_facing(dash_direction)

	is_dashing = true
	dash_time_left = dash_time
	afterimage_time_left = 0.0
	if not is_on_floor():
		can_air_dash = false

	# A dash cancels an attack or a flinch
	is_attacking = false
	is_hurt = false
	play_action("Dash")

	# Stretch quickly in the dash direction, then back to normal
	sprite.scale = Vector2(1.25, 0.85)
	create_tween().tween_property(sprite, "scale", Vector2.ONE, dash_time)

	# Melee dash: hurts enemies and leaves red particles
	dash_hit_list.clear()
	if form == "Melee":
		dash_particles.emitting = true


## Moves him straight sideways, ignoring gravity, and leaves afterimages.
func update_dash(delta: float) -> void:
	velocity = Vector2(dash_direction * dash_speed, 0)
	move_and_slide()

	if form == "Melee":
		damage_dashed_enemies()

	afterimage_time_left -= delta
	if afterimage_time_left <= 0:
		afterimage_time_left = afterimage_interval
		if form == "Melee":
			spawn_afterimage(dash_damage_color)  # red: this dash hurts
		else:
			spawn_afterimage(afterimage_color)

	dash_time_left -= delta
	if dash_time_left <= 0 or is_on_wall():
		end_dash()


## True while nothing can hurt him: during a dash and a moment after it.
func is_invulnerable() -> bool:
	if not dash_invulnerable:
		return false
	return is_dashing or grace_time_left > 0


func end_dash() -> void:
	is_dashing = false
	grace_time_left = dash_grace_time
	dash_cooldown_left = dash_cooldown
	sprite.scale = Vector2.ONE
	dash_particles.emitting = false  # the particles already out fade by themselves


## Melee dash: every enemy he passes through takes dash_damage, but only
## once per dash (dash_hit_list remembers who was already hit).
func damage_dashed_enemies() -> void:
	for body in dash_hitbox.get_overlapping_bodies():
		if dash_hit_list.has(body) or not body.has_method("take_damage"):
			continue
		dash_hit_list.append(body)
		body.call("take_damage", dash_damage)
		spawn_hit_flash(body.global_position + Vector2(0, -40), dash_damage_color)


## A small burst (the projectile impact effect) in the given colour.
func spawn_hit_flash(where: Vector2, color: Color) -> void:
	if flash_scene == null:
		return
	var flash := flash_scene.instantiate() as Node2D
	get_parent().add_child(flash)
	flash.global_position = where
	flash.modulate = color


## A "ghost" copy of the current frame that stays behind and fades out.
func spawn_afterimage(color: Color) -> void:
	var ghost := Sprite2D.new()
	ghost.texture = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	ghost.flip_h = sprite.flip_h
	ghost.global_position = sprite.global_position
	ghost.modulate = color
	get_parent().add_child(ghost)
	get_parent().move_child(ghost, get_index())  # drawn just behind the player

	# Fade out, then delete it
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.25)
	tween.tween_callback(ghost.queue_free)


# ---------------------------------------------------------------------------
# Attack
# ---------------------------------------------------------------------------

func start_attack() -> void:
	is_attacking = true
	attack_count += 1
	play_action("Attack")
	sprite.frame = 0


## The damage is done on one specific frame of the attack animation:
## Melee when the sword is in front, Ranged when the gun fires.
func _on_frame_changed() -> void:
	if not is_playing_action("Attack"):
		return
	if form == "Melee" and sprite.frame == attack_hit_frame:
		show_slash_arc()
		hit_enemies()
	elif form == "Ranged" and sprite.frame == ranged_shoot_frame:
		shoot_bolt()


## Fires an energy bolt straight ahead from the gun barrel.
func shoot_bolt() -> void:
	if ranged_projectile_scene == null:
		push_warning("Player: no ranged_projectile_scene assigned in the Inspector")
		return
	var bolt := ranged_projectile_scene.instantiate() as Node2D
	get_parent().add_child(bolt)
	bolt.global_position = global_position + Vector2(muzzle_offset.x * facing, muzzle_offset.y)
	bolt.call("launch", Vector2(facing, 0), ranged_projectile_speed, ranged_damage)


# ---------------------------------------------------------------------------
# Sword aura (Melee form only)
# ---------------------------------------------------------------------------

## Blue glow and sparkles where the blade is held. They follow the facing
## direction and pulse. Hidden in Ranged form.
## The glow and sparkles stay on the blade:
##   - during the slash: they ride along the slash crescent
##   - during the rest of the attack: they go to the blade of that frame
##   - otherwise: where the blade is held in idle / run poses
## They glide there smoothly, and the sparkles (which stay in the world
## where they were born) leave a trail behind.
func update_sword_aura(delta: float) -> void:
	sword_aura.visible = form == "Melee"
	sword_aura.modulate.a = 0.75 + sin(clock * 8.0) * 0.25

	var target := aura_offset
	if slash_time_left > 0:
		slash_time_left -= delta
		var progress := 1.0 - slash_time_left / slash_time
		target = get_slash_point(progress)
		sword_aura.position = mirror(target)  # follow the slash exactly
		return
	if is_playing_action("Attack") and sprite.frame < attack_blade_offsets.size():
		target = attack_blade_offsets[sprite.frame]

	# Glide towards the target (35% of the way each frame)
	sword_aura.position = sword_aura.position.lerp(mirror(target), 0.35)


## Flips an offset to the side the player is looking at.
func mirror(offset: Vector2) -> Vector2:
	return Vector2(offset.x * facing, offset.y)


## A point on the slash crescent (looking right). progress 0 = start (above
## the head), 1 = end (in front of the legs).
func get_slash_point(progress: float) -> Vector2:
	var angle := lerpf(-1.3, 1.0, progress)
	return Vector2(cos(angle), sin(angle)) * slash_radius


## A glowing blue crescent that sweeps out to the sword's reach when it hits.
## It shows how far the (aura-boosted) sword reaches, and the aura rides along it.
func show_slash_arc() -> void:
	slash_arc.clear_points()
	var steps := 14
	for i in steps + 1:
		slash_arc.add_point(mirror(get_slash_point(float(i) / steps)))

	# Appear, grow a little and fade out
	slash_arc.visible = true
	slash_arc.modulate.a = 1.0
	slash_arc.scale = Vector2(0.75, 0.75)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(slash_arc, "scale", Vector2(1.05, 1.05), slash_time * 0.6)
	tween.tween_property(slash_arc, "modulate:a", 0.0, slash_time)

	slash_time_left = slash_time  # the aura now rides along the crescent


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
	if is_invulnerable():
		return  # dashed through the attack (or just finished dashing)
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
	if is_dashing:
		end_dash()
		grace_time_left = 0.0  # a dash cut short by a hit gives no forgiveness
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
	if is_dashing:
		end_dash()
	is_dead = true
	is_attacking = false
	is_hurt = false
	sword_aura.visible = false
	play_action("Die")


func update_hp_bar() -> void:
	if hp_bar == null:
		return
	hp_bar.max_value = max_hp
	hp_bar.value = hp

	# The lighter bar behind shows the HP a rewind would give back
	# (only while the rewind is ready)
	if recover_bar != null:
		recover_bar.max_value = max_hp
		recover_bar.value = hp
		if can_rewind():
			recover_bar.value = maxi(hp, get_rewind_snapshot()["hp"])


# ---------------------------------------------------------------------------
# Rewind
# ---------------------------------------------------------------------------

## Called every frame: saves this moment, updates the shadow and the HUD,
## and rewinds if C was pressed.
func update_rewind(delta: float) -> void:
	rewind_cooldown_left -= delta
	record_snapshot(delta)
	update_shadow()
	update_hp_bar()
	update_rewind_label()

	if Input.is_action_just_pressed("rewind") and can_rewind():
		rewind()


## Saves what the player looks like right now, and forgets snapshots older
## than "rewind_time" (always keeping the oldest one as the shadow).
func record_snapshot(delta: float) -> void:
	clock += delta
	history.append({
		"time": clock,
		"position": global_position,
		"sprite_position": sprite.global_position,
		"animation": sprite.animation,
		"frame": sprite.frame,
		"flip": sprite.flip_h,
		"hp": hp,
	})
	# history[1] is the second oldest: if it is already "rewind_time" old,
	# the oldest one is too old and can go
	while history.size() > 1 and clock - history[1]["time"] >= rewind_time:
		history.pop_front()


## The moment the shadow shows (about "rewind_time" seconds ago).
func get_rewind_snapshot() -> Dictionary:
	return history[0]


func can_rewind() -> bool:
	return rewind_cooldown_left <= 0 and not history.is_empty() and not is_dead


## The shadow copies the oldest snapshot: same place, animation and frame.
func update_shadow() -> void:
	if rewind_shadow == null or history.is_empty():
		return
	var snapshot := get_rewind_snapshot()
	rewind_shadow.global_position = snapshot["sprite_position"]
	rewind_shadow.animation = snapshot["animation"]
	rewind_shadow.frame = snapshot["frame"]
	rewind_shadow.flip_h = snapshot["flip"]

	# Glows and pulses when ready (its Glow and Sparkles children follow),
	# almost invisible while recharging
	var rewind_ready := can_rewind()
	if rewind_ready:
		rewind_shadow.modulate.a = 0.75 + sin(clock * 6.0) * 0.2
	else:
		rewind_shadow.modulate.a = 0.15
	var sparkles := rewind_shadow.get_node_or_null("Sparkles") as CPUParticles2D
	if sparkles != null:
		sparkles.emitting = rewind_ready

	update_tether(rewind_ready)


## Ekko-style tether: a line from the shadow to the player, with glowing
## dots flowing from the player back to the shadow (where C would take him).
## Only visible while the rewind is ready.
func update_tether(rewind_ready: bool) -> void:
	if rewind_tether == null:
		return
	rewind_tether.visible = rewind_ready
	if not rewind_ready:
		return

	var from := rewind_shadow.global_position  # the shadow
	var to := sprite.global_position           # the player
	rewind_tether.clear_points()
	rewind_tether.add_point(rewind_tether.to_local(from))
	rewind_tether.add_point(rewind_tether.to_local(to))
	rewind_tether.modulate.a = 0.6 + sin(clock * 6.0) * 0.25

	# Each dot travels from the player to the shadow and starts again.
	# They are spread out (1/3 of the way apart) so they look like a flow.
	var dots := rewind_tether.get_children()
	for i in dots.size():
		var dot := dots[i] as Node2D
		var progress := fmod(clock * 0.8 + float(i) / dots.size(), 1.0)
		dot.global_position = to.lerp(from, progress)


func update_rewind_label() -> void:
	if rewind_label == null:
		return
	var other_form := "RANGED" if form == "Melee" else "MELEE"
	if can_rewind():
		rewind_label.text = "[C] REWIND  >  " + other_form
		rewind_label.modulate.a = 1.0
	else:
		rewind_label.text = "[C] REWIND  %.1fs" % maxf(rewind_cooldown_left, 0.0)
		rewind_label.modulate.a = 0.5


## Teleports back to the shadow, gives back the HP lost since then and
## switches between Melee and Ranged.
func rewind() -> void:
	var snapshot := get_rewind_snapshot()

	# Effects where he leaves
	spawn_afterimage(rewind_color)
	spawn_flash(global_position)

	# Back in time
	if is_dashing:
		end_dash()
	global_position = snapshot["position"]
	velocity = Vector2.ZERO
	is_attacking = false
	is_hurt = false
	hp = maxi(hp, snapshot["hp"])

	# Switch form
	if form == "Melee":
		form = "Ranged"
	else:
		form = "Melee"
	play_action("Idle")

	# Arrival: an explosion that hurts every enemy around the shadow
	rewind_explosion(snapshot["sprite_position"])

	# Purple glow and a small "pop" on the player
	sprite.modulate = Color(1.6, 1.2, 2.2)
	create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.4)
	sprite.scale = Vector2(0.6, 1.4)
	create_tween().tween_property(sprite, "scale", Vector2.ONE, 0.2)

	grace_time_left = rewind_grace_time  # can't be hurt for a moment
	rewind_cooldown_left = rewind_cooldown
	clear_rewind_history()  # the shadow starts again from here
	update_hp_bar()


## Deals rewind_damage to every enemy closer than rewind_radius to "centre"
## and shows the explosion effect (its ring grows to that same radius).
func rewind_explosion(centre: Vector2) -> void:
	# Ground enemies are in the "enemies" group, flying ones in "flying_enemies"
	var targets := get_tree().get_nodes_in_group("enemies")
	targets.append_array(get_tree().get_nodes_in_group("flying_enemies"))
	for enemy in targets:
		# Enemies waiting in a spawner's pool are hidden: skip them
		if not enemy.visible or not enemy.has_method("take_damage"):
			continue
		# Measure to the middle of the body (ground enemies' origin is the feet)
		var body_position: Vector2 = enemy.global_position
		if enemy.has_method("get_body_centre"):
			body_position = enemy.call("get_body_centre")
		if centre.distance_to(body_position) <= rewind_radius:
			enemy.call("take_damage", rewind_damage)

	if rewind_explosion_scene != null:
		var explosion := rewind_explosion_scene.instantiate() as Node2D
		explosion.set("radius", rewind_radius)  # before add_child, so _ready uses it
		get_parent().add_child(explosion)
		explosion.global_position = centre


## Forgets the past (the shadow appears where the player is now).
## The coliseum also calls this when it moves the player to a new map.
func clear_rewind_history() -> void:
	history.clear()


func spawn_flash(where: Vector2) -> void:
	if flash_scene == null:
		return
	var flash := flash_scene.instantiate() as Node2D
	get_parent().add_child(flash)
	flash.global_position = where
	flash.modulate = rewind_color
	flash.scale = Vector2(2.5, 2.5)


# Debug key to test the HP bar
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F4:
		take_damage(100)
