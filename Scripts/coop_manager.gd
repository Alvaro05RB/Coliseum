extends Node

@export var p1_tint: Color = Color(0.8, 0.92, 1.0)
@export var p2_tint: Color = Color(1.0, 0.62, 0.45)
@export var p2_spawn_offset: Vector2 = Vector2(90.0, 0.0)

var menu_layer: CanvasLayer = null
var pause_layer: CanvasLayer = null
var victory_open: bool = false  # the pause layer is the victory screen
var result_open: bool = false   # the pause layer is the 1 VS 1 result screen
var edit_one: LineEdit = null
var edit_two: LineEdit = null
var button_one: Button = null
var button_two: Button = null
var button_versus: Button = null
var difficulty_row: HBoxContainer = null
var device_buttons: Dictionary = {}  # player id -> KEYBOARD / GAMEPAD button
var wanted_devices: Dictionary = {}
var start_button: Button = null
var controls_hint: Label = null
var wanted_count: int = 2  # the start menu's mode: 1, 2 or VERSUS_MODE
const VERSUS_MODE := 3
var wanted_difficulty: int = Difficulty.NORMAL
var difficulty_buttons: Array = []  # one per difficulty, in order
var difficulty_hint: Label = null
var achievements_button: Button = null
var controls_button: Button = null
var controls_box: VBoxContainer = null   # the CONTROLS screen (while open)
var controls_from: Control = null        # the menu box it hides
var controls_return: Control = null      # what gets the focus back on BACK
var binding_buttons: Array = []          # [button, player id, action, is_pad]
var capture: Dictionary = {}             # the binding waiting for a key / button
var menu_box: VBoxContainer = null       # the start menu's content
var achievements_box: VBoxContainer = null  # the ACHIEVEMENTS screen (while open)
var stick_ready: bool = true
var stick_ready_y: bool = true  # the start menu's up/down (apart from left/right)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("coop")
	Players.setup_inputs()
	Players.last_hitter = 1
	Players.labels = {}
	var p1 := get_node_or_null("../Player") as Player
	if p1 == null:
		return
	p1.player_id = 1
	var hud := get_node_or_null("../HUD") as CanvasLayer
	if hud != null and not Players.versus:
		create_score_labels(hud)
	if Players.count >= 2:
		p1.tint = p1_tint
		build_second_player(p1)
	if Players.versus:
		var versus := Node.new()
		versus.name = "Versus"
		versus.set_script(preload("res://Scripts/versus_manager.gd"))
		get_parent().add_child.call_deferred(versus)  # after Player2 (also deferred)
	if not Players.menu_done:
		show_menu()
	else:
		# A reload can come from a paused tree; never start a run frozen
		get_tree().paused = false


## The mouse button attacks: while playing, the cursor is hidden and kept
## inside the window (a click outside it lost the focus and the attack).
## Menus (start, pause, victory) pause the game and show it again.
func _process(_delta: float) -> void:
	var in_menu := get_tree().paused or menu_layer != null or pause_layer != null
	var wanted := Input.MOUSE_MODE_VISIBLE if in_menu else Input.MOUSE_MODE_CONFINED_HIDDEN
	if Input.mouse_mode != wanted:
		Input.mouse_mode = wanted


func create_score_labels(hud: CanvasLayer) -> void:
	for id in range(1, Players.count + 1):
		var label := Label.new()
		label.name = "PlayerScore%d" % id
		label.add_theme_font_size_override("font_size", 17)
		label.add_theme_color_override("font_color", p1_tint if id == 1 else p2_tint)
		label.add_theme_color_override("font_outline_color", Color(0.1, 0.03, 0.15))
		label.add_theme_constant_override("outline_size", 4)
		label.offset_left = 346.0
		if id == 1:
			label.offset_top = 13.0
			label.offset_bottom = 39.0
		else:
			label.anchor_top = 1.0
			label.anchor_bottom = 1.0
			label.offset_top = -42.0
			label.offset_bottom = -16.0
		Players.labels[id] = label
		hud.add_child.call_deferred(label)


