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
## POWER-UPS (picked up from the map): Magic shield (blocks 2 hits), First
## aid (+25% HP), Piercing shots (Ranged, 10 s) and Blood hunt (Melee, 10 s:
## +50% attack speed and heals 75% of the damage done).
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
## Enemy shots this close (pixels) to the sword hitbox are parried (sent back).
@export var parry_reach: float = 95.0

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
## Damage of each bolt to each enemy. A bolt goes through the first 2
## enemies it touches and breaks on the 2nd ("max_hits" in player_bolt.tscn).
@export var ranged_damage: int = 50
@export var ranged_projectile_speed: float = 750.0
## Frame of "Ranged_Attack" where the gun fires (the muzzle flash).
@export var ranged_shoot_frame: int = 2
## Where the gun barrel is, from the player's centre (when looking right).
@export var muzzle_offset: Vector2 = Vector2(60, -19)

@export_group("Duel balance")
@export var duel_max_hp: int = 100
@export var duel_sword_damage: int = 20
@export var duel_sword_attack_interval: float = 1.0
@export var duel_sword_hitbox_size: Vector2 = Vector2(64.0, 76.0)
@export var duel_sword_hitbox_offset: float = 38.0
@export var duel_gun_damage: int = 10
@export var duel_gun_fire_interval: float = 0.4
@export var duel_gun_animation_speed: float = 1.8
@export var duel_block_max_energy: float = 2.0
@export var duel_block_recharge_rate: float = 0.8
@export var duel_block_recharge_delay: float = 0.6
@export var duel_block_reach: float = 95.0
@export var duel_sword_recovery: float = 0.35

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

@export_group("Power-ups")
## Magic shield: how many hits it blocks.
@export var shield_max_hits: int = 2
## After the shield blocks a hit he can't be hurt for this long, so the next
## stack isn't lost to the same attack (like the 2 slashes of an Adrian).
@export var shield_grace_time: float = 0.6
## First aid: part of max HP it heals (0.25 = 25%). Never above max HP.
@export var first_aid_heal: float = 0.25
## Seconds that Piercing shots and Blood hunt last.
@export var buff_duration: float = 10.0
## Blood hunt: part of the melee damage done that comes back as HP.
@export var blood_hunt_heal: float = 0.75
## Blood hunt: Melee attacks play this many times faster (1.5 = +50%).
@export var blood_hunt_attack_speed: float = 1.5
@export var blood_hunt_color: Color = Color(1.0, 0.25, 0.3, 0.6)
## Explosive hits: enemies this close (pixels) to the one hit also get hurt.
@export var explosive_radius: float = 110.0
## Explosive hits: part of the hit's damage the enemies around take (0.5 = 50%).
@export var explosive_damage_fraction: float = 0.5
## Explosive hits: colour of the explosion.
@export var explosive_color: Color = Color(1.5, 0.9, 0.45, 0.9)

@export_group("Co-op")
@export var player_id: int = 1
@export var tint: Color = Color.WHITE
@export var revive_radius: float = 110.0
@export var revive_time: float = 2.0
@export var revive_hp_fraction: float = 0.4

@export_group("UI")
@export var hp_bar: ProgressBar

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var sword_hitbox: Area2D = $SwordHitbox
@onready var sword_hitbox_shape: CollisionShape2D = $SwordHitbox/CollisionShape2D
@onready var dash_hitbox: Area2D = $DashHitbox
@onready var dash_particles: CPUParticles2D = $DashParticles
@onready var sword_aura: Node2D = $SwordAura
@onready var slash_arc: Line2D = $SlashArc
@onready var shield_bubble: Sprite2D = $ShieldBubble

