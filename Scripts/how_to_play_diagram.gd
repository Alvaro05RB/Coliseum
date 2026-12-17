extends Control

@export_enum("keyboard", "gamepad") var scheme: String = "keyboard"
var player_id: int = 1

const ACTIONS := ["move_left", "move_right", "jump", "attack", "dash", "rewind"]
const ACTION_LABELS := {
	"move_left": "MOVE LEFT",
	"move_right": "MOVE RIGHT",
	"jump": "JUMP",
	"attack": "ATTACK",
	"dash": "DASH",
	"rewind": "REWIND",
}
const ACTION_COLORS := [
	Color("#83e3ff"), Color("#76caff"), Color("#b7a0ff"),
	Color("#ffdb77"), Color("#ff9b80"), Color("#d797ff"),
]


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var width := size.x
	draw_round_rect(Rect2(Vector2.ZERO, size), Color("#181121"), Color("#473357"), 10.0)
	draw_string(font, Vector2(18, 30), "KEYBOARD" if scheme == "keyboard" else "GAMEPAD", HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color("#f4edff"))
	draw_line(Vector2(18, 42), Vector2(width - 18, 42), Color("#593b77"), 2.0)
	if scheme == "keyboard":
		draw_keyboard(font, width)
	else:
		draw_gamepad(font, width)


func draw_keyboard(font: Font, width: float) -> void:
	var bindings: Dictionary = Players.key_bindings[player_id]
	var key_positions := {
		"move_left": Vector2(48, 164), "move_right": Vector2(112, 164),
		"jump": Vector2(112, 98), "attack": Vector2(224, 164),
		"dash": Vector2(224, 230), "rewind": Vector2(288, 164),
	}
	for index in ACTIONS.size():
		var action: String = ACTIONS[index]
		var key_text := OS.get_keycode_string(int(bindings[action])).to_upper()
		var key_rect := Rect2(key_positions[action], Vector2(52, 48))
		draw_round_rect(key_rect, Color("#21182c"), Color("#9674b7"), 8.0)
		draw_string(font, key_rect.position + Vector2(5, 31), key_text, HORIZONTAL_ALIGNMENT_CENTER, 42, 18, Color.WHITE)
		var line_y := 80.0 + index * 34.0
		var start := key_rect.position + Vector2(key_rect.size.x, key_rect.size.y / 2.0)
		draw_polyline(PackedVector2Array([start, Vector2(355, start.y), Vector2(374, line_y)]), ACTION_COLORS[index], 2.0, true)
		draw_circle(Vector2(374, line_y), 3.5, ACTION_COLORS[index])
		draw_string(font, Vector2(385, line_y + 5), ACTION_LABELS[action], HORIZONTAL_ALIGNMENT_LEFT, width - 398, 13, Color("#e8def1"))
	draw_string(font, Vector2(22, size.y - 20), "KEYS CAN BE CHANGED IN CHANGE CONTROLS", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#a99ab9"))


func draw_gamepad(font: Font, width: float) -> void:
	var centre := Vector2(145, 175)
	var body := PackedVector2Array([
		Vector2(22, 112), Vector2(40, 78), Vector2(82, 67), Vector2(117, 80),
		Vector2(148, 105), Vector2(178, 80), Vector2(218, 67), Vector2(261, 78),
		Vector2(281, 112), Vector2(290, 160), Vector2(274, 205), Vector2(254, 207),
		Vector2(228, 166), Vector2(194, 153), Vector2(72, 153), Vector2(46, 207),
		Vector2(26, 205), Vector2(12, 160),
	])
	draw_colored_polygon(body, Color("#292333"))
	var outline := body.duplicate()
	outline.append(body[0])
	draw_polyline(outline, Color("#9674b7"), 3.0, true)
	draw_circle(Vector2(93, 132), 16.0, Color("#17121d"))
	draw_circle(Vector2(207, 166), 16.0, Color("#17121d"))
	draw_dpad(Vector2(57, 144))
	draw_face_buttons()
	draw_circle(Vector2(160, 111), 5.0, Color("#9278a8"))
	draw_circle(Vector2(190, 111), 5.0, Color("#9278a8"))

	var bindings: Dictionary = Players.pad_bindings[player_id]
	for index in ACTIONS.size():
		var action: String = ACTIONS[index]
		var button_index := int(bindings[action])
		var point := controller_button_position(button_index, centre)
		var label_text := Players.pad_button_name(button_index)
		var line_y := 75.0 + index * 34.0
		var direction := 1.0 if point.x < 252.0 else -1.0
		var elbow_x := 296.0 if direction > 0 else 276.0
		draw_polyline(PackedVector2Array([point, Vector2(elbow_x, point.y), Vector2(306, line_y)]), ACTION_COLORS[index], 2.0, true)
		draw_circle(point, 4.0, ACTION_COLORS[index])
		draw_string(font, Vector2(314, line_y + 5), "%s  ·  %s" % [label_text, ACTION_LABELS[action]], HORIZONTAL_ALIGNMENT_LEFT, width - 326, 11, Color("#e8def1"))
	draw_string(font, Vector2(22, size.y - 20), "LEFT STICK ALSO MOVES · PROFILES ARE SAVED PER PLAYER", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#a99ab9"))


func controller_button_position(button_index: int, centre: Vector2) -> Vector2:
	match button_index:
		JOY_BUTTON_A:
			return centre + Vector2(108, -7)
		JOY_BUTTON_B:
			return centre + Vector2(128, -30)
		JOY_BUTTON_X:
			return centre + Vector2(88, -30)
		JOY_BUTTON_Y:
			return centre + Vector2(108, -53)
		JOY_BUTTON_DPAD_UP:
			return centre + Vector2(-88, -43)
		JOY_BUTTON_DPAD_DOWN:
			return centre + Vector2(-88, -7)
		JOY_BUTTON_DPAD_LEFT:
			return centre + Vector2(-106, -25)
		JOY_BUTTON_DPAD_RIGHT:
			return centre + Vector2(-70, -25)
		JOY_BUTTON_BACK:
			return centre + Vector2(15, -64)
		JOY_BUTTON_START:
			return centre + Vector2(45, -64)
		_:
			return centre + Vector2(18, 62)


func draw_dpad(origin: Vector2) -> void:
	var color := Color("#d4c9df")
	draw_round_rect(Rect2(origin + Vector2(11, 0), Vector2(16, 48)), color, Color("#17121d"), 3.0)
	draw_round_rect(Rect2(origin + Vector2(-5, 16), Vector2(48, 16)), color, Color("#17121d"), 3.0)


func draw_face_buttons() -> void:
	draw_circle(Vector2(253, 168), 10.0, Color("#70c7fa"))
	draw_circle(Vector2(273, 145), 10.0, Color("#f17da5"))
	draw_circle(Vector2(233, 145), 10.0, Color("#98db82"))
	draw_circle(Vector2(253, 122), 10.0, Color("#e8cb76"))


func draw_round_rect(rect: Rect2, fill: Color, border: Color, radius: float) -> void:
	draw_style_box(make_style_box(fill, border, radius), rect)


func make_style_box(fill: Color, border: Color, radius: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(roundi(radius))
	return style