func build_second_player(p1: Player) -> void:
	var parent := p1.get_parent()
	var hud := parent.get_node("HUD") as CanvasLayer

	var shadow := parent.get_node("RewindShadow").duplicate() as AnimatedSprite2D
	shadow.name = "RewindShadow2"
	shadow.modulate = Color(p2_tint.r * 1.2, p2_tint.g * 1.0, p2_tint.b * 1.2, 0.7)
	var tether := parent.get_node("RewindTether").duplicate() as Line2D
	tether.name = "RewindTether2"

	var label := hud.get_node("HPLabel").duplicate() as Label
	label.name = "HPLabel2"
	label.anchor_top = 1.0
	label.anchor_bottom = 1.0
	label.offset_top = -42.0
	label.offset_bottom = -16.0
	var bar := hud.get_node("HPBar").duplicate() as ProgressBar
	bar.name = "HPBar2"
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_top = -40.0
	bar.offset_bottom = -18.0
	var fill := (bar.get_theme_stylebox("fill") as StyleBoxFlat).duplicate() as StyleBoxFlat
	fill.bg_color = p2_tint
	bar.add_theme_stylebox_override("fill", fill)
	var buffs := hud.get_node("Buffs").duplicate() as VBoxContainer
	buffs.name = "Buffs2"
	buffs.anchor_top = 1.0
	buffs.anchor_bottom = 1.0
	buffs.offset_top = -132.0  # room for 4 buff rows above the HP bar
	buffs.offset_bottom = -48.0

	var p2 := p1.duplicate() as Player
	p2.name = "Player2"
	p2.player_id = 2
	p2.tint = p2_tint
	p2.hp_bar = bar
	p2.rewind_shadow = shadow
	p2.rewind_tether = tether
	p2.shield_bar = buffs.get_node("ShieldRow/Bar") as ProgressBar
	p2.piercing_bar = buffs.get_node("PiercingRow/Bar") as ProgressBar
	p2.blood_hunt_bar = buffs.get_node("BloodHuntRow/Bar") as ProgressBar
	p2.explosive_bar = buffs.get_node("ExplosiveRow/Bar") as ProgressBar

	parent.add_child.call_deferred(shadow)
	parent.add_child.call_deferred(tether)
	parent.add_child.call_deferred(p2)
	hud.add_child.call_deferred(label)
	hud.add_child.call_deferred(bar)
	hud.add_child.call_deferred(buffs)
	place_second_player.call_deferred(p1, p2)


func place_second_player(p1: Player, p2: Player) -> void:
	p2.global_position = p1.global_position + p2_spawn_offset


func show_menu() -> void:
	get_tree().paused = true
	wanted_count = VERSUS_MODE if Players.versus else Players.count
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 100
	menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS

	var background := ColorRect.new()
	background.color = Color(0.04, 0.02, 0.08, 0.9)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(background)

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(centre)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(420, 0)
	box.add_theme_constant_override("separation", 12)
	centre.add_child(box)
	menu_box = box

	var title := Label.new()
	title.text = "COLISEUM"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color(0.85, 0.7, 1.0))
	box.add_child(title)

	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 8)
	box.add_child(modes)
	var group := ButtonGroup.new()
	button_one = make_mode_button("1 PLAYER", group, wanted_count == 1)
	button_two = make_mode_button("2 PLAYERS", group, wanted_count == 2)
	button_versus = make_mode_button("1 VS 1", group, wanted_count == VERSUS_MODE)
	modes.add_child(button_one)
	modes.add_child(button_two)
	modes.add_child(button_versus)
	button_one.pressed.connect(set_mode.bind(1))
	button_two.pressed.connect(set_mode.bind(2))
	button_versus.pressed.connect(set_mode.bind(VERSUS_MODE))

	# Difficulty: one toggle button each, coloured by difficulty
	wanted_difficulty = Difficulty.level
	difficulty_buttons = []
	var difficulties := HBoxContainer.new()
	difficulties.add_theme_constant_override("separation", 6)
	box.add_child(difficulties)
	difficulty_row = difficulties
	var difficulty_group := ButtonGroup.new()
	for level in Difficulty.NAMES.size():
		var button := make_mode_button(Difficulty.name_of(level), difficulty_group, level == wanted_difficulty)
		button.custom_minimum_size = Vector2(0, 34)
		button.add_theme_font_size_override("font_size", 14)
		var color := Difficulty.color_of(level)
		button.add_theme_color_override("font_color", color.darkened(0.4))
		button.add_theme_color_override("font_hover_color", color.darkened(0.2))
		button.add_theme_color_override("font_pressed_color", color)
		button.add_theme_color_override("font_hover_pressed_color", color)
		button.add_theme_color_override("font_focus_color", color)
		button.pressed.connect(choose_difficulty.bind(level))
		difficulties.add_child(button)
		difficulty_buttons.append(button)
	difficulty_hint = Label.new()
	difficulty_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	difficulty_hint.add_theme_font_size_override("font_size", 13)
	box.add_child(difficulty_hint)

	wanted_devices = Players.devices.duplicate()
	edit_one = make_name_edit("Player 1 name", Players.name_of(1))
	edit_two = make_name_edit("Player 2 name", Players.name_of(2))
	box.add_child(make_player_row(1, edit_one))
	box.add_child(make_player_row(2, edit_two))

	start_button = Button.new()
	start_button.text = "START"
	start_button.custom_minimum_size = Vector2(0, 44)
	start_button.pressed.connect(start_game)
	box.add_child(start_button)

	achievements_button = Button.new()
	achievements_button.custom_minimum_size = Vector2(0, 36)
	achievements_button.text = "ACHIEVEMENTS  %d/%d" % [Achievements.unlocked_count(), Achievements.LIST.size()]
	achievements_button.pressed.connect(open_achievements)
	box.add_child(achievements_button)

	controls_button = Button.new()
	controls_button.custom_minimum_size = Vector2(0, 36)
	controls_button.text = "CONTROLS"
	controls_button.pressed.connect(func() -> void: open_controls(menu_box, controls_button))
	box.add_child(controls_button)

	controls_hint = Label.new()
	controls_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls_hint.add_theme_font_size_override("font_size", 13)
	controls_hint.modulate = Color(1, 1, 1, 0.65)
	box.add_child(controls_hint)

	add_child(menu_layer)
	set_mode(wanted_count)
	choose_difficulty(wanted_difficulty)
	edit_one.grab_focus.call_deferred()


