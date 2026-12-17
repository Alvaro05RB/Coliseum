extends Node

@export var p1_tint: Color = Color(0.8, 0.92, 1.0)
@export var p2_tint: Color = Color(1.0, 0.62, 0.45)
@export var p2_spawn_offset: Vector2 = Vector2(90.0, 0.0)
@export var p3_tint: Color = Color(0.55, 1.0, 0.62)
@export var p4_tint: Color = Color(1.0, 0.78, 0.38)

var menu_layer: CanvasLayer = null
var pause_layer: CanvasLayer = null
var victory_open: bool = false  # the pause layer is the victory screen
var player_edits: Dictionary = {}
var player_rows: Dictionary = {}
var count_selector: OptionButton = null
var difficulty_selector: OptionButton = null
var settings_layer: CanvasLayer = null
var settings_box: VBoxContainer = null
var settings_player_selector: OptionButton = null
var settings_scheme_selector: OptionButton = null
var settings_status: Label = null
var tutorial_layer: CanvasLayer = null
var tutorial_view: Control = null
var tutorial_profile_selector: OptionButton = null
var tutorial_diagrams: Array[Control] = []
var rebinding_action: String = ""
var rebinding_scheme: String = "keyboard"
var rebinding_player: int = 1
var device_buttons: Dictionary = {}  # player id -> KEYBOARD / GAMEPAD button
var wanted_devices: Dictionary = {}
var start_button: Button = null
var controls_menu_button: Button = null
var tutorial_menu_button: Button = null
var controls_hint: Label = null
var wanted_count: int = 2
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
	if hud != null:
		create_score_labels(hud)
	if Players.count >= 2:
		p1.tint = tint_for(1)
		for id in range(2, Players.count + 1):
			build_additional_player(p1, id)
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
		label.add_theme_color_override("font_color", tint_for(id))
		label.add_theme_color_override("font_outline_color", Color(0.1, 0.03, 0.15))
		label.add_theme_constant_override("outline_size", 4)
		label.anchor_left = 1.0
		label.anchor_right = 1.0
		label.offset_left = -320.0
		label.offset_right = -20.0
		label.offset_top = 118.0 + (id - 1) * 22.0
		label.offset_bottom = 140.0 + (id - 1) * 22.0
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		Players.labels[id] = label
		hud.add_child.call_deferred(label)


func build_additional_player(p1: Player, id: int) -> void:
	var parent := p1.get_parent()
	var hud := parent.get_node("HUD") as CanvasLayer

	var player_tint := tint_for(id)
	var shadow := parent.get_node("RewindShadow").duplicate() as AnimatedSprite2D
	shadow.name = "RewindShadow%d" % id
	shadow.modulate = Color(player_tint.r * 1.2, player_tint.g * 1.0, player_tint.b * 1.2, 0.7)
	var tether := parent.get_node("RewindTether").duplicate() as Line2D
	tether.name = "RewindTether%d" % id

	var label := hud.get_node("HPLabel").duplicate() as Label
	label.name = "HPLabel%d" % id
	label.add_theme_color_override("font_color", player_tint)
	var bar := hud.get_node("HPBar").duplicate() as ProgressBar
	bar.name = "HPBar%d" % id
	var fill := (bar.get_theme_stylebox("fill") as StyleBoxFlat).duplicate() as StyleBoxFlat
	fill.bg_color = player_tint
	bar.add_theme_stylebox_override("fill", fill)
	var buffs := hud.get_node("Buffs").duplicate() as VBoxContainer
	buffs.name = "Buffs%d" % id
	configure_player_hud(label, bar, buffs, id)

	var p2 := p1.duplicate() as Player
	p2.name = "Player%d" % id
	p2.player_id = id
	p2.tint = player_tint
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
	place_additional_player.call_deferred(p1, p2, id)


func tint_for(id: int) -> Color:
	match id:
		1:
			return p1_tint
		2:
			return p2_tint
		3:
			return p3_tint
		_:
			return p4_tint


