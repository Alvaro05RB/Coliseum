class_name Players
extends RefCounted

const P2_KEYS := {
	"p2_move_left": KEY_LEFT,
	"p2_move_right": KEY_RIGHT,
	"p2_jump": KEY_UP,
	"p2_attack": KEY_PERIOD,
	"p2_dash": KEY_SLASH,
	"p2_rewind": KEY_COMMA,
}

const P1_ARROWS := {
	"move_left": KEY_LEFT,
	"move_right": KEY_RIGHT,
	"jump": KEY_UP,
}

const CONFIG_PATH := "user://players.cfg"

static var count: int = 2
static var names: Dictionary = {1: "P1", 2: "P2"}
static var last_hitter: int = 1
## True if the last hit was a melee one (sword or Melee dash): some bosses
## take bonus damage from it, so the riskier form pays off.
static var last_hit_melee: bool = false
static var menu_done: bool = false
static var labels: Dictionary = {}
static var loaded: bool = false


static func load_config() -> void:
	loaded = true
	var file := ConfigFile.new()
	if file.load(CONFIG_PATH) != OK:
		return
	count = clampi(int(file.get_value("mode", "count", count)), 1, 2)
	for id in [1, 2]:
		names[id] = str(file.get_value("names", str(id), names[id]))


static func save_config() -> void:
	var file := ConfigFile.new()
	file.set_value("mode", "count", count)
	for id in [1, 2]:
		file.set_value("names", str(id), names[id])
	file.save(CONFIG_PATH)


static func name_of(id: int) -> String:
	return str(names.get(id, "P%d" % id))


static func setup_inputs() -> void:
	if not loaded:
		load_config()
	for action in P2_KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
			var event := InputEventKey.new()
			event.physical_keycode = P2_KEYS[action]
			InputMap.action_add_event(action, event)
	set_p1_arrows(count < 2)


static func set_p1_arrows(enabled: bool) -> void:
	for action in P1_ARROWS:
		var key: Key = P1_ARROWS[action]
		var found: InputEvent = null
		for event in InputMap.action_get_events(action):
			if event is InputEventKey and event.physical_keycode == key:
				found = event
		if enabled and found == null:
			var added := InputEventKey.new()
			added.physical_keycode = key
			InputMap.action_add_event(action, added)
		elif not enabled and found != null:
			InputMap.action_erase_event(action, found)


static func action_for(player_id: int, action: String) -> StringName:
	if player_id == 1:
		return StringName(action)
	return StringName("p2_" + action)


static func hp_scale() -> float:
	return 1.0 + 0.75 * float(count - 1)


static func all(tree: SceneTree) -> Array:
	return tree.get_nodes_in_group("player")


static func alive(tree: SceneTree) -> Array:
	var result: Array = []
	for p in tree.get_nodes_in_group("player"):
		if not p.get("is_dead"):
			result.append(p)
	return result


static func all_dead(tree: SceneTree) -> bool:
	var list := tree.get_nodes_in_group("player")
	if list.is_empty():
		return false
	return alive(tree).is_empty()


static func nearest(tree: SceneTree, from: Vector2) -> Node2D:
	var best: Node2D = null
	var best_distance := INF
	for p in alive(tree):
		var distance := from.distance_squared_to(p.global_position)
		if distance < best_distance:
			best_distance = distance
			best = p
	if best == null:
		best = tree.get_first_node_in_group("player") as Node2D
	return best
