extends Node2D
## Enemy spawner with an object pool.
##
## Instead of creating and deleting enemies all the time (slow), the spawner
## keeps the enemies it created and reuses them:
##   - spawn:   take a free enemy from the pool (or create one if the pool
##              isn't full yet), place it here and turn it on.
##   - release: turn the enemy off and give it back to the pool.
## A turned-off enemy is hidden and stops processing and colliding.

## Enemies this spawner can create (one is picked at random each time).
@export var enemy_scenes: Array[PackedScene] = []
## Max enemies of EACH type this spawner will ever create.
@export var pool_size: int = 3
## Max enemies from this spawner alive at the same time.
@export var max_alive: int = 2
## Seconds between spawns.
@export var spawn_interval: float = 4.0
## Turn spawning on/off (difficulty can control this later).
@export var spawning: bool = true

@onready var spawn_timer: Timer = $SpawnTimer
@onready var enemies: Node2D = $Enemies

var free_enemies: Array = []    # in the pool, waiting to be used
var active_enemies: Array = []  # currently in the arena
var created_count: Dictionary = {}  # PackedScene -> how many were created


func _ready() -> void:
	spawn_timer.wait_time = spawn_interval
	spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	# Small random delay so all spawners don't fire at the same moment
	spawn_timer.start(randf_range(0.5, spawn_interval))


func _on_spawn_timer_timeout() -> void:
	spawn_timer.start(spawn_interval)
	if spawning:
		spawn_enemy()


## Puts one enemy in the arena. Returns it, or null if none is available.
func spawn_enemy() -> Node2D:
	if enemy_scenes.is_empty() or active_enemies.size() >= max_alive:
		return null

	var scene: PackedScene = enemy_scenes.pick_random()
	var enemy := get_from_pool(scene)
	if enemy == null:
		return null

	enemy.position = Vector2.ZERO  # right on the spawner
	set_enemy_active(enemy, true)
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


## Sends every active enemy back to the pool.
func release_all() -> void:
	for enemy in active_enemies.duplicate():
		release(enemy)


func get_from_pool(scene: PackedScene) -> Node2D:
	# 1. Reuse a free enemy of this type
	for enemy in free_enemies:
		if enemy.scene_file_path == scene.resource_path:
			free_enemies.erase(enemy)
			return enemy

	# 2. Otherwise create a new one, if this type hasn't reached pool_size
	var created: int = created_count.get(scene, 0)
	if created >= pool_size:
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