func configure_player_hud(label: Label, bar: ProgressBar, buffs: VBoxContainer, id: int) -> void:
	label.anchor_left = 0.0 if id == 2 else 1.0
	label.anchor_right = label.anchor_left
	bar.anchor_left = label.anchor_left
	bar.anchor_right = label.anchor_left
	buffs.anchor_left = label.anchor_left
	buffs.anchor_right = label.anchor_left
	if id == 2:
		label.anchor_top = 1.0
		label.anchor_bottom = 1.0
		label.offset_left = 20.0
		label.offset_right = 60.0
		label.offset_top = -42.0
		label.offset_bottom = -16.0
		bar.anchor_top = 1.0
		bar.anchor_bottom = 1.0
		bar.offset_left = 56.0
		bar.offset_right = 336.0
		bar.offset_top = -40.0
		bar.offset_bottom = -18.0
		buffs.anchor_top = 1.0
		buffs.anchor_bottom = 1.0
		buffs.offset_left = 56.0
		buffs.offset_right = 230.0
		buffs.offset_top = -132.0
		buffs.offset_bottom = -48.0
	else:
		label.anchor_top = 1.0 if id == 4 else 0.0
		label.anchor_bottom = label.anchor_top
		label.offset_left = -340.0
		label.offset_right = -300.0
		label.offset_top = -42.0 if id == 4 else 14.0
		label.offset_bottom = -16.0 if id == 4 else 40.0
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		bar.anchor_top = label.anchor_top
		bar.anchor_bottom = label.anchor_top
		bar.offset_left = -296.0
		bar.offset_right = -16.0
		bar.offset_top = -40.0 if id == 4 else 16.0
		bar.offset_bottom = -18.0 if id == 4 else 38.0
		buffs.anchor_top = label.anchor_top
		buffs.anchor_bottom = label.anchor_top
		buffs.offset_left = -230.0
		buffs.offset_right = -56.0
		buffs.offset_top = -132.0 if id == 4 else 44.0
		buffs.offset_bottom = -48.0 if id == 4 else 110.0
		for row in buffs.get_children():
			if row is HBoxContainer:
				(row as HBoxContainer).alignment = BoxContainer.ALIGNMENT_END


func place_additional_player(p1: Player, player: Player, id: int) -> void:
	var offset: Vector2 = p2_spawn_offset
	if id == 3:
		offset = Vector2(-90.0, 0.0)
	elif id == 4:
		offset = Vector2(0.0, 90.0)
	player.global_position = p1.global_position + offset