var hp: int = 0
var facing: int = 1  # 1 = right, -1 = left
var is_attacking: bool = false
var is_hurt: bool = false  # playing the hit animation
var is_dead: bool = false
## Goes up by 1 on every swing (enemies use it to react once per swing).
var attack_count: int = 0
var duel_sword_attack_cooldown_left: float = 0.0
var duel_gun_cooldown_left: float = 0.0
var sword_block_energy: float = 2.0
var sword_block_recharge_delay_left: float = 0.0
var sword_block_recovery_left: float = 0.0
var is_sword_blocking: bool = false
var duel_sword_shape_configured: bool = false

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

# Power-ups
var shield_hits: int = 0            # hits the Magic shield can still block
var shield_grace_left: float = 0.0   # can't be hurt right after a block
var piercing_time_left: float = 0.0  # Piercing shots buff
var blood_hunt_time_left: float = 0.0  # Blood hunt buff
var explosive_time_left: float = 0.0  # Explosive hits buff
var explosive_bar: ProgressBar = null
var shield_bar: ProgressBar = null
var piercing_bar: ProgressBar = null
var blood_hunt_bar: ProgressBar = null
var revive_progress: float = 0.0
var revive_label: Label = null
var name_label: Label = null
var aura_glow_color := Color.WHITE  # the sword aura's own colour (saved at start)
var aura_sparkle_colors: Gradient = null
var blood_sparkle_colors: Gradient = null

# Rewind
## Snapshots of the last "rewind_time" seconds, oldest first. Each one is a
## Dictionary: time, position, sprite_position, animation, frame, flip, hp.
var history: Array = []
var clock: float = 0.0  # seconds since the game started (for the snapshots)
var rewind_cooldown_left: float = 0.0


func _ready() -> void:
	add_to_group("player")  # so enemies can find him
	Players.setup_inputs()
	if hp_bar == null:
		hp_bar = get_node_or_null("../HUD/HPBar") as ProgressBar
	if rewind_shadow == null:
		rewind_shadow = get_node_or_null("../RewindShadow") as AnimatedSprite2D
	if rewind_tether == null:
		rewind_tether = get_node_or_null("../RewindTether") as Line2D
	if shield_bar == null:
		shield_bar = get_node_or_null("../HUD/Buffs/ShieldRow/Bar") as ProgressBar
	if piercing_bar == null:
		piercing_bar = get_node_or_null("../HUD/Buffs/PiercingRow/Bar") as ProgressBar
	if blood_hunt_bar == null:
		blood_hunt_bar = get_node_or_null("../HUD/Buffs/BloodHuntRow/Bar") as ProgressBar
	if explosive_bar == null:
		explosive_bar = get_node_or_null("../HUD/Buffs/ExplosiveRow/Bar") as ProgressBar
	prepare_aura_colors()
	sprite.self_modulate = tint
	create_labels()
	hp = max_hp
	update_hp_bar()

	sprite.animation_finished.connect(_on_animation_finished)
	sprite.frame_changed.connect(_on_frame_changed)


func _physics_process(delta: float) -> void:
	update_pad()
	# Gravity (uses the project gravity, 980 by default)
	if not is_on_floor():
		velocity += get_gravity() * delta

	if is_dead:
		velocity.x = 0
		move_and_slide()
		if not Players.duel_mode:
			update_revive(delta)
		return

	# Rewind: remember this moment, move the shadow, maybe go back in time
	update_rewind(delta)
	update_sword_aura(delta)
	update_power_ups(delta)
	duel_sword_attack_cooldown_left = maxf(duel_sword_attack_cooldown_left - delta, 0.0)
	duel_gun_cooldown_left = maxf(duel_gun_cooldown_left - delta, 0.0)
	sword_block_recovery_left = maxf(sword_block_recovery_left - delta, 0.0)
	is_sword_blocking = Players.duel_mode and form == "Melee" and is_attacking
	if is_sword_blocking:
		parry_shots()

	# Dash
	dash_cooldown_left -= delta
	grace_time_left -= delta
	# A bit see-through while he can't be hurt, so the player can tell
	sprite.self_modulate.a = 0.6 if is_invulnerable() else 1.0
	if is_on_floor():
		can_air_dash = true
	if just_pressed("dash") and can_dash():
		start_dash()
	if is_dashing:
		update_dash(delta)
		return

	# Jump
	if just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity
	if just_released("jump") and velocity.y < 0:
		velocity.y *= jump_cut

	# Attack (not while recovering from a hit)
	if Players.duel_mode and form == "Ranged":
		if is_pressed("attack") and not is_attacking and not is_hurt and duel_gun_cooldown_left <= 0.0:
			start_attack()
	elif just_pressed("attack") and not is_attacking and not is_hurt \
			and (not Players.duel_mode or duel_sword_attack_cooldown_left <= 0.0):
		start_attack()

	# Left / right
	var direction := move_axis()
	velocity.x = direction * speed

	# Turn around (not in the middle of a swing)
	if direction != 0 and not is_attacking:
		set_facing(1 if direction > 0 else -1)

	move_and_slide()
	update_animation(direction)


