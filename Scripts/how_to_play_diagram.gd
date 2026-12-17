extends Control

@export_enum("keyboard", "gamepad") var scheme: String = "keyboard"
var player_id: int = 1

const ACTIONS := ["move_left", "move_right", "jump", "attack", "dash", "rewind"]
const ACTION_LABELS := ["MOVE LEFT", "MOVE RIGHT", "JUMP", "ATTACK", "DASH", "REWIND"]
const COLORS := [
	Color("#74d8f4"), Color("#62b9ed"), Color("#b69aff"),
	Color("#f0d071"), Color("#f49a82"), Color("#cf8ef0"),
]


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	draw_style_box(make_style_box(Color("#181121"), Color("#49375a"), 10), Rect2(Vector2.ZERO, size))
	draw_string(font, Vector2(18, 30), "KEYBOARD" if scheme == "keyboard" else "GAMEPAD", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#f4edff"))
	if scheme == "keyboard":
		draw_keyboard_icon()
	else:
		draw_gamepad_icon()
	draw_line(Vector2(18, 42), Vector2(size.x - 18, 42), Color("#59436d"), 2.0)
	draw_mappings(font)


func draw_mappings(font: Font) -> void:
	var row_step := clampf((size.y - 62.0) / ACTIONS.size(), 24.0, 35.0)
	var key_height := minf(26.0, row_step - 3.0)
	var key_width := 82.0 if scheme == "keyboard" else 94.0
	var key_x := 24.0
	var label_x := key_x + key_width + 46.0
	for index in ACTIONS.size():
		var action: String = ACTIONS[index]
		var value := ""
		if scheme == "keyboard":
			value = OS.get_keycode_string(int(Players.key_bindings[player_id][action])).to_upper()
		else:
			value = Players.pad_button_name(int(Players.pad_bindings[player_id][action]))
		var y := 55.0 + row_step * index
		var key_rect := Rect2(key_x, y, key_width, key_height)
		var accent: Color = COLORS[index]
		draw_style_box(make_style_box(Color("#241a31"), accent, 6), key_rect)
		var text_size := 11 if scheme == "gamepad" or value.length() > 5 else 14
		draw_string(font, Vector2(key_x + 5.0, y + key_height * 0.72), value, HORIZONTAL_ALIGNMENT_CENTER, key_width - 10.0, text_size, Color("#fbf8ff"))
		var line_y := y + key_height * 0.5
		draw_line(Vector2(key_x + key_width, line_y), Vector2(label_x - 12.0, line_y), accent, 2.0)
		draw_circle(Vector2(label_x - 12.0, line_y), 3.0, accent)
		draw_string(font, Vector2(label_x, line_y + 5.0), ACTION_LABELS[index], HORIZONTAL_ALIGNMENT_LEFT, size.x - label_x - 14.0, 13, Color("#e9e1ef"))


func draw_keyboard_icon() -> void:
	var rect := Rect2(size.x - 124.0, 8.0, 104.0, 27.0)
	draw_style_box(make_style_box(Color("#241a31"), Color("#8d70a4"), 4), rect)
	for row in 3:
		var count := 9 - row
		for column in count:
			var x := rect.position.x + 7.0 + float(column) * 9.5 + float(row) * 4.0
			var y := rect.position.y + 4.0 + float(row) * 7.0
			draw_rect(Rect2(Vector2(x, y), Vector2(7.0, 4.0)), Color("#a58eb7"), true)


func draw_gamepad_icon() -> void:
	var rect := Rect2(size.x - 132.0, 7.0, 112.0, 29.0)
	draw_style_box(make_style_box(Color("#241a31"), Color("#8d70a4"), 12), rect)
	draw_circle(rect.position + Vector2(17, 26), 10, Color("#241a31"))
	draw_circle(rect.position + Vector2(95, 26), 10, Color("#241a31"))
	draw_rect(Rect2(rect.position + Vector2(18, 11), Vector2(14, 4)), Color("#a58eb7"), true)
	draw_rect(Rect2(rect.position + Vector2(23, 6), Vector2(4, 14)), Color("#a58eb7"), true)
	draw_circle(rect.position + Vector2(83, 15), 3.5, Color("#e0c77b"))
	draw_circle(rect.position + Vector2(92, 10), 3.5, Color("#81d1f2"))
	draw_circle(rect.position + Vector2(101, 15), 3.5, Color("#f094a9"))
	draw_circle(rect.position + Vector2(92, 20), 3.5, Color("#98db82"))


func make_style_box(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	return style