func show_menu() -> void:
	get_tree().paused = true
	wanted_count = Players.count
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 100
	menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS

	var background := ColorRect.new()
	background.color = Color(0.025, 0.015, 0.045, 1.0)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(background)

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(centre)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(520, 0)
	box.add_theme_constant_override("separation", 8)
	centre.add_child(box)

	var title := Label.new()
	title.text = "COLISEUM"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color(0.85, 0.7, 1.0))
	box.add_child(title)

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	var mode_label := Label.new()
	mode_label.text = "PLAYERS"
	mode_row.add_child(mode_label)
	count_selector = OptionButton.new()
	count_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for count in range(1, 5):
		count_selector.add_item("%d PLAYER%s" % [count, "" if count == 1 else "S"])
	count_selector.select(Players.count - 1)
	count_selector.item_selected.connect(func(index: int) -> void: set_mode(index + 1))
	mode_row.add_child(count_selector)
	box.add_child(mode_row)

	var difficulty_row := HBoxContainer.new()
	difficulty_row.add_theme_constant_override("separation", 8)
	var difficulty_label := Label.new()
	difficulty_label.text = "DIFFICULTY"
	difficulty_row.add_child(difficulty_label)
	difficulty_selector = OptionButton.new()
	difficulty_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	difficulty_selector.add_item("NORMAL")
	difficulty_selector.add_item("TRYHARD")
	difficulty_selector.select(1 if Players.difficulty == "tryhard" else 0)
	difficulty_row.add_child(difficulty_selector)
	box.add_child(difficulty_row)

	wanted_devices = Players.devices.duplicate()
	player_edits.clear()
	player_rows.clear()
	device_buttons.clear()
	for id in range(1, 5):
		var edit := make_name_edit("Player %d name" % id, Players.name_of(id))
		player_edits[id] = edit
		var row := make_player_row(id, edit)
		player_rows[id] = row
		box.add_child(row)

	controls_menu_button = Button.new()
	controls_menu_button.text = "CHANGE CONTROLS"
	controls_menu_button.pressed.connect(show_controls_menu)
	box.add_child(controls_menu_button)
	tutorial_menu_button = Button.new()
	tutorial_menu_button.text = "HOW TO PLAY"
	tutorial_menu_button.pressed.connect(show_tutorial)
	box.add_child(tutorial_menu_button)

	start_button = Button.new()
	start_button.text = "START"
	start_button.custom_minimum_size = Vector2(0, 44)
	start_button.pressed.connect(start_game)
	box.add_child(start_button)

	controls_hint = Label.new()
	controls_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls_hint.add_theme_font_size_override("font_size", 13)
	controls_hint.modulate = Color(1, 1, 1, 0.65)
	box.add_child(controls_hint)

	add_child(menu_layer)
	set_mode(wanted_count)
	player_edits[1].grab_focus.call_deferred()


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
	var setup_error := device_setup_error()
	if start_button != null:
		start_button.disabled = not setup_error.is_empty()
	for id in range(1, 5):
		var row := player_rows.get(id) as Control
		if row != null:
			row.visible = id <= wanted_count
		var button := device_buttons[id] as Button
		if button != null:
			button.text = "GAMEPAD" if wanted_devices.get(id) == "gamepad" else "KEYBOARD"
			button.visible = wanted_count > 1 and id <= wanted_count
	if controls_hint == null:
		return
	var pad := "stick, A jump, X attack, B dash, Y rewind"
	var lines: Array = []
	var pad_index := 0
	for id in range(1, wanted_count + 1):
		if wanted_devices.get(id) == "gamepad":
			pad_index += 1
			lines.append("P%d: gamepad %d (%s)" % [id, pad_index, pad])
		else:
			lines.append("P%d keyboard (rebind in CHANGE CONTROLS)" % id)
	if wanted_count == 1:
		lines.append("P1 can also use the first connected gamepad")
	if wanted_count > 2:
		lines.append("Use gamepads for players 3 and 4")
	if not setup_error.is_empty():
		lines.append(setup_error)
	lines.append("Menu with pad: left/right = mode, up/down + A = choose, Start = play")
	lines.append("Esc / Start: pause menu")
	controls_hint.text = "\n".join(lines)


