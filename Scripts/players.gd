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
## "keyboard" or "gamepad" for each player (chosen in the start menu).
## Gamepads go to the gamepad players in order: if only P2 picks gamepad,
## P2 gets the first pad. Playing alone, P1 can use both.
static var devices: Dictionary = {1: "keyboard", 2: "keyboard"}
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
		var device := str(file.get_value("devices", str(id), devices[id]))
		devices[id] = device if device in ["keyboard", "gamepad"] else "keyboard"
	Difficulty.level = clampi(int(file.get_value("difficulty", "level", Difficulty.level)),
		Difficulty.EASY, Difficulty.IMPOSSIBLE)


static func save_config() -> void:
	var file := ConfigFile.new()
	file.set_value("mode", "count", count)
	for id in [1, 2]:
		file.set_value("names", str(id), names[id])
		file.set_value("devices", str(id), devices[id])
	file.set_value("difficulty", "level", Difficulty.level)
	file.save(CONFIG_PATH)


## True if this player is played with the keyboard (alone: always).
static func uses_keyboard(id: int) -> bool:
	return count < 2 or devices.get(id, "keyboard") == "keyboard"


## The gamepad device id this player uses, or -1 for none. Alone, P1 also
## has the first pad. Pads go in connection order; Godot's device ids are
## not always 0 and 1 (a pad plugged in again can get another id).
static func pad_for(id: int) -> int:
	var index := 0
	if count < 2:
		if id != 1:
			return -1
	else:
		if devices.get(id, "keyboard") != "gamepad":
			return -1
		for other in range(1, id):
			if devices.get(other, "keyboard") == "gamepad":
				index += 1
	var pads := Input.get_connected_joypads()
	return pads[index] if index < pads.size() else -1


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
	# P1 can also use the arrows unless P2 is playing on the keyboard
	set_p1_arrows(count < 2 or devices[2] != "keyboard")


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