## Selects a difficulty in the start menu (applied by START).
func choose_difficulty(level: int) -> void:
	wanted_difficulty = clampi(level, 0, difficulty_buttons.size() - 1)
	for i in difficulty_buttons.size():
		(difficulty_buttons[i] as Button).set_pressed_no_signal(i == wanted_difficulty)
	if difficulty_hint != null:
		difficulty_hint.text = Difficulty.DESCRIPTIONS[wanted_difficulty]
		difficulty_hint.add_theme_color_override("font_color", Difficulty.color_of(wanted_difficulty))
	# Keep the gamepad focus on the selected one while moving left/right
	var focused := get_viewport().gui_get_focus_owner()
	if difficulty_buttons.has(focused):
		(difficulty_buttons[wanted_difficulty] as Button).grab_focus()


# ---------------------------------------------------------------------------
# Controls screen (from the start menu or the pause menu): rebind each
# player's keys and gamepad buttons. Saved with the menu choices.
# ---------------------------------------------------------------------------

## Opens the CONTROLS screen in place of "from" (the start or pause menu's
## box). "return_focus" gets the focus back when it closes.
func open_controls(from: Control, return_focus: Control) -> void:
	if controls_box != null or from == null:
		return
	controls_from = from
	controls_return = return_focus
	from.visible = false
	capture = {}
	binding_buttons = []
	controls_box = VBoxContainer.new()
	controls_box.add_theme_constant_override("separation", 10)
	from.get_parent().add_child(controls_box)

	var title := Label.new()
	title.text = "CONTROLS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.85, 0.7, 1.0))
	controls_box.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	controls_box.add_child(grid)
	for header in ["", "%s KEYS" % Players.name_of(1), "%s KEYS" % Players.name_of(2),
			"%s PAD" % Players.name_of(1), "%s PAD" % Players.name_of(2)]:
		var label := Label.new()
		label.text = header
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 14)
		label.modulate = Color(1, 1, 1, 0.75)
		grid.add_child(label)
	for action in Players.ACTIONS:
		var name_label := Label.new()
		name_label.text = Players.ACTION_NAMES[action]
		name_label.custom_minimum_size = Vector2(110, 0)
		grid.add_child(name_label)
		for is_pad in [false, true]:
			for id in [1, 2]:
				if is_pad and not Players.PAD_ACTIONS.has(action):
					var fixed := Label.new()  # moving is always the stick / D-pad
					fixed.text = "Stick / D-pad"
					fixed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
					fixed.modulate = Color(1, 1, 1, 0.45)
					grid.add_child(fixed)
					continue
				var button := Button.new()
				button.custom_minimum_size = Vector2(120, 34)
				button.pressed.connect(start_capture.bind(button, id, action, is_pad))
				grid.add_child(button)
				binding_buttons.append([button, id, action, is_pad])
	refresh_binding_buttons()

	var reset := Button.new()
	reset.text = "RESET TO DEFAULTS"
	reset.custom_minimum_size = Vector2(0, 38)
	reset.pressed.connect(reset_controls)
	controls_box.add_child(reset)
	var back := Button.new()
	back.text = "BACK"
	back.custom_minimum_size = Vector2(0, 38)
	back.pressed.connect(close_controls)
	controls_box.add_child(back)
	controls_box.add_child(make_hint("Pick a binding, then press the new key or button.\n"
		+ "Esc cancels (pad: B for keys). A key used by another action swaps with it.\n"
		+ "Esc and Start always open the pause menu."))
	(binding_buttons[0][0] as Button).grab_focus.call_deferred()


