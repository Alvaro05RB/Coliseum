extends Node2D
## Enemy spawner with an object pool.
##
## Instead of creating and deleting enemies all the time (slow), the spawner
## keeps the enemies it created and reuses them:
##   - spawn:   take a free enemy from the pool (or create one if the pool
##              isn't full yet), place it here and turn it on.
##   - release: turn the enemy off and give it back to the pool.
## A turned-off enemy is hidden and stops processing and colliding.
##
## Summoning: before an enemy appears, a summon effect (beam + particles)
## plays for "summon_time" seconds, so the player can see it coming.
##
## The coliseum moves spawners around during the game. A spawner that is
## being removed "retires": it stops summoning, and deletes itself once every
## enemy it summoned is gone (so no enemy disappears in the middle of a fight).

## Enemies this spawner can create (one is picked at random each time).
## Only used without a RunManager: normally the current phase decides
## (RunManager.get_enemy_pool).
@export var enemy_scenes: Array[PackedScene] = []
## Air spawners summon the phase's air enemies, the rest its ground enemies.
@export var is_air: bool = false
## Max enemies of EACH type this spawner creates (grows if max alive grows).
@export var pool_size: int = 3
## Max enemies from this spawner alive at the same time (at the start of
## the run: the RunManager adds more as time passes).
@export var max_alive: int = 2
## Seconds between spawns (at the start: it gets shorter as time passes).
@export var spawn_interval: float = 4.0
## Turn spawning on/off (difficulty can control this later).
@export var spawning: bool = true

@export_group("Summon effect")
@export var summon_effect_scene: PackedScene = preload("res://Scenes/spawn_effect.tscn")
## Seconds between the effect starting and the enemy appearing.
@export var summon_time: float = 0.6
## Where the effect is drawn, from the spawner (ground spawners are on the
## floor, so their effect goes up a bit to cover the enemy's body).
@export var effect_offset: Vector2 = Vector2.ZERO

@onready var spawn_timer: Timer = $SpawnTimer
@onready var enemies: Node2D = $Enemies

var free_enemies: Array = []    # in the pool, waiting to be used
var active_enemies: Array = []  # currently in the arena
var created_count: Dictionary = {}  # PackedScene -> how many were created

## Grid cell of this spawner (set by the coliseum).
var cell := Vector2i(-1, -1)
var is_summoning: bool = false
var retiring: bool = false


func _ready() -> void:
	spawn_timer.wait_time = spawn_interval
	spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	# Small random delay so all spawners don't fire at the same moment
	spawn_timer.start(randf_range(0.5, spawn_interval))


func _on_spawn_timer_timeout() -> void:
	spawn_timer.start(get_current_interval())
	if spawning and not retiring and not is_summoning and has_room():
		var scene := pick_available_scene()
		if scene != null:  # nothing can come out: no summon effect either
			summon(scene)


## Seconds between summons right now: shorter the longer the run lasts
## (the RunManager, in the "run" group, decides how much).
func get_current_interval() -> float:
	if not is_inside_tree():
		return spawn_interval
	var run := get_tree().get_first_node_in_group("run")
	if run == null:
		return spawn_interval
	return spawn_interval / run.call("get_spawn_speed")


## Enemies this spawner may have alive right now: more the longer the run lasts.
func get_current_max_alive() -> int:
	if not is_inside_tree():
		return max_alive
	var run := get_tree().get_first_node_in_group("run")
	if run == null:
		return max_alive
	return max_alive + run.call("get_extra_enemies")


## True if another enemy can be summoned now.
func has_room() -> bool:
	if get_pool().is_empty() or not run_allows_spawning():
		return false  # e.g. no new enemies until the boss is dead
	if active_enemies.size() >= get_current_max_alive():
		return false
	# The whole arena also has a limit (all spawners together)
	var run := get_run()
	return run == null or run.call("has_arena_room", self)


## Enemies that can be summoned now: the current phase's (or enemy_scenes).
func get_pool() -> Array:
	var run := get_run()
	if run == null:
		return enemy_scenes
	# Leave out the types that already reached their cap in the arena
	return (run.call("get_enemy_pool", is_air) as Array).filter(
		func(scene: PackedScene) -> bool: return not run.call("is_enemy_capped", scene))


## A random enemy type of the pool that this spawner can really produce now
## (a free one in the pool, or room to create one). Null if there is none.
func pick_available_scene() -> PackedScene:
	var options := get_pool().filter(can_supply)
	if options.is_empty():
		return null
	return options.pick_random()


func can_supply(scene: PackedScene) -> bool:
	for enemy in free_enemies:
		if enemy.scene_file_path == scene.resource_path:
			return true
	return created_count.get(scene, 0) < maxi(pool_size, get_current_max_alive())


