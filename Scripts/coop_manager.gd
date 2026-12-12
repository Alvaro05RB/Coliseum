extends Node

@export var p1_tint: Color = Color(0.8, 0.92, 1.0)
@export var p2_tint: Color = Color(1.0, 0.62, 0.45)
@export var p2_spawn_offset: Vector2 = Vector2(90.0, 0.0)


func _ready() -> void:
	Players.setup_inputs()
	var p1 := get_node_or_null("../Player") as Player
	if p1 == null:
		return
	p1.player_id = 1
	if Players.count < 2:
		return
	p1.tint = p1_tint
	build_second_player(p1)
	var hud := get_node_or_null("../HUD") as CanvasLayer
	if hud != null:
		var label := hud.get_node_or_null("HPLabel") as Label
		if label != null:
			label.text = "P1"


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
	label.text = "P2"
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
	buffs.offset_top = -110.0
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

	parent.add_child.call_deferred(shadow)
	parent.add_child.call_deferred(tether)
	parent.add_child.call_deferred(p2)
	hud.add_child.call_deferred(label)
	hud.add_child.call_deferred(bar)
	hud.add_child.call_deferred(buffs)
	place_second_player.call_deferred(p1, p2)


func place_second_player(p1: Player, p2: Player) -> void:
	p2.global_position = p1.global_position + p2_spawn_offset


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2:
		Players.count = 3 - Players.count
		Players.setup_inputs()
		get_tree().reload_current_scene()