func refresh_binding_buttons() -> void:
	for entry in binding_buttons:
		var button := entry[0] as Button
		var id: int = entry[1]
		var action: String = entry[2]
		if entry[3]:
			button.text = Players.button_name(Players.pad_buttons[id][action])
		else:
			button.text = Players.key_name(Players.keys[id][action])
	if not capture.is_empty():
		(capture["button"] as Button).text = "press a button..." if capture["pad"] else "press a key..."


func start_capture(button: Button, id: int, action: String, is_pad: bool) -> void:
	capture = {"button": button, "id": id, "action": action, "pad": is_pad}
	refresh_binding_buttons()


func finish_capture() -> void:
	capture = {}
	refresh_binding_buttons()
	Players.save_config()
	if menu_layer != null:
		refresh_controls()  # the start menu's controls text


func reset_controls() -> void:
	capture = {}
	Players.reset_bindings()
	finish_capture()


func close_controls() -> void:
	if controls_box == null:
		return
	capture = {}
	controls_box.queue_free()
	controls_box = null
	binding_buttons = []
	if controls_from != null and is_instance_valid(controls_from):
		controls_from.visible = true
	if controls_return != null and is_instance_valid(controls_return):
		controls_return.grab_focus.call_deferred()


## All input while the CONTROLS screen is open: catching a new binding, or
## moving around with the gamepad (the keyboard and mouse use Godot's own
## focus handling).
func controls_input(event: InputEvent) -> void:
	var viewport := get_viewport()
	if not capture.is_empty():
		var handled := true
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE:
				finish_capture()  # cancelled
			elif not capture["pad"]:
				var code: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
				Players.bind_key(capture["id"], capture["action"], code)
				finish_capture()
		elif event is InputEventJoypadButton and event.pressed:
			if capture["pad"]:
				if not event.button_index in Players.RESERVED_BUTTONS:
					Players.bind_button(capture["id"], capture["action"], event.button_index)
					finish_capture()
			elif event.button_index == JOY_BUTTON_B:
				finish_capture()  # cancelled
		elif event is InputEventMouseButton or event is InputEventKey or event is InputEventJoypadButton:
			pass  # releases and clicks: swallowed while waiting
		else:
			handled = false
		if handled:
			viewport.set_input_as_handled()
		return

	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close_controls()
		viewport.set_input_as_handled()
		return
	var side := -1
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_B, JOY_BUTTON_START:
				close_controls()
			JOY_BUTTON_A:
				var focused := viewport.gui_get_focus_owner()
				if focused is Button and controls_box.is_ancestor_of(focused):
					(focused as Button).pressed.emit()
			JOY_BUTTON_DPAD_UP:
				side = SIDE_TOP
			JOY_BUTTON_DPAD_DOWN:
				side = SIDE_BOTTOM
			JOY_BUTTON_DPAD_LEFT:
				side = SIDE_LEFT
			JOY_BUTTON_DPAD_RIGHT:
				side = SIDE_RIGHT
			_:
				return
		viewport.set_input_as_handled()
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var ready_flag := stick_ready if event.axis == JOY_AXIS_LEFT_X else stick_ready_y
		if absf(event.axis_value) < 0.5:
			ready_flag = true
		elif ready_flag:
			ready_flag = false
			if event.axis == JOY_AXIS_LEFT_X:
				side = SIDE_RIGHT if event.axis_value > 0.0 else SIDE_LEFT
			else:
				side = SIDE_BOTTOM if event.axis_value > 0.0 else SIDE_TOP
		if event.axis == JOY_AXIS_LEFT_X:
			stick_ready = ready_flag
		else:
			stick_ready_y = ready_flag
		viewport.set_input_as_handled()
	if side >= 0:
		move_controls_focus(side)