func make_name_edit(placeholder: String, value: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.text = value
	edit.max_length = 12
	edit.custom_minimum_size = Vector2(0, 38)
	edit.text_submitted.connect(func(_text: String) -> void: start_game())
	return edit


func set_mode(mode: int) -> void:
	wanted_count = clampi(mode, 1, 4)
	if wanted_count > 2:
		for id in range(3, 5):
			wanted_devices[id] = "gamepad"
	if count_selector != null:
		count_selector.select(wanted_count - 1)
	refresh_controls()


func start_game() -> void:
	var setup_error := device_setup_error()
	if not setup_error.is_empty():
		controls_hint.text = setup_error
		return
	for id in range(1, 5):
		Players.names[id] = clean_name((player_edits[id] as LineEdit).text, "P%d" % id)
	Players.menu_done = true
	var changed := wanted_count != Players.count
	Players.count = wanted_count
	Players.difficulty = "tryhard" if difficulty_selector.selected == 1 else "normal"
	for id in wanted_devices:
		Players.devices[id] = wanted_devices[id]
	Players.save_config()
	Players.setup_inputs()  # the arrows may change hands
	menu_layer.queue_free()
	menu_layer = null
	get_tree().paused = false
	if changed:
		get_tree().reload_current_scene()
		return
	for p in get_tree().get_nodes_in_group("player"):
		p.call("refresh_name")
	get_tree().call_group("run", "update_labels")


func device_setup_error() -> String:
	if wanted_count <= 1:
		return ""
	var keyboard_count := 0
	var gamepad_count := 0
	for id in range(1, wanted_count + 1):
		if wanted_devices.get(id, "keyboard") == "gamepad":
			gamepad_count += 1
		else:
			keyboard_count += 1
	if keyboard_count > 2:
		return "Only two players can share one keyboard. Set the others to GAMEPAD."
	var connected_gamepads := Input.get_connected_joypads().size()
	if gamepad_count > connected_gamepads:
		return "Connect %d more gamepad(s), or change the device selections." % (gamepad_count - connected_gamepads)
	return ""


func show_controls_menu() -> void:
	if settings_layer != null:
		return
	settings_layer = CanvasLayer.new()
	settings_layer.layer = 110
	settings_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var background := ColorRect.new()
	background.color = Color(0.03, 0.02, 0.08, 0.96)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	settings_layer.add_child(background)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	settings_layer.add_child(centre)
	settings_box = VBoxContainer.new()
	settings_box.custom_minimum_size = Vector2(520, 0)
	settings_box.add_theme_constant_override("separation", 8)
	centre.add_child(settings_box)
	var title := Label.new()
	title.text = "PLAYER CONTROL MAPPING"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	settings_box.add_child(title)
	settings_player_selector = OptionButton.new()
	for id in range(1, 5):
		settings_player_selector.add_item("PLAYER %d PROFILE" % id)
	settings_player_selector.item_selected.connect(func(index: int) -> void:
		rebinding_player = index + 1
		refresh_controls_menu())
	settings_box.add_child(settings_player_selector)
	settings_scheme_selector = OptionButton.new()
	settings_scheme_selector.add_item("KEYBOARD")
	settings_scheme_selector.add_item("GAMEPAD")
	settings_scheme_selector.item_selected.connect(func(index: int) -> void:
		rebinding_scheme = "gamepad" if index == 1 else "keyboard"
		refresh_controls_menu())
	settings_box.add_child(settings_scheme_selector)
	settings_status = Label.new()
	settings_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	settings_status.text = "Each player has a saved profile. Left stick stays analog."
	settings_box.add_child(settings_status)
	add_child(settings_layer)
	refresh_controls_menu()


func refresh_controls_menu() -> void:
	if settings_box == null:
		return
	for child in settings_box.get_children():
		if child is HBoxContainer or (child is Button and child.text == "BACK"):
			child.queue_free()
	var labels := {
		"move_left": "MOVE LEFT", "move_right": "MOVE RIGHT", "jump": "JUMP",
		"attack": "ATTACK", "dash": "DASH", "rewind": "REWIND",
	}
	var actions: Array = Players.PLAYER_ACTIONS if rebinding_scheme == "keyboard" else Players.PAD_ACTIONS
	for action in actions:
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = labels[action]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var button := Button.new()
		button.text = Players.key_binding_name(rebinding_player, action) if rebinding_scheme == "keyboard" else Players.pad_button_name(int(Players.pad_bindings[rebinding_player][action]))
		button.pressed.connect(begin_rebind.bind(action, rebinding_scheme))
		row.add_child(button)
		settings_box.add_child(row)
	var back := Button.new()
	back.text = "BACK"
	back.pressed.connect(close_controls_menu)
	settings_box.add_child(back)


func begin_rebind(action: String, scheme: String) -> void:
	rebinding_action = action
	rebinding_scheme = scheme
	settings_status.text = "Press a new %s input for %s (Esc cancels)." % [rebinding_scheme, action.replace("_", " ").to_upper()]


func close_controls_menu() -> void:
	if settings_layer != null:
		settings_layer.queue_free()
	settings_layer = null
	settings_box = null
	settings_player_selector = null
	settings_scheme_selector = null
	settings_status = null
	rebinding_action = ""


func show_tutorial() -> void:
	if tutorial_layer != null:
		return
	tutorial_layer = CanvasLayer.new()
	tutorial_layer.layer = 120
	tutorial_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(tutorial_layer)
	tutorial_view = Control.new()
	tutorial_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	tutorial_view.process_mode = Node.PROCESS_MODE_ALWAYS
	tutorial_view.mouse_filter = Control.MOUSE_FILTER_STOP
	tutorial_layer.add_child(tutorial_view)
	var background := ColorRect.new()
	background.color = Color(0.025, 0.015, 0.05, 0.94)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	tutorial_view.add_child(background)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	tutorial_view.add_child(centre)
	var panel := PanelContainer.new()
	var viewport_size := get_viewport().get_visible_rect().size
	var panel_size := Vector2(minf(1020.0, viewport_size.x - 24.0), minf(590.0, viewport_size.y - 24.0))
	panel.custom_minimum_size = panel_size
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#100b1b")
	panel_style.border_color = Color("#79539b")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(12)
	panel.add_theme_stylebox_override("panel", panel_style)
	centre.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 5)
	margin.add_child(content)
	var title := Label.new()
	title.text = "HOW TO PLAY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color("#f4edff"))
	content.add_child(title)
	var profile_row := HBoxContainer.new()
	profile_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var profile_label := Label.new()
	profile_label.text = "SHOW PROFILE:"
	profile_row.add_child(profile_label)
	tutorial_profile_selector = OptionButton.new()
	for id in range(1, 5):
		tutorial_profile_selector.add_item("PLAYER %d" % id)
	tutorial_profile_selector.item_selected.connect(update_tutorial_diagrams)
	profile_row.add_child(tutorial_profile_selector)
	content.add_child(profile_row)
	var diagrams := HBoxContainer.new()
	diagrams.add_theme_constant_override("separation", 10)
	content.add_child(diagrams)
	tutorial_diagrams.clear()
	var diagram_height := clampf(viewport_size.y - 230.0, 160.0, 315.0)
	for scheme in ["keyboard", "gamepad"]:
		var diagram := Control.new()
		diagram.set_script(load("res://Scripts/how_to_play_diagram.gd"))
		diagram.set("scheme", scheme)
		diagram.set("player_id", 1)
		diagram.custom_minimum_size = Vector2((panel_size.x - 58.0) / 2.0, diagram_height)
		diagram.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		diagram.size_flags_vertical = Control.SIZE_EXPAND_FILL
		diagram.queue_redraw()
		diagrams.add_child(diagram)
		tutorial_diagrams.append(diagram)
	var help := Label.new()
	help.text = "Move, jump and attack. Dash to evade; rewind to recover health. Parry with Melee. Watch for traps; collect power-ups."
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_font_size_override("font_size", 14)
	content.add_child(help)
	var close := Button.new()
	close.text = "BACK"
	close.pressed.connect(close_tutorial)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content.add_child(close)
	tutorial_profile_selector.grab_focus()