# ---------------------------------------------------------------------------
# Animation
# ---------------------------------------------------------------------------

var pad_now: Dictionary = {}
var pad_before: Dictionary = {}


## Each player plays with the keyboard or a gamepad, as chosen in the menu
## (Players.uses_keyboard / Players.pad_for). Alone, P1 can use both.
func update_pad() -> void:
	pad_before = pad_now.duplicate()
	var device := Players.pad_for(player_id)
	for key in Players.CONTROL_ACTIONS:
		pad_now[key] = device >= 0 and Input.is_joy_button_pressed(device, Players.gamepad_button_for(player_id, key))


func just_pressed(action: String) -> bool:
	var key := Players.uses_keyboard(player_id) and Input.is_action_just_pressed(act(action))
	return key or (pad_now.get(action, false) and not pad_before.get(action, false))


func just_released(action: String) -> bool:
	var key := Players.uses_keyboard(player_id) and Input.is_action_just_released(act(action))
	return key or (pad_before.get(action, false) and not pad_now.get(action, false))


func is_pressed(action: String) -> bool:
	var key := Players.uses_keyboard(player_id) and Input.is_action_pressed(act(action))
	return key or bool(pad_now.get(action, false))


func move_axis() -> float:
	var value := 0.0
	if Players.uses_keyboard(player_id):
		value = Input.get_axis(act("move_left"), act("move_right"))
		if value != 0.0:
			return value
	var device := Players.pad_for(player_id)
	if device < 0:
		return 0.0
	value = Input.get_joy_axis(device, JOY_AXIS_LEFT_X)
	if absf(value) > 0.3:
		return signf(value)
	if Input.is_joy_button_pressed(device, Players.gamepad_button_for(player_id, "move_left")):
		return -1.0
	if Input.is_joy_button_pressed(device, Players.gamepad_button_for(player_id, "move_right")):
		return 1.0
	return 0.0


func act(action: String) -> StringName:
	return Players.action_for(player_id, action)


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


func configure_duel_combat() -> void:
	var duel_damage_scale := Difficulty.duel_damage_multiplier()
	max_hp = maxi(int(round(duel_max_hp * Difficulty.duel_hp_multiplier())), 1)
	attack_damage = maxi(int(round(duel_sword_damage * duel_damage_scale)), 1)
	ranged_damage = maxi(int(round(duel_gun_damage * duel_damage_scale)), 1)
	hitbox_offset = duel_sword_hitbox_offset
	slash_radius = duel_sword_hitbox_offset + duel_sword_hitbox_size.x * 0.5
	if not duel_sword_shape_configured and sword_hitbox_shape != null \
			and sword_hitbox_shape.shape is RectangleShape2D:
		sword_hitbox_shape.shape = sword_hitbox_shape.shape.duplicate()
		(sword_hitbox_shape.shape as RectangleShape2D).size = duel_sword_hitbox_size
		duel_sword_shape_configured = true
	set_facing(facing)
	sword_block_energy = duel_block_max_energy
	is_sword_blocking = false
	duel_sword_attack_cooldown_left = 0.0
	duel_gun_cooldown_left = 0.0
	sword_block_recovery_left = 0.0
	sword_block_recharge_delay_left = 0.0


