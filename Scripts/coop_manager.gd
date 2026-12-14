extends Node

@export var p1_tint: Color = Color(0.8, 0.92, 1.0)
@export var p2_tint: Color = Color(1.0, 0.62, 0.45)
@export var p2_spawn_offset: Vector2 = Vector2(90.0, 0.0)

var menu_layer: CanvasLayer = null
var pause_layer: CanvasLayer = null
var victory_open: bool = false  # the pause layer is the victory screen
var edit_one: LineEdit = null
var edit_two: LineEdit = null
var button_one: Button = null
var button_two: Button = null
var wanted_count: int = 2
var stick_ready: bool = true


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
		p1.tint = p1_tint
		build_second_player(p1)
	if not Players.menu_done:
		show_menu()
	else:
		# A reload can come from a paused tree; never start a run frozen
		get_tree().paused = false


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
	wanted_count = Players.count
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
	box.custom_minimum_size = Vector2(380, 0)
	box.add_theme_constant_override("separation", 12)
	centre.add_child(box)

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
	button_one = make_mode_button("1 PLAYER", group, Players.count == 1)
	button_two = make_mode_button("2 PLAYERS", group, Players.count == 2)
	modes.add_child(button_one)
	modes.add_child(button_two)
	button_one.pressed.connect(set_mode.bind(1))
	button_two.pressed.connect(set_mode.bind(2))

	edit_one = make_name_edit("Player 1 name", Players.name_of(1))
	edit_two = make_name_edit("Player 2 name", Players.name_of(2))
	box.add_child(edit_one)
	box.add_child(edit_two)
	edit_two.visible = Players.count == 2

	var start := Button.new()
	start.text = "START"
	start.custom_minimum_size = Vector2(0, 44)
	start.pressed.connect(start_game)
	box.add_child(start)

	var hint := Label.new()
	hint.text = "P1: A/D move, W jump, J attack, Shift dash, C rewind\nP2: arrows, . attack, / dash, , rewind\nGamepads: pad 1 = P1, pad 2 = P2 (stick, A jump, X attack, B dash, Y rewind)\nMenu with pad: left/right = mode, A = start\nEsc / Start: pause menu"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 13)
	hint.modulate = Color(1, 1, 1, 0.65)
	box.add_child(hint)

	add_child(menu_layer)
	edit_one.grab_focus.call_deferred()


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
	edit_two.visible = mode == 2


func start_game() -> void:
	Players.names[1] = clean_name(edit_one.text, "P1")
	Players.names[2] = clean_name(edit_two.text, "P2")
	Players.menu_done = true
	var changed := wanted_count != Players.count
	Players.count = wanted_count
	Players.save_config()
	menu_layer.queue_free()
	menu_layer = null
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
	if menu_layer == null:
		check_pause_input(event)
		return
	var viewport := get_viewport()
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_DPAD_LEFT:
			choose_mode(1)
		elif event.button_index == JOY_BUTTON_DPAD_RIGHT:
			choose_mode(2)
		elif event.button_index == JOY_BUTTON_A or event.button_index == JOY_BUTTON_START:
			start_game()
		else:
			return
		viewport.set_input_as_handled()
	elif event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_X:
		if absf(event.axis_value) < 0.5:
			stick_ready = true
		elif stick_ready:
			stick_ready = false
			choose_mode(2 if event.axis_value > 0.0 else 1)
			get_viewport().set_input_as_handled()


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
	button_one.set_pressed_no_signal(mode == 1)
	button_two.set_pressed_no_signal(mode == 2)
	set_mode(mode)


func _unhandled_input(event: InputEvent) -> void:
	if menu_layer != null or pause_layer != null or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F2:
		Players.count = 3 - Players.count
		Players.save_config()
		get_tree().reload_current_scene()