func move_controls_focus(side: int) -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused == null or not controls_box.is_ancestor_of(focused):
		(binding_buttons[0][0] as Button).grab_focus()
		return
	var target := focused.find_valid_focus_neighbor(side as Side)
	if target != null and controls_box.is_ancestor_of(target):
		target.grab_focus()


# ---------------------------------------------------------------------------
# Achievements screen (inside the start menu)
# ---------------------------------------------------------------------------

func open_achievements() -> void:
	if menu_box == null or achievements_box != null:
		return
	menu_box.visible = false
	achievements_box = VBoxContainer.new()
	achievements_box.custom_minimum_size = Vector2(420, 0)
	achievements_box.add_theme_constant_override("separation", 10)
	menu_box.get_parent().add_child(achievements_box)

	var title := Label.new()
	title.text = "ACHIEVEMENTS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	achievements_box.add_child(title)

	for i in Achievements.LIST.size():
		achievements_box.add_child(make_achievement_row(Achievements.LIST[i], i))

	var back := Button.new()
	back.text = "BACK"
	back.custom_minimum_size = Vector2(0, 40)
	back.pressed.connect(close_achievements)
	achievements_box.add_child(back)
	achievements_box.add_child(make_hint("Esc / B: back"))
	back.grab_focus.call_deferred()


## One achievement: its difficulty colour, title, description and state.
func make_achievement_row(entry: Dictionary, level: int) -> PanelContainer:
	var unlocked := Achievements.is_unlocked(entry["id"])
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.08, 0.2, 0.9) if unlocked else Color(0.08, 0.06, 0.12, 0.9)
	style.border_color = Difficulty.color_of(level) if unlocked else Color(0.3, 0.3, 0.35)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)

	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(texts)
	var name_label := Label.new()
	name_label.text = entry["title"]
	name_label.add_theme_font_size_override("font_size", 20)
	name_label.add_theme_color_override("font_color",
		Difficulty.color_of(level) if unlocked else Color(0.6, 0.6, 0.65))
	texts.add_child(name_label)
	var description := Label.new()
	description.text = entry["description"]
	description.add_theme_font_size_override("font_size", 13)
	description.modulate = Color(1, 1, 1, 0.75 if unlocked else 0.5)
	texts.add_child(description)

	var state := Label.new()
	state.text = "UNLOCKED" if unlocked else "LOCKED"
	state.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	state.add_theme_font_size_override("font_size", 15)
	state.add_theme_color_override("font_color",
		Color(1.0, 0.85, 0.4) if unlocked else Color(0.45, 0.45, 0.5))
	row.add_child(state)
	return panel


func close_achievements() -> void:
	if achievements_box == null:
		return
	achievements_box.queue_free()
	achievements_box = null
	menu_box.visible = true
	achievements_button.grab_focus.call_deferred()


## A player's name field with their KEYBOARD / GAMEPAD button next to it.
func make_player_row(id: int, edit: LineEdit) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(edit)
	var device := Button.new()
	device.custom_minimum_size = Vector2(130, 38)
	device.pressed.connect(toggle_device.bind(id))
	row.add_child(device)
	device_buttons[id] = device
	return row


func toggle_device(id: int) -> void:
	wanted_devices[id] = "gamepad" if wanted_devices.get(id) == "keyboard" else "keyboard"
	refresh_controls()


## Device buttons and the controls text, for the mode and devices chosen.
func refresh_controls() -> void:
	for id in device_buttons:
		var button := device_buttons[id] as Button
		button.text = "GAMEPAD" if wanted_devices.get(id) == "gamepad" else "KEYBOARD"
		button.visible = wanted_count != 1  # alone, P1 can use both
	if controls_hint == null:
		return
	var keys_p1 := Players.describe_keys(1)
	var keys_p2 := Players.describe_keys(2)
	var pad := Players.describe_pad(1)
	var lines: Array = []
	if wanted_count == VERSUS_MODE:
		lines.append("First to 2 rounds wins. The sword deletes the other player's shots.")
	if wanted_count == 1:
		lines.append("Keyboard: %s (or arrows)" % keys_p1)
		lines.append("Gamepad: %s" % pad)
	else:
		var pad_index := 0
		for id in [1, 2]:
			if wanted_devices.get(id) == "gamepad":
				pad_index += 1
				lines.append("P%d: gamepad %d (%s)" % [id, pad_index, Players.describe_pad(id)])
			elif id == 1:
				var both_keys: bool = wanted_devices.get(2) == "keyboard"
				lines.append("P1: %s%s" % [keys_p1, "" if both_keys else " (or arrows)"])
			else:
				lines.append("P2: %s" % keys_p2)
	lines.append("Menu with pad: left/right = mode / difficulty, up/down + A = choose, Start = play")
	lines.append("Esc / Start: pause menu")
	controls_hint.text = "\n".join(lines)