func update_sword_block(delta: float) -> void:
	var was_blocking := is_sword_blocking
	var wants_block := is_pressed("block")
	var can_block := Players.duel_mode and form == "Melee" and wants_block \
			and not is_attacking and not is_hurt and not is_dashing and not is_dead \
			and sword_block_recovery_left <= 0.0 and sword_block_energy > 0.0
	if can_block:
		is_sword_blocking = true
		sword_block_energy = maxf(sword_block_energy - delta, 0.0)
		sword_block_recharge_delay_left = duel_block_recharge_delay
		parry_shots()
		if sword_block_energy <= 0.0:
			is_sword_blocking = false
	else:
		is_sword_blocking = false
		if was_blocking:
			sword_block_recharge_delay_left = duel_block_recharge_delay
		if not wants_block and Players.duel_mode:
			sword_block_recharge_delay_left = maxf(sword_block_recharge_delay_left - delta, 0.0)
			if sword_block_recharge_delay_left <= 0.0:
				sword_block_energy = minf(sword_block_energy + duel_block_recharge_rate * delta, duel_block_max_energy)


func _on_animation_finished() -> void:
	if is_playing_action("Attack"):
		is_attacking = false
		sprite.speed_scale = 1.0
		if Players.duel_mode and form == "Melee":
			sword_block_recovery_left = duel_sword_recovery
	elif is_playing_action("Hit"):
		is_hurt = false
	elif is_playing_action("Die"):
		# Wait a moment and restart the level
		await get_tree().create_timer(1.5, false).timeout  # waits while paused
		if not is_inside_tree():
			return
		if Players.all_dead(get_tree()) and not Players.duel_mode:
			get_tree().reload_current_scene()


# ---------------------------------------------------------------------------
# Dash
# ---------------------------------------------------------------------------

## He can dash when the cooldown is over, and only once per jump in the air.
func can_dash() -> bool:
	return not is_dashing and dash_cooldown_left <= 0 and (is_on_floor() or can_air_dash)


func start_dash() -> void:
	# Dash where he is pressing, or where he is looking if nothing is pressed
	var input := move_axis()
	dash_direction = facing
	if input != 0:
		dash_direction = 1 if input > 0 else -1
	set_facing(dash_direction)

	is_dashing = true
	is_sword_blocking = false
	dash_time_left = dash_time
	afterimage_time_left = 0.0
	if not is_on_floor():
		can_air_dash = false

	# A dash cancels an attack or a flinch
	is_attacking = false
	is_hurt = false
	play_action("Dash")
	Audio.play("dash")

	# Stretch quickly in the dash direction, then back to normal
	sprite.scale = Vector2(1.25, 0.85)
	create_tween().tween_property(sprite, "scale", Vector2.ONE, dash_time)

	# Melee dash: hurts enemies and leaves red particles
	dash_hit_list.clear()
	if form == "Melee" and not Players.duel_mode:
		dash_particles.emitting = true


