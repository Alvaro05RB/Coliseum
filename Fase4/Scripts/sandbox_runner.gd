extends Node

@export var boss_time: float = 6.0
@export var arena_seed: int = 0

const GAME_SCENE := "res://Scenes/game.tscn"
const GROUND_SPAWNER := "res://Fase4/Scenes/fase4_ground_spawner.tscn"
const AIR_SPAWNER := "res://Fase4/Scenes/fase4_air_spawner.tscn"
const BOSS_SCENE := "res://Fase4/Scenes/prism_sovereign.tscn"


func _ready() -> void:
	read_user_args()
	var game_resource := load(GAME_SCENE) as PackedScene
	if game_resource == null:
		push_error("Fase4 sandbox: cannot load %s" % GAME_SCENE)
		return
	var game := game_resource.instantiate()

	var coliseum := game.get_node_or_null("Coliseum")
	if coliseum != null:
		coliseum.set("ground_spawner_scene", load(GROUND_SPAWNER))
		coliseum.set("air_spawner_scene", load(AIR_SPAWNER))
		if arena_seed != 0:
			coliseum.set("map_seed", arena_seed)

	var run := game.get_node_or_null("RunManager")
	if run != null:
		run.set("boss_scene", load(BOSS_SCENE))
		run.set("boss_time", boss_time)

	var banner := game.get_node_or_null("HUD/BossBanner") as Label
	if banner != null:
		banner.text = "!!  THE PRISM SOVEREIGN  !!"

	game.name = "Game"
	add_child(game)
	show_hint()


func read_user_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--boss-time="):
			boss_time = maxf(0.0, arg.get_slice("=", 1).to_float())
		elif arg.begins_with("--seed="):
			arena_seed = arg.get_slice("=", 1).to_int()


func show_hint() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var label := Label.new()
	label.text = "FASE 4 SANDBOX  -  boss a los %d s" % int(boss_time)
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color(0.6, 1.0, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.1, 0.15))
	label.add_theme_constant_override("outline_size", 4)
	label.position = Vector2(16, 64)
	layer.add_child(label)