func make_mode_button(text: String, group: ButtonGroup, pressed: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.button_group = group
	button.button_pressed = pressed
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0, 40)
	return button


func make_name_edit(placeholder: String, value: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.text = value
	edit.max_length = 12
	edit.custom_minimum_size = Vector2(0, 38)
	edit.text_submitted.connect(func(_text: String) -> void: start_game())
	return edit


func set_mode(mode: int) -> void:
	wanted_count = mode
	edit_two.get_parent().visible = mode != 1  # P2's row (name + device)
	# The difficulty doesn't change a 1 VS 1
	if difficulty_row != null:
		difficulty_row.visible = mode != VERSUS_MODE
	if difficulty_hint != null:
		difficulty_hint.visible = mode != VERSUS_MODE
	refresh_controls()


func start_game() -> void:
	Players.names[1] = clean_name(edit_one.text, "P1")
	Players.names[2] = clean_name(edit_two.text, "P2")
	Players.menu_done = true
	# A new mode or difficulty needs a fresh scene (players, records, spawns)
	var versus := wanted_count == VERSUS_MODE
	var count := 2 if versus else wanted_count
	var changed := count != Players.count or versus != Players.versus \
		or wanted_difficulty != Difficulty.level
	Players.count = count
	Players.versus = versus
	Difficulty.level = wanted_difficulty
	for id in wanted_devices:
		Players.devices[id] = wanted_devices[id]
	Players.save_config()
	Players.setup_inputs()  # the arrows may change hands
	menu_layer.queue_free()
	menu_layer = null
	menu_box = null
	achievements_box = null
	get_tree().paused = false
	if changed:
		get_tree().reload_current_scene()
		return
	for p in get_tree().get_nodes_in_group("player"):
		p.call("refresh_name")
	get_tree().call_group("run", "update_labels")


func clean_name(value: String, fallback: String) -> String:
	var trimmed := value.strip_edges()
	return fallback if trimmed.is_empty() else trimmed


func _input(event: InputEvent) -> void:
	if controls_box != null:
		controls_input(event)
		return
	if menu_layer == null:
		check_pause_input(event)
		return
	var viewport := get_viewport()
	if achievements_box != null:
		achievements_input(event)
		return
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_DPAD_LEFT:
			step_left_right(-1)
		elif event.button_index == JOY_BUTTON_DPAD_RIGHT:
			step_left_right(1)
		elif event.button_index == JOY_BUTTON_DPAD_UP:
			step_menu_focus(-1)
		elif event.button_index == JOY_BUTTON_DPAD_DOWN:
			step_menu_focus(1)
		elif event.button_index == JOY_BUTTON_A:
			# A presses the selected button (a device button or START);
			# on a name field it starts the game, like before
			var focused := viewport.gui_get_focus_owner()
			if focused is Button and menu_layer.is_ancestor_of(focused):
				(focused as Button).pressed.emit()
			else:
				start_game()
		elif event.button_index == JOY_BUTTON_START:
			start_game()
		else:
			return
		viewport.set_input_as_handled()
	elif event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_X:
		if absf(event.axis_value) < 0.5:
			stick_ready = true
		elif stick_ready:
			stick_ready = false
			step_left_right(1 if event.axis_value > 0.0 else -1)
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_Y:
		if absf(event.axis_value) < 0.5:
			stick_ready_y = true
		elif stick_ready_y:
			stick_ready_y = false
			step_menu_focus(1 if event.axis_value > 0.0 else -1)
			get_viewport().set_input_as_handled()


## Gamepad left/right in the start menu: on the difficulty row it changes the
## difficulty, anywhere else the mode (1 or 2 players).
func step_left_right(step: int) -> void:
	if difficulty_buttons.has(get_viewport().gui_get_focus_owner()):
		choose_difficulty(clampi(wanted_difficulty + step, 0, difficulty_buttons.size() - 1))
	else:
		choose_mode(clampi(wanted_count + step, 1, VERSUS_MODE))


## Gamepad and Esc in the ACHIEVEMENTS screen: A presses BACK, B / Start /
## Esc go back too.
func achievements_input(event: InputEvent) -> void:
	var back := false
	if event is InputEventJoypadButton and event.pressed:
		back = event.button_index in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START]
	elif event is InputEventKey and event.pressed and not event.echo:
		back = event.keycode == KEY_ESCAPE
	if back:
		close_achievements()
		get_viewport().set_input_as_handled()