## Moves him straight sideways, ignoring gravity, and leaves afterimages.
func update_dash(delta: float) -> void:
	velocity = Vector2(dash_direction * dash_speed, 0)
	move_and_slide()

	if form == "Melee" and not Players.duel_mode:
		damage_dashed_enemies()

	afterimage_time_left -= delta
	if afterimage_time_left <= 0:
		afterimage_time_left = afterimage_interval
		if form == "Melee" and not Players.duel_mode:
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
		if not Coliseum.reaches(self, global_position, body):
			continue  # behind a wall (not added to the list: it can still be hit)
		dash_hit_list.append(body)
		if body.get("is_dead"):
			continue
		if body is Player and (not Players.duel_mode or body.player_id == player_id):
			continue
		if not body is Player and Players.duel_mode:
			continue
		Players.last_hitter = player_id
		Players.last_hit_melee = true
		body.call("take_damage", dash_damage)
		blood_hunt_lifesteal(dash_damage)  # the Melee dash is melee damage too
		explosive_hit(body, dash_damage)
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
	if Players.duel_mode:
		if form == "Melee":
			duel_sword_attack_cooldown_left = duel_sword_attack_interval
			sword_block_recovery_left = duel_sword_recovery
			is_sword_blocking = false
		else:
			duel_gun_cooldown_left = duel_gun_fire_interval
			sprite.speed_scale = duel_gun_animation_speed
	is_attacking = true
	attack_count += 1
	play_action("Attack")
	sprite.frame = 0
	if form == "Melee":
		Audio.play("sword_swing")  # Ranged makes its sound when the gun fires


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
	bolt.set("owner_id", player_id)
	if Players.duel_mode:
		bolt.set("collision_mask", 6)
		bolt.add_to_group("parryable")
		bolt.add_to_group("player_projectiles")
	var shot_damage := ranged_damage
	if Players.duel_mode and piercing_time_left > 0.0:
		shot_damage *= 2
	bolt.call("launch", Vector2(facing, 0), ranged_projectile_speed, shot_damage)
	Audio.play("bolt_shoot")
	if piercing_time_left > 0:
		bolt.set("max_hits", 999)  # Piercing shots: goes through every enemy
	if explosive_time_left > 0:
		bolt.set("shooter", self)  # Explosive hits: the bolt calls explosive_hit()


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
		if body is Player and (not Players.duel_mode or body.player_id == player_id):
			continue
		if not body is Player and Players.duel_mode:
			continue
		# Any living enemy with a take_damage(amount) function gets hit
		if body.has_method("take_damage") and not body.get("is_dead") \
				and Coliseum.reaches(self, global_position, body):
			Players.last_hitter = player_id
			Players.last_hit_melee = true
			body.call("take_damage", attack_damage)
			blood_hunt_lifesteal(attack_damage)
			explosive_hit(body, attack_damage)
			Audio.play("sword_hit")  # limited in Audio, so many hits = one clang
	if not Players.duel_mode:
		parry_shots()


## Enemy shots that can be hit back with the sword (the Rail Sniper's slug):
## the swing sends the ones close to the sword back at the enemies.
func parry_shots() -> void:
	for shot in get_tree().get_nodes_in_group("parryable"):
		if not Players.duel_mode:
			if shot.has_method("parry") and shot.global_position.distance_to(sword_hitbox.global_position) <= parry_reach:
				shot.call("parry", self)
		elif shot.global_position.distance_to(sword_hitbox.global_position) <= duel_block_reach:
			try_block_projectile(shot)


func try_block_projectile(projectile: Node2D, on_contact: bool = false) -> bool:
	if not is_instance_valid(projectile) or not projectile.has_method("parry"):
		return false
	if not is_sword_blocking:
		if not Players.duel_mode or form != "Melee" or not is_pressed("block") \
				or is_attacking or is_hurt or is_dashing or is_dead \
				or sword_block_recovery_left > 0.0 or sword_block_energy <= 0.0:
			return false
		is_sword_blocking = true
	if projectile.is_in_group("player_projectiles") and int(projectile.get("owner_id")) == player_id:
		return false
	# Apply the front-facing check to both proximity checks and collision
	# callbacks; otherwise a projectile arriving from behind could be reflected
	# only because its collision signal bypassed the directional check.
	var relative_x := projectile.global_position.x - global_position.x
	if relative_x * facing < 0.0:
		return false
	if not on_contact and projectile.global_position.distance_to(sword_hitbox.global_position) > duel_block_reach:
		return false
	projectile.call("parry", self)
	return true


# ---------------------------------------------------------------------------
# Health
# ---------------------------------------------------------------------------

