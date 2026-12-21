class_name Players
extends RefCounted

## Every action a player has, in the order the CONTROLS screen shows them.
const ACTIONS: Array[String] = ["move_left", "move_right", "jump", "attack", "dash", "rewind"]
const ACTION_NAMES := {
	"move_left": "Move left", "move_right": "Move right", "jump": "Jump",
	"attack": "Attack", "dash": "Dash", "rewind": "Rewind",
}
## The actions a gamepad button can do (moving is always the stick / D-pad).
const PAD_ACTIONS: Array[String] = ["jump", "attack", "dash", "rewind"]

## Default keys (physical keycodes) for each player.
const DEFAULT_KEYS := {
	1: {"move_left": KEY_A, "move_right": KEY_D, "jump": KEY_W,
		"attack": KEY_J, "dash": KEY_SHIFT, "rewind": KEY_C},
	2: {"move_left": KEY_LEFT, "move_right": KEY_RIGHT, "jump": KEY_UP,
		"attack": KEY_PERIOD, "dash": KEY_SLASH, "rewind": KEY_COMMA},
}
const DEFAULT_PAD := {"jump": JOY_BUTTON_A, "attack": JOY_BUTTON_X,
	"dash": JOY_BUTTON_B, "rewind": JOY_BUTTON_Y}

## P1's extra keys, besides the bound ones: the arrows (only while P2 isn't
## on the keyboard) and Space to jump. An extra key is left out when some
## action already has it bound. The left mouse button always attacks.
const P1_ARROWS := {"move_left": KEY_LEFT, "move_right": KEY_RIGHT, "jump": KEY_UP}
const P1_EXTRA := {"jump": KEY_SPACE}

## Keys and buttons that can't be bound: Escape and Start open the pause
## menu (and Escape cancels a rebind); the D-pad's left/right move.
const RESERVED_KEYS := [KEY_ESCAPE]
const RESERVED_BUTTONS := [JOY_BUTTON_START, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]

const BUTTON_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Back", JOY_BUTTON_GUIDE: "Guide", JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
}

## The bindings in use: player id -> action -> physical keycode / pad button.
static var keys: Dictionary = {1: DEFAULT_KEYS[1].duplicate(), 2: DEFAULT_KEYS[2].duplicate()}
static var pad_buttons: Dictionary = {1: DEFAULT_PAD.duplicate(), 2: DEFAULT_PAD.duplicate()}

const CONFIG_PATH := "user://players.cfg"

static var count: int = 2
## 1 VS 1 mode: the two players fight each other (see versus_manager.gd).
static var versus: bool = false
## In 1 VS 1, every hit between players is multiplied by this.
const VERSUS_DAMAGE := 2.0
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
	versus = bool(file.get_value("mode", "versus", false))
	if versus:
		count = 2
	for id in [1, 2]:
		names[id] = str(file.get_value("names", str(id), names[id]))
		var device := str(file.get_value("devices", str(id), devices[id]))
		devices[id] = device if device in ["keyboard", "gamepad"] else "keyboard"
		for action in ACTIONS:
			var key := int(file.get_value("keys_p%d" % id, action, keys[id][action]))
			if key > 0 and not key in RESERVED_KEYS:
				keys[id][action] = key
		for action in PAD_ACTIONS:
			var button := int(file.get_value("pad_p%d" % id, action, pad_buttons[id][action]))
			if button >= 0 and not button in RESERVED_BUTTONS:
				pad_buttons[id][action] = button
	Difficulty.level = clampi(int(file.get_value("difficulty", "level", Difficulty.level)),
		Difficulty.EASY, Difficulty.IMPOSSIBLE)


static func save_config() -> void:
	var file := ConfigFile.new()
	file.set_value("mode", "count", count)
	file.set_value("mode", "versus", versus)
	for id in [1, 2]:
		file.set_value("names", str(id), names[id])
		file.set_value("devices", str(id), devices[id])
		for action in ACTIONS:
			file.set_value("keys_p%d" % id, action, keys[id][action])
		for action in PAD_ACTIONS:
			file.set_value("pad_p%d" % id, action, pad_buttons[id][action])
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
	apply_bindings()