## Plays the summon effect, waits, then the enemy appears (fading in).
func summon(scene: PackedScene) -> void:
	is_summoning = true
	show_effect()
	Audio.play("summon")
	await get_tree().create_timer(summon_time, false).timeout
	is_summoning = false

	# While we waited, the spawner may have left the game (the level reloads
	# when the player dies, or a new map replaced it): then do nothing
	if not is_inside_tree():
		return

	if retiring:
		check_if_retired()
		return
	var enemy := spawn_enemy(scene)
	if enemy != null:
		# The enemy owns the tween, so it finishes even if this spawner retires
		enemy.modulate.a = 0.0
		enemy.create_tween().tween_property(enemy, "modulate:a", 1.0, 0.3)


## The summon effect (beam + particles). Also used when the spawner appears
## or is removed.
## No flash while nothing is being summoned (boss fights, clearing the arena,
## the breather between phases): it would look like an enemy is coming.
func show_effect() -> void:
	if summon_effect_scene == null or not run_allows_spawning():
		return
	var effect := summon_effect_scene.instantiate() as Node2D
	get_parent().add_child(effect)  # not a child of the spawner: it may retire
	effect.global_position = global_position + effect_offset


## Puts one enemy in the arena ("scene", if it is still allowed, or another
## type of the pool). Returns it, or null if none is available.
func spawn_enemy(scene: PackedScene = null) -> Node2D:
	if not has_room():
		return null

	if scene == null or not get_pool().has(scene) or not can_supply(scene):
		scene = pick_available_scene()
	if scene == null:
		return null
	var enemy := get_from_pool(scene)
	if enemy == null:
		return null

	enemy.position = Vector2.ZERO  # right on the spawner
	set_enemy_active(enemy, true)
	apply_hp_multiplier(enemy)
	Difficulty.apply_move_speed(enemy)  # before reset_enemy, which may cache speed
	# Enemies with a reset function (like the Orbital Sentinel) get reset
	if enemy.has_method("reset_enemy"):
		enemy.call("reset_enemy")
	active_enemies.append(enemy)
	return enemy


## Gives an enemy back to the pool (call it when the enemy dies).
func release(enemy: Node2D) -> void:
	if not active_enemies.has(enemy):
		return
	active_enemies.erase(enemy)
	set_enemy_active(enemy, false)
	free_enemies.append(enemy)
	if retiring:
		check_if_retired()


## Sends every active enemy back to the pool.
func release_all() -> void:
	for enemy in active_enemies.duplicate():
		release(enemy)


## Removes every active enemy with a burst (no points). Used when a boss comes.
func wipe(effect_scene: PackedScene) -> void:
	for enemy in active_enemies.duplicate():
		if effect_scene != null:
			var effect := effect_scene.instantiate() as Node2D
			get_tree().current_scene.add_child(effect)
			effect.global_position = enemy.global_position + effect_offset
			effect.modulate = Color(1.0, 0.4, 0.6)
			effect.scale = Vector2(2.0, 2.0)
		release(enemy)


## Enemies get more HP in endless mode. The original max_hp is remembered the
## first time, so reusing an enemy from the pool doesn't stack the multiplier.
func apply_hp_multiplier(enemy: Node2D) -> void:
	if enemy.get("max_hp") == null:
		return
	if not enemy.has_meta("base_hp"):
		enemy.set_meta("base_hp", enemy.get("max_hp"))
	var multiplier := 1.0
	var run := get_run()
	if run != null:
		multiplier = run.call("get_enemy_hp_multiplier")
	enemy.set("max_hp", int(round(int(enemy.get_meta("base_hp")) * multiplier)))


## Called by the coliseum when this spawner is being moved somewhere else.
## It stops summoning; its enemies keep fighting until they die.
func retire() -> void:
	retiring = true
	spawning = false
	spawn_timer.stop()
	show_effect()
	check_if_retired()


## Deletes the spawner once nothing of it is left in the arena.
func check_if_retired() -> void:
	if retiring and not is_summoning and active_enemies.is_empty():
		queue_free()


func get_from_pool(scene: PackedScene) -> Node2D:
	# 1. Reuse a free enemy of this type
	for enemy in free_enemies:
		if enemy.scene_file_path == scene.resource_path:
			free_enemies.erase(enemy)
			return enemy

	# 2. Otherwise create a new one, if this type hasn't reached pool_size
	var created: int = created_count.get(scene, 0)
	if created >= maxi(pool_size, get_current_max_alive()):  # the pool grows with difficulty
		return null
	created_count[scene] = created + 1
	var new_enemy := scene.instantiate() as Node2D
	enemies.add_child(new_enemy)
	# Enemies with a "spawner" variable get told who created them,
	# so they can call release() on it when they die
	new_enemy.set("spawner", self)
	return new_enemy


## Turns an enemy on or off. PROCESS_MODE_DISABLED also removes its
## physics bodies from the world, so a pooled enemy can't be hit.
func set_enemy_active(enemy: Node2D, active: bool) -> void:
	enemy.visible = active
	if active:
		enemy.process_mode = Node.PROCESS_MODE_INHERIT
	else:
		enemy.process_mode = Node.PROCESS_MODE_DISABLED


## False during boss fights and the breather between phases
## (the RunManager, in the "run" group, knows).
func run_allows_spawning() -> bool:
	var run := get_run()
	return run == null or run.call("can_spawn")


func get_run() -> Node:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("run")