func take_damage(amount: int) -> void:
	if is_dead:
		return
	# Phase difficulty scales incoming damage during the monster run only.
	# Duel mode reuses the RunManager node (and its phase_index), but its
	# players must receive the configured duel weapon damage unchanged.
	var run := get_tree().get_first_node_in_group("run")
	if not Players.duel_mode and run != null and run.has_method("get_early_phase_incoming_damage_multiplier"):
		amount = int(ceil(float(amount) * run.call("get_early_phase_incoming_damage_multiplier")))
	# Keep the enemy-mode difficulty scaling from the updated difficulty system.
	# Duels use their own health and outgoing-damage scaling instead.
	if not Players.duel_mode:
		amount = maxi(1, roundi(amount * Difficulty.damage_taken()))
	if is_invulnerable():
		return  # dashed through the attack (or just finished dashing)
	if shield_grace_left > 0:
		return  # the shield just blocked a hit: forgiveness
	if shield_hits > 0:
		block_with_shield()
		return
	hp = maxi(hp - amount, 0)
	update_hp_bar()

	# Quick red flash
	sprite.modulate = Color(1, 0.4, 0.4)
	create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.25)

	if hp == 0:
		die()
	else:
		Audio.play("player_hurt")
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
	Audio.play("player_death")
	is_attacking = false
	is_hurt = false
	sword_aura.visible = false
	play_action("Die")


func create_labels() -> void:
	revive_label = Label.new()
	revive_label.position = Vector2(-40, -120)
	revive_label.add_theme_font_size_override("font_size", 20)
	revive_label.add_theme_color_override("font_color", Color(0.5, 1.0, 0.6))
	revive_label.add_theme_color_override("font_outline_color", Color.BLACK)
	revive_label.add_theme_constant_override("outline_size", 4)
	revive_label.visible = false
	add_child(revive_label)
	if Players.count < 2:
		return
	name_label = Label.new()
	name_label.text = Players.name_of(player_id)
	name_label.position = Vector2(-14, -105)
	name_label.add_theme_font_size_override("font_size", 18)
	name_label.add_theme_color_override("font_color", tint.lightened(0.3))
	name_label.add_theme_color_override("font_outline_color", Color.BLACK)
	name_label.add_theme_constant_override("outline_size", 4)
	add_child(name_label)


func refresh_name() -> void:
	if name_label != null:
		name_label.text = Players.name_of(player_id)


func update_revive(delta: float) -> void:
	var helped := false
	for ally in Players.alive(get_tree()):
		if ally.global_position.distance_to(global_position) <= revive_radius:
			helped = true
	if helped:
		revive_progress += delta
	else:
		revive_progress = maxf(revive_progress - delta, 0.0)
	revive_label.visible = revive_progress > 0.0
	revive_label.text = "REVIVE %d%%" % int(minf(revive_progress / revive_time, 1.0) * 100.0)
	if revive_progress >= revive_time:
		revive()


func revive() -> void:
	is_dead = false
	revive_progress = 0.0
	revive_label.visible = false
	is_attacking = false
	is_hurt = false
	velocity = Vector2.ZERO
	hp = maxi(int(max_hp * revive_hp_fraction), 1)
	grace_time_left = 1.5
	play_action("Idle")
	Audio.play("powerup")
	spawn_hit_flash(sprite.global_position, Color(0.4, 1.0, 0.5, 0.8))
	clear_rewind_history()
	update_hp_bar()


func update_hp_bar() -> void:
	if hp_bar == null:
		return
	hp_bar.max_value = max_hp
	hp_bar.value = hp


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

	if just_pressed("rewind") and can_rewind():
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


## Teleports back to the shadow, gives back the HP lost since then and
## switches between Melee and Ranged.
func rewind() -> void:
	var snapshot := get_rewind_snapshot()

	# Effects where he leaves
	spawn_afterimage(rewind_color)
	Audio.play("rewind")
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


# ---------------------------------------------------------------------------
# Power-ups (picked up from the map, see power_up.gd)
# ---------------------------------------------------------------------------

