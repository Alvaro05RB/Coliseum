extends Node
## 1 VS 1 mode: the two players fight in the coliseum, best of 3 rounds.
## Created by the coop manager when Players.versus is on (the RunManager
## then stays off: no enemies, score or records).
##
## A round: "countdown" (ROUND n banner, both players frozen at their side)
## -> "fight" -> "round_over" (one player is down) -> the next round, or the
## result screen once someone has won ROUNDS_TO_WIN rounds. If both go down
## at the same time it's a draw and nobody gets the round.

const ROUNDS_TO_WIN := 2
const COUNTDOWN_TIME := 1.5
const ROUND_OVER_TIME := 2.5
const WIN_COLOR := Color(1.0, 0.85, 0.4)

var state: String = "countdown"
var time_left: float = 0.0
var round_number: int = 1
var wins: Dictionary = {1: 0, 2: 0}
var last_winner: int = 0
var score_label: Label = null


func _ready() -> void:
	create_score_label()
	start_round()


func _process(delta: float) -> void:
	match state:
		"countdown":
			time_left -= delta
			if time_left <= 0.0:
				for p in Players.all(get_tree()):
					p.set("frozen", false)
				state = "fight"
				banner("FIGHT!", Color(1.0, 0.45, 0.4))
		"fight":
			var alive := Players.alive(get_tree())
			if alive.size() > 1:
				return
			state = "round_over"
			time_left = ROUND_OVER_TIME
			if alive.size() == 1:
				last_winner = int(alive[0].get("player_id"))
				wins[last_winner] = int(wins.get(last_winner, 0)) + 1
				banner("%s TAKES THE ROUND" % Players.name_of(last_winner), WIN_COLOR)
			else:
				banner("DRAW", Color(0.85, 0.85, 0.95))
			update_score_label()
		"round_over":
			time_left -= delta
			if time_left > 0.0:
				return
			if last_winner > 0 and int(wins[last_winner]) >= ROUNDS_TO_WIN:
				state = "done"
				var coop := get_tree().get_first_node_in_group("coop")
				if coop != null:
					coop.call("show_match_result", last_winner, wins)
				return
			round_number += 1
			start_round()


## Both players back to their side, full HP, sword in hand, frozen for the
## countdown. Shots and power-ups left from the last round are removed.
func start_round() -> void:
	last_winner = 0
	var coliseum := get_tree().get_first_node_in_group("coliseum") as Coliseum
	for p in Players.all(get_tree()):
		var side := -1 if int(p.get("player_id")) == 1 else 1
		var spot: Vector2 = p.global_position
		if coliseum != null:
			spot = coliseum.get_versus_spawn(side)
		p.call("reset_for_round", spot, -side)  # each one looks at the other
		p.set("frozen", true)
	for group in ["projectiles", "player_shots"]:
		for shot in get_tree().get_nodes_in_group(group):
			shot.queue_free()
	if coliseum != null:
		coliseum.clear_power_ups()
	state = "countdown"
	time_left = COUNTDOWN_TIME
	var final_round: bool = int(wins[1]) == ROUNDS_TO_WIN - 1 \
			and int(wins[2]) == ROUNDS_TO_WIN - 1
	banner("FINAL ROUND" if final_round else "ROUND %d" % round_number, Color(0.85, 0.7, 1.0))
	update_score_label()


## Uses the RunManager's banner (the big flashing text in the HUD).
func banner(text: String, color: Color) -> void:
	get_tree().call_group("run", "show_banner", text, color)


func create_score_label() -> void:
	var hud := get_parent().get_node_or_null("HUD") as CanvasLayer
	if hud == null:
		return
	score_label = Label.new()
	score_label.name = "VersusScore"
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	score_label.offset_left = -250.0
	score_label.offset_right = 250.0
	score_label.offset_top = 12.0
	score_label.add_theme_font_size_override("font_size", 24)
	score_label.add_theme_color_override("font_outline_color", Color(0.1, 0.03, 0.15))
	score_label.add_theme_constant_override("outline_size", 5)
	hud.add_child(score_label)


## "P1  ●○   ○○  P2": each dot is a round to win, filled when won.
func update_score_label() -> void:
	if score_label == null:
		return
	score_label.text = "%s  %s     %s  %s" % [Players.name_of(1), dots(int(wins[1]), false),
		dots(int(wins[2]), true), Players.name_of(2)]


func dots(won: int, from_right: bool) -> String:
	var text := ""
	for i in ROUNDS_TO_WIN:
		var filled := (ROUNDS_TO_WIN - 1 - i) < won if from_right else i < won
		text += "●" if filled else "○"
	return text