## Gamepad up/down in the start menu: moves between the difficulty row, the
## device buttons, START and ACHIEVEMENTS (the name fields are skipped: they
## need a keyboard anyway).
func step_menu_focus(step: int) -> void:
	var stops: Array = []
	if not difficulty_buttons.is_empty() and difficulty_row.is_visible_in_tree():
		stops.append(difficulty_buttons[wanted_difficulty])
	for id in [1, 2]:
		var button := device_buttons.get(id) as Button
		if button != null and button.is_visible_in_tree():
			stops.append(button)
	stops.append(start_button)
	if achievements_button != null:
		stops.append(achievements_button)
	if controls_button != null:
		stops.append(controls_button)
	var focused := get_viewport().gui_get_focus_owner()
	if difficulty_buttons.has(focused):
		focused = difficulty_buttons[wanted_difficulty]
	var index := stops.find(focused)
	if index == -1:
		index = 0 if step > 0 else stops.size() - 1
	else:
		index = wrapi(index + step, 0, stops.size())
	(stops[index] as Control).grab_focus()


func check_pause_input(event: InputEvent) -> void:
	var viewport := get_viewport()
	if pause_layer != null and navigate_pause(event):
		viewport.set_input_as_handled()
		return
	var toggle := false
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		toggle = true
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_START:
			toggle = true
		elif event.button_index == JOY_BUTTON_B and pause_layer != null:
			toggle = true
	if toggle:
		toggle_pause()
		viewport.set_input_as_handled()


func navigate_pause(event: InputEvent) -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	if focused == null or not pause_layer.is_ancestor_of(focused):
		var first := pause_layer.find_children("*", "Button", true, false)
		if not first.is_empty():
			(first[0] as Button).grab_focus()
			focused = first[0] as Button
	var step := 0
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_A:
			if focused is Button:
				(focused as Button).pressed.emit()
			return true
		elif event.button_index == JOY_BUTTON_DPAD_UP:
			step = -1
		elif event.button_index == JOY_BUTTON_DPAD_DOWN:
			step = 1
	elif event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_Y:
		if absf(event.axis_value) < 0.5:
			stick_ready = true
		elif stick_ready:
			stick_ready = false
			step = 1 if event.axis_value > 0.0 else -1
	if step == 0 or focused == null:
		return false
	var target: Control = focused.find_next_valid_focus() if step > 0 else focused.find_prev_valid_focus()
	if target != null:
		target.grab_focus()
	return true


func toggle_pause() -> void:
	if result_open:
		return  # the match is over: pick REMATCH or MAIN MENU
	if victory_open:
		continue_endless()
		return
	if pause_layer != null:
		resume_game()
	else:
		open_pause()


func open_pause() -> void:
	var box := make_menu_layer("PAUSED", Color(0.85, 0.7, 1.0))
	var resume := make_pause_button("RESUME", resume_game)
	box.add_child(resume)
	box.add_child(make_pause_button("RESTART", restart_run))
	var controls := Button.new()
	controls.text = "CONTROLS"
	controls.custom_minimum_size = Vector2(0, 42)
	controls.pressed.connect(func() -> void: open_controls(box, controls))
	box.add_child(controls)
	box.add_child(make_pause_button("MAIN MENU", back_to_menu))
	box.add_child(make_pause_button("QUIT", quit_game))
	box.add_child(make_hint("Esc / Start: resume"))
	resume.grab_focus.call_deferred()


## Pauses the game and opens a centred menu panel (pause_layer, so the
## gamepad navigation works on it). Returns the box to put the content in.
func make_menu_layer(title_text: String, title_color: Color) -> VBoxContainer:
	get_tree().paused = true
	pause_layer = CanvasLayer.new()
	pause_layer.layer = 90
	pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS

	var background := ColorRect.new()
	background.color = Color(0.04, 0.02, 0.08, 0.8)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_layer.add_child(background)

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_layer.add_child(centre)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(280, 0)
	box.add_theme_constant_override("separation", 10)
	centre.add_child(box)

	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", title_color)
	box.add_child(title)
	add_child(pause_layer)
	return box


func make_hint(text: String) -> Label:
	var hint := Label.new()
	hint.text = text
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 13)
	hint.modulate = Color(1, 1, 1, 0.65)
	return hint