## Called by a power-up when the player touches it.
## There is no cooldown: picking another one just refills it.
func apply_power_up(kind: String) -> void:
	Audio.play("powerup")
	match kind:
		"shield":
			shield_hits = 1 if Players.duel_mode else shield_max_hits
		"first_aid":
			var heal_amount := int(max_hp * first_aid_heal)
			heal(heal_amount)  # heal() never goes above max HP
			spawn_hit_flash(sprite.global_position, Color(0.4, 1.0, 0.5, 0.8))
		"piercing":
			piercing_time_left = buff_duration
		"blood_hunt":
			blood_hunt_time_left = buff_duration
		"explosive":
			explosive_time_left = buff_duration


## Called every frame: counts the buffs down and updates their looks.
func update_power_ups(delta: float) -> void:
	shield_grace_left -= delta
	piercing_time_left = maxf(piercing_time_left - delta, 0.0)
	blood_hunt_time_left = maxf(blood_hunt_time_left - delta, 0.0)
	explosive_time_left = maxf(explosive_time_left - delta, 0.0)

	# Shield bubble: strong with 2 hits, weaker with 1, flickers after a block
	shield_bubble.visible = shield_hits > 0
	if shield_hits > 0:
		var strength := 0.9 if shield_hits >= shield_max_hits else 0.45
		shield_bubble.modulate.a = strength + sin(clock * 5.0) * 0.1
		if shield_grace_left > 0 and int(clock * 20.0) % 2 == 0:
			shield_bubble.modulate.a *= 0.3

	# Blood hunt: faster Melee attacks (the attack animation plays faster, and
	# the damage happens on one of its frames, so the hits come faster too)
	if blood_hunt_time_left > 0 and form == "Melee" and is_playing_action("Attack"):
		sprite.speed_scale = blood_hunt_attack_speed
	elif Players.duel_mode and form == "Ranged" and is_attacking:
		sprite.speed_scale = duel_gun_animation_speed
	else:
		sprite.speed_scale = 1.0

	# Blood hunt turns the sword aura red
	var glow := sword_aura.get_node("Glow") as Sprite2D
	var sparkles := sword_aura.get_node("Sparkles") as CPUParticles2D
	if Players.duel_mode and form == "Melee" and is_sword_blocking:
		sword_aura.modulate = Color(1.0, 0.78, 0.32, 0.8 + sin(clock * 10.0) * 0.2)
	else:
		sword_aura.modulate = Color(1.0, 1.0, 1.0, 0.75 + sin(clock * 8.0) * 0.25)
	if blood_hunt_time_left > 0:
		glow.modulate = blood_hunt_color
		sparkles.color_ramp = blood_sparkle_colors
	else:
		glow.modulate = aura_glow_color
		sparkles.color_ramp = aura_sparkle_colors

	update_buff_hud()


## The Magic shield takes the hit instead of the player.
func block_with_shield() -> void:
	shield_hits -= 1
	shield_grace_left = shield_grace_time  # forgiveness for the next hit
	Audio.play("shield_block")
	spawn_hit_flash(sprite.global_position, Color(0.4, 0.7, 1.0, 0.9))
	# The bubble "pops" a little
	shield_bubble.scale = Vector2(1.45, 1.55)
	create_tween().tween_property(shield_bubble, "scale", Vector2(1.15, 1.25), 0.2)


## Blood hunt: heals part of the melee damage he just did.
func blood_hunt_lifesteal(damage_done: int) -> void:
	if blood_hunt_time_left > 0:
		var heal_amount := maxi(int(damage_done * blood_hunt_heal), 1) if Players.duel_mode else int(damage_done * blood_hunt_heal)
		heal(heal_amount)