func update_tutorial_diagrams(index: int) -> void:
	for diagram in tutorial_diagrams:
		diagram.set("player_id", index + 1)
		diagram.queue_redraw()


func close_tutorial() -> void:
	if tutorial_layer != null:
		tutorial_layer.queue_free()
	tutorial_layer = null
	tutorial_view = null
	tutorial_profile_selector = null
	tutorial_diagrams.clear()


func clean_name(value: String, fallback: String) -> String:
	var trimmed := value.strip_edges()
	return fallback if trimmed.is_empty() else trimmed


func _input(event: InputEvent) -> void:
	if tutorial_view != null and tutorial_view.visible:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			close_tutorial()
			get_viewport().set_input_as_handled()
		elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
			close_tutorial()
			get_viewport().set_input_as_handled()
		elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT] and tutorial_profile_selector != null:
			var direction := -1 if event.button_index == JOY_BUTTON_DPAD_LEFT else 1
			tutorial_profile_selector.select(wrapi(tutorial_profile_selector.selected + direction, 0, tutorial_profile_selector.item_count))
			update_tutorial_diagrams(tutorial_profile_selector.selected)
			get_viewport().set_input_as_handled()
		return
	if settings_layer != null:
		if rebinding_action != "":
			if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
				rebinding_action = ""
				settings_status.text = "Rebinding cancelled."
				refresh_controls_menu()
				get_viewport().set_input_as_handled()
				return
			if rebinding_scheme == "keyboard" and event is InputEventKey and event.pressed and not event.echo:
				var physical_key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
				if Players.rebind_key(rebinding_player, rebinding_action, physical_key):
					settings_status.text = "Binding saved."
					rebinding_action = ""
					refresh_controls_menu()
				else:
					settings_status.text = "That key is already assigned."
					rebinding_action = ""
					refresh_controls_menu()
				get_viewport().set_input_as_handled()
				return
			elif rebinding_scheme == "gamepad" and event is InputEventJoypadButton and event.pressed:
				if Players.rebind_pad_button(rebinding_player, rebinding_action, event.button_index):
					settings_status.text = "Controller mapping saved."
				else:
					settings_status.text = "That button is already assigned."
				rebinding_action = ""
				refresh_controls_menu()
				get_viewport().set_input_as_handled()
				return
			else:
				return
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			close_controls_menu()
			get_viewport().set_input_as_handled()
		elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
			close_controls_menu()
			get_viewport().set_input_as_handled()
		return
	if menu_layer == null:
		check_pause_input(event)
		return
	var viewport := get_viewport()
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_DPAD_LEFT:
			navigate_menu_horizontal(-1)
		elif event.button_index == JOY_BUTTON_DPAD_RIGHT:
			navigate_menu_horizontal(1)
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
			navigate_menu_horizontal(1 if event.axis_value > 0.0 else -1)
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_Y:
		if absf(event.axis_value) < 0.5:
			stick_ready_y = true
		elif stick_ready_y:
			stick_ready_y = false
			step_menu_focus(1 if event.axis_value > 0.0 else -1)
			get_viewport().set_input_as_handled()