## The end of the run (after the final boss). "stats" comes from the
## RunManager: time, score, scores (player id -> points), new_record.
func show_victory(stats: Dictionary) -> void:
	if pause_layer != null:
		close_pause()
	victory_open = true
	var box := make_menu_layer("RUN COMPLETE", Color(1.0, 0.85, 0.4))
	box.custom_minimum_size = Vector2(340, 0)

	var difficulty := Label.new()
	difficulty.text = Difficulty.name_of()
	difficulty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	difficulty.add_theme_font_size_override("font_size", 18)
	difficulty.add_theme_color_override("font_color", Difficulty.color_of())
	box.add_child(difficulty)

	var lines: Array = ["TIME   %s" % stats.get("time", ""), "SCORE   %d" % int(stats.get("score", 0))]
	if Players.count > 1:
		var scores: Dictionary = stats.get("scores", {})
		for id in range(1, Players.count + 1):
			lines.append("%s   %d" % [Players.name_of(id), int(scores.get(id, 0))])
	for text in lines:
		var label := Label.new()
		label.text = text
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 20)
		box.add_child(label)
	if stats.get("new_record", false):
		var record := Label.new()
		record.text = "NEW RECORD!"
		record.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		record.add_theme_font_size_override("font_size", 22)
		record.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
		box.add_child(record)
		var tween := record.create_tween().set_loops()
		tween.tween_property(record, "modulate:a", 0.4, 0.4)
		tween.tween_property(record, "modulate:a", 1.0, 0.4)
	var achievement := str(stats.get("achievement", ""))
	if not achievement.is_empty():
		var unlocked := Label.new()
		unlocked.text = "ACHIEVEMENT UNLOCKED: %s" % achievement
		unlocked.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		unlocked.add_theme_font_size_override("font_size", 18)
		unlocked.add_theme_color_override("font_color", Difficulty.color_of())
		box.add_child(unlocked)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	box.add_child(spacer)
	var keep_going := make_pause_button("CONTINUE (ENDLESS)", continue_endless)
	box.add_child(keep_going)
	box.add_child(make_pause_button("RESTART", restart_run))
	box.add_child(make_pause_button("MAIN MENU", back_to_menu))
	box.add_child(make_hint("Esc / Start: continue"))
	keep_going.grab_focus.call_deferred()


## 1 VS 1: the end of the match (versus_manager.gd). "wins" is
## player id -> rounds won.
func show_match_result(winner_id: int, wins: Dictionary) -> void:
	if pause_layer != null:
		close_pause()
	result_open = true
	var color := p1_tint if winner_id == 1 else p2_tint
	var box := make_menu_layer("%s WINS" % Players.name_of(winner_id), color)
	box.custom_minimum_size = Vector2(340, 0)
	var score := Label.new()
	score.text = "%s   %d  -  %d   %s" % [Players.name_of(1), int(wins.get(1, 0)),
		int(wins.get(2, 0)), Players.name_of(2)]
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score.add_theme_font_size_override("font_size", 22)
	box.add_child(score)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	box.add_child(spacer)
	var rematch := make_pause_button("REMATCH", restart_run)
	box.add_child(rematch)
	box.add_child(make_pause_button("MAIN MENU", back_to_menu))
	rematch.grab_focus.call_deferred()


func continue_endless() -> void:
	victory_open = false
	close_pause()
	var run := get_tree().get_first_node_in_group("run")
	if run != null:
		run.call("continue_endless")


func make_pause_button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 42)
	button.pressed.connect(action)
	return button


func close_pause() -> void:
	victory_open = false
	result_open = false
	if pause_layer != null:
		pause_layer.queue_free()
		pause_layer = null
	get_tree().paused = false


func resume_game() -> void:
	close_pause()


func restart_run() -> void:
	close_pause()
	get_tree().reload_current_scene()


func back_to_menu() -> void:
	Players.menu_done = false
	close_pause()
	get_tree().reload_current_scene()


func quit_game() -> void:
	get_tree().quit()


func choose_mode(mode: int) -> void:
	button_one.set_pressed_no_signal(mode == 1)
	button_two.set_pressed_no_signal(mode == 2)
	button_versus.set_pressed_no_signal(mode == VERSUS_MODE)
	set_mode(mode)


func _unhandled_input(event: InputEvent) -> void:
	if menu_layer != null or pause_layer != null or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F2:
		Players.count = 3 - Players.count
		Players.versus = false
		Players.save_config()
		get_tree().reload_current_scene()
