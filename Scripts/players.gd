class_name Players
extends RefCounted

const P2_KEYS := {
	"p2_move_left": KEY_LEFT,
	"p2_move_right": KEY_RIGHT,
	"p2_jump": KEY_UP,
	"p2_attack": KEY_PERIOD,
	"p2_dash": KEY_SLASH,
	"p2_rewind": KEY_COMMA,
	"p2_block": KEY_M,
}

const CONTROL_ACTIONS := ["move_left", "move_right", "jump", "attack", "dash", "rewind", "block"]
const ACTION_LABELS := {
	"move_left": "Mover a la izquierda", "move_right": "Mover a la derecha",
	"jump": "Saltar", "attack": "Atacar", "dash": "Dash",
	"rewind": "Teletransporte / forma", "block": "Bloquear",
}
const DEFAULT_KEYS := {
	1: {"move_left": KEY_A, "move_right": KEY_D, "jump": KEY_W, "attack": KEY_J, "dash": KEY_SHIFT, "rewind": KEY_C, "block": KEY_K},
	2: {"move_left": KEY_LEFT, "move_right": KEY_RIGHT, "jump": KEY_UP, "attack": KEY_PERIOD, "dash": KEY_SLASH, "rewind": KEY_COMMA, "block": KEY_M},
}
const DEFAULT_PAD_BUTTONS := {
	1: {"move_left": JOY_BUTTON_DPAD_LEFT, "move_right": JOY_BUTTON_DPAD_RIGHT, "jump": JOY_BUTTON_A, "attack": JOY_BUTTON_X, "dash": JOY_BUTTON_B, "rewind": JOY_BUTTON_Y, "block": JOY_BUTTON_LEFT_SHOULDER},
	2: {"move_left": JOY_BUTTON_DPAD_LEFT, "move_right": JOY_BUTTON_DPAD_RIGHT, "jump": JOY_BUTTON_A, "attack": JOY_BUTTON_X, "dash": JOY_BUTTON_B, "rewind": JOY_BUTTON_Y, "block": JOY_BUTTON_LEFT_SHOULDER},
}