func navigate_menu_horizontal(direction: int) -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused == difficulty_selector:
		difficulty_selector.select(wrapi(difficulty_selector.selected + direction, 0, difficulty_selector.item_count))
	else:
		choose_mode(wanted_count + direction)


## Gamepad up/down in the start menu: moves between the device buttons and
## START (the name fields are skipped: they need a keyboard anyway).
func step_menu_focus(step: int) -> void:
	var stops: Array = [count_selector, difficulty_selector]
	for id in range(1, 5):
		var button := device_buttons.get(id) as Button
		if button != null and button.is_visible_in_tree():
			stops.append(button)
	stops.append(controls_menu_button)
	stops.append(tutorial_menu_button)
	stops.append(start_button)
	var index := stops.find(get_viewport().gui_get_focus_owner())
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
	box.add_child(make_pause_button("HOW TO PLAY", show_tutorial))
	box.add_child(make_pause_button("CHANGE CONTROLS", show_controls_menu))
	box.add_child(make_pause_button("RESTART", restart_run))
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
	background.color = Color(0.025, 0.015, 0.045, 1.0)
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

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	box.add_child(spacer)
	var keep_going := make_pause_button("CONTINUE (ENDLESS)", continue_endless)
	box.add_child(keep_going)
	box.add_child(make_pause_button("RESTART", restart_run))
	box.add_child(make_pause_button("MAIN MENU", back_to_menu))
	box.add_child(make_hint("Esc / Start: continue"))
	keep_going.grab_focus.call_deferred()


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
	set_mode(mode)


func _unhandled_input(event: InputEvent) -> void:
	if menu_layer != null or pause_layer != null or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F2:
		Players.count = Players.count % 4 + 1
		Players.save_config()
		get_tree().reload_current_scene()
