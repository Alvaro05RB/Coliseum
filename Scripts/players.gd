class_name Players
extends RefCounted

const PLAYER_KEYS := {
	2: {
		"p2_move_left": KEY_LEFT,
		"p2_move_right": KEY_RIGHT,
		"p2_jump": KEY_UP,
		"p2_attack": KEY_PERIOD,
		"p2_dash": KEY_SLASH,
		"p2_rewind": KEY_COMMA,
	},
	3: {
		"p3_move_left": KEY_F, "p3_move_right": KEY_H, "p3_jump": KEY_T,
		"p3_attack": KEY_G, "p3_dash": KEY_R, "p3_rewind": KEY_V,
	},
	4: {
		"p4_move_left": KEY_N, "p4_move_right": KEY_M, "p4_jump": KEY_Y,
		"p4_attack": KEY_U, "p4_dash": KEY_O, "p4_rewind": KEY_P,
	},
}

const P1_ARROWS := {
	"move_left": KEY_LEFT,
	"move_right": KEY_RIGHT,
	"jump": KEY_UP,
}

const CONFIG_PATH := "user://players.cfg"

static var count: int = 2
static var difficulty: String = "normal"
static var names: Dictionary = {1: "P1", 2: "P2", 3: "P3", 4: "P4"}
## "keyboard" or "gamepad" for each player (chosen in the start menu).
## Gamepads go to gamepad players in order of player id. Playing alone, P1
## can use both keyboard and the first connected gamepad.
static var devices: Dictionary = {1: "keyboard", 2: "keyboard", 3: "keyboard", 4: "keyboard"}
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
	count = clampi(int(file.get_value("mode", "count", count)), 1, 4)
	difficulty = str(file.get_value("mode", "difficulty", difficulty))
	if difficulty not in ["normal", "tryhard"]:
		difficulty = "normal"
	for id in range(1, 5):
		names[id] = str(file.get_value("names", str(id), names[id]))
		var device := str(file.get_value("devices", str(id), devices[id]))
		devices[id] = device if device in ["keyboard", "gamepad"] else "keyboard"


static func save_config() -> void:
	var file := ConfigFile.new()
	file.set_value("mode", "count", count)
	file.set_value("mode", "difficulty", difficulty)
	for id in range(1, 5):
		file.set_value("names", str(id), names[id])
		file.set_value("devices", str(id), devices[id])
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
	for player_id in range(2, 5):
		for action in PLAYER_KEYS[player_id]:
			if not InputMap.has_action(action):
				InputMap.add_action(action, 0.2)
				var event := InputEventKey.new()
				event.physical_keycode = PLAYER_KEYS[player_id][action]
				InputMap.action_add_event(action, event)
	set_p1_arrows(count < 2 or devices.get(2, "keyboard") != "keyboard")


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
	return StringName("p%d_%s" % [player_id, action])


static func hp_scale() -> float:
	return 1.0 + 0.75 * float(count - 1)


static func boss_hp_scale() -> float:
	return 0.72 if difficulty == "normal" else 0.8


static func enemy_damage_scale() -> float:
	return 0.85 if difficulty == "normal" else 1.3


static func enemy_hp_difficulty_scale() -> float:
	return 0.9 if difficulty == "normal" else 1.15


static func first_aid_chance_scale() -> float:
	return 0.5 if difficulty == "normal" else 0.3


static func enemy_count_scale() -> float:
	match clampi(count, 1, 4):
		1:
			return 1.0
		2:
			return 1.5
		3:
			return 1.8
		_:
			return 2.0


static func enemy_hp_scale() -> float:
	match clampi(count, 1, 4):
		1, 2:
			return 1.0
		3:
			return 1.3
		_:
			return 1.45


static func enemy_type_cap_bonus() -> int:
	match clampi(count, 1, 4):
		1:
			return 0
		2, 3:
			return 1
		_:
			return 2


static func power_up_interval_scale() -> float:
	match clampi(count, 1, 4):
		1, 2:
			return 1.0
		3:
			return 0.9
		_:
			return 0.8


static func extra_power_up_slots() -> int:
	return maxi(count - 2, 0)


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