const P2_KEY_LABELS := {
	"p2_move_left": "Move left",
	"p2_move_right": "Move right",
	"p2_jump": "Jump",
	"p2_attack": "Attack",
	"p2_dash": "Dash",
	"p2_rewind": "Teleport / switch form",
	"p2_block": "Sword guard",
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
static var duel_mode: bool = false
static var labels: Dictionary = {}
static var loaded: bool = false
static var p2_keycodes: Dictionary = {
	"p2_move_left": KEY_LEFT,
	"p2_move_right": KEY_RIGHT,
	"p2_jump": KEY_UP,
	"p2_attack": KEY_PERIOD,
	"p2_dash": KEY_SLASH,
	"p2_rewind": KEY_COMMA,
	"p2_block": KEY_M,
}
static var keyboard_bindings: Dictionary = {1: DEFAULT_KEYS[1].duplicate(), 2: DEFAULT_KEYS[2].duplicate()}
static var gamepad_bindings: Dictionary = {1: DEFAULT_PAD_BUTTONS[1].duplicate(), 2: DEFAULT_PAD_BUTTONS[2].duplicate()}


static func load_config() -> void:
	loaded = true
	var file := ConfigFile.new()
	if file.load(CONFIG_PATH) != OK:
		return
	count = clampi(int(file.get_value("mode", "count", count)), 1, 2)
	duel_mode = bool(file.get_value("mode", "duel", false))
	for id in [1, 2]:
		names[id] = str(file.get_value("names", str(id), names[id]))
		var device := str(file.get_value("devices", str(id), devices[id]))
		devices[id] = device if device in ["keyboard", "gamepad"] else "keyboard"
	Difficulty.level = clampi(int(file.get_value("difficulty", "level", Difficulty.level)),
		Difficulty.EASY, Difficulty.IMPOSSIBLE)
	for id in [1, 2]:
		for action in CONTROL_ACTIONS:
			var keycode := int(file.get_value("keyboard_%d" % id, action, DEFAULT_KEYS[id][action]))
			keyboard_bindings[id][action] = keycode if keycode != KEY_NONE else DEFAULT_KEYS[id][action]
			var button := int(file.get_value("gamepad_%d" % id, action, DEFAULT_PAD_BUTTONS[id][action]))
			gamepad_bindings[id][action] = button if button >= 0 else DEFAULT_PAD_BUTTONS[id][action]
			if id == 2:
				p2_keycodes["p2_" + action] = keyboard_bindings[id][action]


static func save_config() -> void:
	var file := ConfigFile.new()
	file.set_value("mode", "count", count)
	file.set_value("mode", "duel", duel_mode)
	for id in [1, 2]:
		file.set_value("names", str(id), names[id])
		file.set_value("devices", str(id), devices[id])
	file.set_value("difficulty", "level", Difficulty.level)
	for id in [1, 2]:
		for action in CONTROL_ACTIONS:
			file.set_value("keyboard_%d" % id, action, int(keyboard_bindings[id][action]))
			file.set_value("gamepad_%d" % id, action, int(gamepad_bindings[id][action]))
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
	for id in [1, 2]:
		for action in CONTROL_ACTIONS:
			var input_action: String = String(action) if id == 1 else "p2_" + String(action)
			if not InputMap.has_action(input_action):
				InputMap.add_action(input_action, 0.2)
			for old_event in InputMap.action_get_events(input_action):
				if old_event is InputEventKey:
					InputMap.action_erase_event(input_action, old_event)
			var event := InputEventKey.new()
			event.physical_keycode = int(keyboard_bindings[id][action])
			InputMap.action_add_event(input_action, event)
	# Preserve mouse attack as an optional P1 alternative.
	if InputMap.has_action("attack"):
		var has_mouse_attack := false
		for existing in InputMap.action_get_events("attack"):
			if existing is InputEventMouseButton and existing.button_index == MOUSE_BUTTON_LEFT:
				has_mouse_attack = true
		if not has_mouse_attack:
			var mouse_attack := InputEventMouseButton.new()
			mouse_attack.button_index = MOUSE_BUTTON_LEFT
			InputMap.action_add_event("attack", mouse_attack)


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


static func set_p2_key(action: StringName, keycode: Key) -> void:
	var action_name := String(action)
	if not P2_KEYS.has(action_name) or keycode == KEY_NONE:
		return
	var control := action_name.trim_prefix("p2_")
	set_keyboard_binding(2, control, keycode)


static func set_keyboard_binding(id: int, action: String, keycode: Key) -> void:
	if id not in [1, 2] or action not in CONTROL_ACTIONS or keycode == KEY_NONE:
		return
	keyboard_bindings[id][action] = int(keycode)
	if id == 2:
		p2_keycodes["p2_" + action] = int(keycode)
	setup_inputs()
	save_config()


static func set_gamepad_binding(id: int, action: String, button: int) -> void:
	if id not in [1, 2] or action not in CONTROL_ACTIONS or button < 0:
		return
	gamepad_bindings[id][action] = button
	save_config()


static func gamepad_button_for(id: int, action: String) -> int:
	return int(gamepad_bindings.get(id, DEFAULT_PAD_BUTTONS[id]).get(action, DEFAULT_PAD_BUTTONS[id].get(action, JOY_BUTTON_A)))


static func key_name(action: StringName) -> String:
	var action_name := String(action)
	var player_id := 2 if action_name.begins_with("p2_") else 1
	var control := action_name.trim_prefix("p2_") if player_id == 2 else action_name
	return OS.get_keycode_string(int(keyboard_bindings.get(player_id, DEFAULT_KEYS[player_id]).get(control, KEY_NONE)))


static func gamepad_button_name(button: int) -> String:
	match button:
		JOY_BUTTON_A: return "A"
		JOY_BUTTON_B: return "B"
		JOY_BUTTON_X: return "X"
		JOY_BUTTON_Y: return "Y"
		JOY_BUTTON_BACK: return "SELECT"
		JOY_BUTTON_START: return "START"
		JOY_BUTTON_LEFT_STICK: return "STICK IZQ."
		JOY_BUTTON_RIGHT_STICK: return "STICK DER."
		JOY_BUTTON_LEFT_SHOULDER: return "LB"
		JOY_BUTTON_RIGHT_SHOULDER: return "RB"
		JOY_BUTTON_DPAD_UP: return "CRUCETA ARRIBA"
		JOY_BUTTON_DPAD_DOWN: return "CRUCETA ABAJO"
		JOY_BUTTON_DPAD_LEFT: return "CRUCETA IZQ."
		JOY_BUTTON_DPAD_RIGHT: return "CRUCETA DER."
		_: return "BOTÓN %d" % button


static func hp_scale() -> float:
	return 1.0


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