## Explosive hits: when an attack hits "target", it explodes. Every other
## enemy within explosive_radius takes part of the damage. Called by the
## sword, the dash and the bolt (through its "shooter").
func explosive_hit(target: Node2D, damage: int) -> void:
	if explosive_time_left <= 0 or not is_instance_valid(target):
		return
	if Players.duel_mode:
		if target is Player and target != self and not target.is_dead:
			target.take_damage(maxi(int(damage * explosive_damage_fraction), 1))
		Audio.play("explosion")
		if rewind_explosion_scene != null:
			var duel_effect := rewind_explosion_scene.instantiate() as Node2D
			duel_effect.set("radius", explosive_radius)
			duel_effect.modulate = explosive_color
			get_parent().add_child(duel_effect)
			duel_effect.global_position = target.global_position
		return
	var centre := target.global_position
	if target.has_method("get_body_centre"):
		centre = target.call("get_body_centre")
	var splash := maxi(int(damage * explosive_damage_fraction), 1)

	# Ground enemies are in "enemies", flying ones (and bosses) in "flying_enemies"
	var others := get_tree().get_nodes_in_group("enemies")
	others.append_array(get_tree().get_nodes_in_group("flying_enemies"))
	for enemy in others:
		if enemy == target or not enemy.visible or enemy.get("is_dead"):
			continue  # pooled enemies are hidden
		if not enemy.has_method("take_damage"):
			continue
		var body_position: Vector2 = enemy.global_position
		if enemy.has_method("get_body_centre"):
			body_position = enemy.call("get_body_centre")
		if centre.distance_to(body_position) <= explosive_radius and Coliseum.reaches(self, centre, enemy):
			Players.last_hitter = player_id
			enemy.call("take_damage", splash)

	# Looks: the rewind explosion, smaller and orange (its ring shows the area)
	Audio.play("explosion")  # limited in Audio, so fast hits don't stack
	if rewind_explosion_scene != null:
		var explosion := rewind_explosion_scene.instantiate() as Node2D
		explosion.set("radius", explosive_radius)
		explosion.modulate = explosive_color
		get_parent().add_child(explosion)
		explosion.global_position = centre


## Saves the sword aura's colours, and makes the red ones for Blood hunt.
func prepare_aura_colors() -> void:
	aura_glow_color = (sword_aura.get_node("Glow") as Sprite2D).modulate
	aura_sparkle_colors = (sword_aura.get_node("Sparkles") as CPUParticles2D).color_ramp
	blood_sparkle_colors = Gradient.new()
	blood_sparkle_colors.colors = PackedColorArray([Color(1, 0.85, 0.85, 1), Color(1, 0.1, 0.15, 0)])


## Rows under the HP bar: an icon and a bar for each active power-up.
## The shield bar shows the hits left; the others, the time left.
## A row is dimmed when the current form can't use it
## (Piercing = Ranged, Blood hunt = Melee).
func update_buff_hud() -> void:
	update_buff_bar(shield_bar, shield_hits, shield_max_hits, true)
	update_buff_bar(piercing_bar, piercing_time_left, buff_duration, form == "Ranged")
	update_buff_bar(blood_hunt_bar, blood_hunt_time_left, buff_duration, form == "Melee")
	update_buff_bar(explosive_bar, explosive_time_left, buff_duration, true)


func update_buff_bar(bar: ProgressBar, value: float, max_value: float, useful: bool) -> void:
	if bar == null:
		return
	var row := bar.get_parent() as Control  # the icon + bar row
	row.visible = value > 0
	row.modulate.a = 1.0 if useful else 0.4
	bar.max_value = max_value
	bar.value = value


## Deals rewind_damage to every enemy closer than rewind_radius to "centre"
## and shows the explosion effect (its ring grows to that same radius).
func rewind_explosion(centre: Vector2) -> void:
	Audio.play("explosion")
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
		if centre.distance_to(body_position) <= rewind_radius and Coliseum.reaches(self, centre, enemy):
			Players.last_hitter = player_id
			Players.last_hit_melee = false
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
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F4 and player_id == 1 and OS.is_debug_build():
		take_damage(100)