## Puts the bound keys in Godot's InputMap. Each action keeps only its
## bound key (plus P1's extras, see P1_ARROWS / P1_EXTRA); mouse events
## from the project settings (left click attacks) are kept.
static func apply_bindings() -> void:
	# P1 can also use the arrows unless P2 is playing on the keyboard
	var arrows: bool = count < 2 or devices[2] != "keyboard"
	# Keys in use (P2's only count while P2 plays on the keyboard)
	var bound: Array = keys[1].values()
	if not arrows:
		bound.append_array(keys[2].values())
	for id in [1, 2]:
		for action in ACTIONS:
			var input_action := action_for(id, action)
			if not InputMap.has_action(input_action):
				InputMap.add_action(input_action, 0.2)
			for event in InputMap.action_get_events(input_action):
				if event is InputEventKey:
					InputMap.action_erase_event(input_action, event)
			add_key(input_action, keys[id][action])
			if id != 1:
				continue
			if arrows and P1_ARROWS.has(action) and not bound.has(P1_ARROWS[action]):
				add_key(input_action, P1_ARROWS[action])
			if P1_EXTRA.has(action) and not bound.has(P1_EXTRA[action]):
				add_key(input_action, P1_EXTRA[action])


static func add_key(input_action: StringName, keycode: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode as Key
	InputMap.action_add_event(input_action, event)


## Binds a key to a player's action. If another action (of either player)
## had that key, it gets this action's old key: the two swap.
static func bind_key(id: int, action: String, keycode: int) -> void:
	var old: int = keys[id][action]
	for other_id in [1, 2]:
		for other in ACTIONS:
			if keys[other_id][other] == keycode and not (other_id == id and other == action):
				keys[other_id][other] = old
	keys[id][action] = keycode
	apply_bindings()


## Binds a gamepad button to a player's action (swapping like bind_key,
## but only with that player's own buttons: each player has their own pad).
static func bind_button(id: int, action: String, button: int) -> void:
	var old: int = pad_buttons[id][action]
	for other in PAD_ACTIONS:
		if pad_buttons[id][other] == button and other != action:
			pad_buttons[id][other] = old
	pad_buttons[id][action] = button


static func reset_bindings() -> void:
	for id in [1, 2]:
		keys[id] = DEFAULT_KEYS[id].duplicate()
		pad_buttons[id] = DEFAULT_PAD.duplicate()
	apply_bindings()


## "J", "Shift", "Left"... for a physical keycode, as on this keyboard's layout.
static func key_name(keycode: int) -> String:
	var shown := DisplayServer.keyboard_get_keycode_from_physical(keycode as Key)
	return OS.get_keycode_string(shown if shown != KEY_NONE else keycode as Key)


static func button_name(button: int) -> String:
	return str(BUTTON_NAMES.get(button, "Button %d" % button))


## "A/D move, W jump, J attack, Shift dash, C rewind" for the menus.
static func describe_keys(id: int) -> String:
	var k: Dictionary = keys[id]
	return "%s/%s move, %s jump, %s attack, %s dash, %s rewind" % [
		key_name(k["move_left"]), key_name(k["move_right"]), key_name(k["jump"]),
		key_name(k["attack"]), key_name(k["dash"]), key_name(k["rewind"])]


static func describe_pad(id: int) -> String:
	var b: Dictionary = pad_buttons[id]
	return "stick, %s jump, %s attack, %s dash, %s rewind" % [
		button_name(b["jump"]), button_name(b["attack"]), button_name(b["dash"]),
		button_name(b["rewind"])]


static func action_for(player_id: int, action: String) -> StringName:
	if player_id == 1:
		return StringName(action)
	return StringName("p2_" + action)


## Co-op (two players, not 1 VS 1): each player has this part of his max HP
## and deals this part of his damage, so a pair is not too strong.
const COOP_PLAYER_SCALE := 0.75


static func is_coop() -> bool:
	return count >= 2 and not versus


## Max HP and damage multiplier of each player (COOP_PLAYER_SCALE in co-op).
static func player_scale() -> float:
	return COOP_PLAYER_SCALE if is_coop() else 1.0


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


## The other living players (1 VS 1: who this player can hurt).
static func opponents_of(player: Node) -> Array:
	var result: Array = []
	for p in alive(player.get_tree()):
		if p != player:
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
