class_name Players
extends RefCounted

const P1_ARROWS := {
	"move_left": KEY_LEFT,
	"move_right": KEY_RIGHT,
	"jump": KEY_UP,
}

const PLAYER_ACTIONS := ["move_left", "move_right", "jump", "attack", "dash", "rewind"]
const PAD_ACTIONS := ["move_left", "move_right", "jump", "attack", "dash", "rewind"]
const DEFAULT_KEY_ALTERNATES := {1: {"jump": [KEY_SPACE]}}
const DEFAULT_KEY_BINDINGS := {
	1: {"move_left": KEY_A, "move_right": KEY_D, "jump": KEY_W, "attack": KEY_J, "dash": KEY_SHIFT, "rewind": KEY_C},
	2: {"move_left": KEY_LEFT, "move_right": KEY_RIGHT, "jump": KEY_UP, "attack": KEY_PERIOD, "dash": KEY_SLASH, "rewind": KEY_COMMA},
	3: {"move_left": KEY_F, "move_right": KEY_H, "jump": KEY_T, "attack": KEY_G, "dash": KEY_R, "rewind": KEY_V},
	4: {"move_left": KEY_N, "move_right": KEY_M, "jump": KEY_Y, "attack": KEY_U, "dash": KEY_O, "rewind": KEY_P},
}
const DEFAULT_PAD_BINDINGS := {
	1: {"move_left": JOY_BUTTON_DPAD_LEFT, "move_right": JOY_BUTTON_DPAD_RIGHT, "jump": JOY_BUTTON_A, "attack": JOY_BUTTON_X, "dash": JOY_BUTTON_B, "rewind": JOY_BUTTON_Y},
	2: {"move_left": JOY_BUTTON_DPAD_LEFT, "move_right": JOY_BUTTON_DPAD_RIGHT, "jump": JOY_BUTTON_A, "attack": JOY_BUTTON_X, "dash": JOY_BUTTON_B, "rewind": JOY_BUTTON_Y},
	3: {"move_left": JOY_BUTTON_DPAD_LEFT, "move_right": JOY_BUTTON_DPAD_RIGHT, "jump": JOY_BUTTON_A, "attack": JOY_BUTTON_X, "dash": JOY_BUTTON_B, "rewind": JOY_BUTTON_Y},
	4: {"move_left": JOY_BUTTON_DPAD_LEFT, "move_right": JOY_BUTTON_DPAD_RIGHT, "jump": JOY_BUTTON_A, "attack": JOY_BUTTON_X, "dash": JOY_BUTTON_B, "rewind": JOY_BUTTON_Y},
}

const CONFIG_PATH := "user://players.cfg"

static var count: int = 2
static var difficulty: String = "normal"
static var key_bindings: Dictionary = DEFAULT_KEY_BINDINGS.duplicate(true)
static var pad_bindings: Dictionary = DEFAULT_PAD_BINDINGS.duplicate(true)
static var names: Dictionary = {1: "P1", 2: "P2", 3: "P3", 4: "P4"}
## "keyboard" or "gamepad" for each player (chosen in the start menu).
## Gamepads go to gamepad players in order of player id. Playing alone, P1
## can use both keyboard and the first connected gamepad.
static var devices: Dictionary = {1: "keyboard", 2: "keyboard", 3: "gamepad", 4: "gamepad"}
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
		for action in PLAYER_ACTIONS:
			key_bindings[id][action] = int(file.get_value("keys", "%d_%s" % [id, action], DEFAULT_KEY_BINDINGS[id][action]))
			pad_bindings[id][action] = int(file.get_value("pad", "%d_%s" % [id, action], DEFAULT_PAD_BINDINGS[id][action]))


static func save_config() -> void:
	var file := ConfigFile.new()
	file.set_value("mode", "count", count)
	file.set_value("mode", "difficulty", difficulty)
	for id in range(1, 5):
		file.set_value("names", str(id), names[id])
		file.set_value("devices", str(id), devices[id])
		for action in PLAYER_ACTIONS:
			file.set_value("keys", "%d_%s" % [id, action], key_bindings[id][action])
			file.set_value("pad", "%d_%s" % [id, action], pad_bindings[id][action])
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
	for player_id in range(1, 5):
		for action in PLAYER_ACTIONS:
			var input_action := action_for(player_id, action)
			if not InputMap.has_action(input_action):
				InputMap.add_action(input_action, 0.2)
			for event in InputMap.action_get_events(input_action):
				if event is InputEventKey:
					InputMap.action_erase_event(input_action, event)
			var key_event := InputEventKey.new()
			key_event.physical_keycode = int(key_bindings[player_id][action]) as Key
			InputMap.action_add_event(input_action, key_event)
			for alternate_key in DEFAULT_KEY_ALTERNATES.get(player_id, {}).get(action, []):
				if int(alternate_key) == int(key_bindings[player_id][action]):
					continue
				var alternate_event := InputEventKey.new()
				alternate_event.physical_keycode = int(alternate_key) as Key
				InputMap.action_add_event(input_action, alternate_event)
	set_p1_arrows(count < 2 or devices.get(2, "keyboard") != "keyboard")


static func rebind_key(player_id: int, action: String, key: Key) -> bool:
	if player_id < 1 or player_id > 4 or action not in PLAYER_ACTIONS or key == KEY_NONE:
		return false
	for other_id in range(1, 5):
		for other_action in PLAYER_ACTIONS:
			if other_id == player_id and other_action == action:
				continue
			if int(key_bindings[other_id][other_action]) == key:
				return false
			for alternate_key in DEFAULT_KEY_ALTERNATES.get(other_id, {}).get(other_action, []):
				if int(alternate_key) == int(key):
					return false
	key_bindings[player_id][action] = key
	setup_inputs()
	save_config()
	return true


static func rebind_pad_button(player_id: int, action: String, button: int) -> bool:
	if player_id < 1 or player_id > 4 or action not in PAD_ACTIONS or button < 0 or button > 31:
		return false
	for other_action in PAD_ACTIONS:
		if other_action != action and int(pad_bindings[player_id][other_action]) == button:
			return false
	pad_bindings[player_id][action] = button
	save_config()
	return true


static func pad_button_name(button: int) -> String:
	var button_names := {
		JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
		JOY_BUTTON_BACK: "BACK", JOY_BUTTON_GUIDE: "GUIDE", JOY_BUTTON_START: "START",
		JOY_BUTTON_DPAD_UP: "DPAD UP", JOY_BUTTON_DPAD_DOWN: "DPAD DOWN",
		JOY_BUTTON_DPAD_LEFT: "DPAD LEFT", JOY_BUTTON_DPAD_RIGHT: "DPAD RIGHT",
	}
	return str(button_names.get(button, "BUTTON %d" % button))


static func key_binding_name(player_id: int, action: String) -> String:
	var key_name := OS.get_keycode_string(int(key_bindings[player_id][action])).to_upper()
	for alternate_key in DEFAULT_KEY_ALTERNATES.get(player_id, {}).get(action, []):
		if int(alternate_key) != int(key_bindings[player_id][action]):
			key_name += " / " + OS.get_keycode_string(int(alternate_key)).to_upper()
	return key_name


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


static func farthest(tree: SceneTree, from: Vector2) -> Node2D:
	var best: Node2D = null
	var best_distance := -1.0
	for p in alive(tree):
		var distance := from.distance_squared_to(p.global_position)
		if distance > best_distance:
			best_distance = distance
			best = p
	return best if best != null else nearest(tree, from)
