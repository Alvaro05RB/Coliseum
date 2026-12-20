extends Node
## Keeps track of the run: phases, time survived, score and difficulty.
##
## - Enemies call add_score() when they die. They reach this node through
##   the "run" group: get_tree().call_group("run", "add_score", ...).
## - The run is a list of phases (WavePhase resources, see wave_phase.gd):
##     1. "mobs":  the phase's enemies for "duration" seconds. Difficulty
##                 goes from the phase's start values to its peak values.
##     2. "clearing": no more enemies are summoned; the ones still alive must
##                 be killed. When the arena is empty the boss comes (after
##                 "clearing_timeout" seconds the leftovers are wiped instead).
##     3. "boss":  the phase timer stops. No enemies are summoned until it is dead.
##     4. "intro": a short breather with the next phase's banner, then 1.
##   After the last phase the run goes ENDLESS: every enemy of every phase,
##   and "endless_boss_count" random bosses at a time, harder every cycle.
## - Spawners ask can_spawn(), get_enemy_pool(), get_spawn_speed(),
##   get_extra_enemies() and get_enemy_hp_multiplier().
## - The timer stops when the player dies.
##
## Debug keys (only in debug builds): 7 = skip phase, 8 = go to the last
## phase, 9 = boss now. (Not F6-F8: when the game runs inside
## the editor, those are the editor's Run scene / Pause / Stop shortcuts.)

@export var phases: Array[WavePhase] = []

## Extra difficulty for the first four phases, shared by solo and co-op.
const PHASE_ENEMY_HP_MULTIPLIERS: Array[float] = [1.5, 1.7, 1.9, 2.1, 1.0]
const PHASE_INCOMING_DAMAGE_MULTIPLIERS: Array[float] = [1.35, 1.45, 1.55, 1.65]

@export_group("Endless")
## Seconds of enemies before each pair of bosses.
@export var endless_duration: float = 60.0
## Bosses that come together in endless mode.
@export var endless_boss_count: int = 2
## HP of each boss when they come in a pair (0.75 = 75%).
@export var endless_pair_hp_multiplier: float = 0.75
## Every endless cycle, bosses get this much more HP (0.25 = +25%).
@export var endless_boss_hp_growth: float = 0.25
## Every endless cycle, enemies get this much more HP (0.2 = +20%).
@export var endless_enemy_hp_growth: float = 0.2
## Every endless cycle, spawning gets this much faster (added to the speed).
@export var endless_speed_growth: float = 0.1
## Every endless cycle, each spawner can have this many more enemies alive.
@export var endless_extra_growth: float = 0.25
## Every endless cycle, the arena can have this many more enemies alive.
@export var endless_max_enemies_growth: int = 1
## Spawning is never more than this many times faster than normal.
@export var max_spawn_speed: float = 2.5
## Each spawner never has more than this many extra enemies.
@export var max_extra_enemies: int = 2
## The arena never has more than this many enemies alive (before co-op).
@export var max_arena_enemies: int = 14
## Co-op: the arena allows this many times more enemies per extra player
## (0.5 = 2 players get 50% more).
@export var coop_enemy_bonus: float = 0.5

@export_group("Phases")
## Seconds of calm (no summons) between a boss dying and the next phase.
@export var intro_time: float = 3.0
## Most seconds the players get to kill the last enemies before the boss
## comes anyway (the leftovers are wiped: one may be stuck out of reach).
@export var clearing_timeout: float = 40.0
## Seconds between the final boss's death and the victory screen.
@export var victory_delay: float = 2.5
## Boss used by phases that don't have their own yet.
@export var default_boss_scene: PackedScene = preload("res://Scenes/boss_overseer.tscn")
## Big text in the middle of the screen (boss names, "PHASE 2"...).
@export var boss_banner: Label
## Effect played where each enemy is wiped (clearing timeout, debug keys).
@export var wipe_effect_scene: PackedScene = preload("res://Scenes/projectile_impact.tscn")

@export_group("Enemy caps")
## Most enemies of a type alive in the whole arena at once (all spawners
## together), for enemies that are deadly in groups. Types not listed have
## no cap. In co-op the cap grows by "co-op extra" per extra player.
@export var enemy_caps: Dictionary[PackedScene, int] = {
	preload("res://Scenes/enemy_lizard.tscn"): 3,
	preload("res://Scenes/enemy_ninja.tscn"): 3,
	preload("res://Scenes/enemy_rail_sniper.tscn"): 3,
	preload("res://Scenes/enemy_aegis_drone.tscn"): 2,  # walls of shields
	preload("res://Scenes/EnemyFase3Ranged.tscn"): 3,  # archers: deadly in a line
	preload("res://Scenes/Phase4_Enemy2.tscn"): 3,
}
@export var enemy_cap_coop_extra: int = 1

@export_group("Power-ups")
## Seconds between power-ups in phase 1...
@export var power_up_interval: float = 12.0
## ...minus this much every phase after it.
@export var power_up_interval_per_phase: float = 1.0
@export var max_power_ups: int = 3
## Chance (0 to 1) that a power-up is a First aid (the rest are split evenly).
@export var first_aid_chance: float = 0.3
@export var endless_power_up_interval: float = 6.0
@export var endless_max_power_ups: int = 5
@export var endless_first_aid_chance: float = 0.5

@export_group("UI")
@export var score_label: Label
@export var time_label: Label
## Smaller, lighter line with the high scores ("BEST 4200 · 03:12.5").
@export var best_label: Label

@export_group("High score")
## File where the high scores are saved (user:// is a folder Godot gives
## each game to save its data).
@export var save_path: String = "user://highscore.cfg"

const BOSS_BANNER_COLOR := Color(1, 0.4, 0.45, 1)
const PHASE_BANNER_COLOR := Color(0.75, 0.6, 1, 1)

var score: int = 0
var scores: Dictionary = {1: 0, 2: 0}
var personal_best: Dictionary = {}
var time_survived: float = 0.0
var running: bool = true
var player: Node = null

# High scores (loaded from the save file)
var best_score: int = 0
var best_time: float = 0.0
var new_record: bool = false  # true once this run beats a high score

# Phases
## 0 = phase 1 ... phases.size() or more = endless.
var phase_index: int = 0
## How many endless boss fights were won (0 in the first endless cycle).
var endless_cycle: int = 0
## Seconds of enemies in this phase (stops during the boss and the intro).
var phase_time: float = 0.0
## "mobs", "clearing", "boss", "intro" or "victory" (the run is complete)
var state: String = "mobs"
var intro_left: float = 0.0
var clearing_time: float = 0.0

# Bosses
var bosses_alive: int = 0
var live_bosses: Array = []
## True while a boss is alive (spawners summon nothing meanwhile).
var boss_active: bool:
	get:
		return bosses_alive > 0
var boss_panels: Array = []        # the HP bar panels in the HUD
var panel_owners: Dictionary = {}  # panel -> boss using it
var banner_tween: Tween = null


func _ready() -> void:
	add_to_group("run")
	if score_label == null:
		score_label = get_node_or_null("../HUD/ScoreLabel") as Label
	if time_label == null:
		time_label = get_node_or_null("../HUD/TimeLabel") as Label
	if best_label == null:
		best_label = get_node_or_null("../HUD/BestLabel") as Label
	if boss_banner == null:
		boss_banner = get_node_or_null("../HUD/BossBanner") as Label
	for path in ["../HUD/BossPanel", "../HUD/BossPanel2"]:
		var panel := get_node_or_null(path) as Control
		if panel != null:
			panel.visible = false
			boss_panels.append(panel)
	if not Players.loaded:
		Players.load_config()  # the difficulty picks which records to load
	if Players.duel_mode:
		# Duels run their own rounds: no monster phases, enemies, score or records.
		running = false
		state = "duel"
		for label in [score_label, time_label, best_label]:
			if label != null:
				label.visible = false
		return
	load_high_scores()
	start_phase(0, false)
	update_labels()


func _process(delta: float) -> void:
	if not running:
		return
	if Players.all_dead(get_tree()):
		running = false  # the run is over: stop the timer
		save_high_scores()
		return

	match state:
		"intro":
			intro_left -= delta
			if intro_left <= 0:
				state = "mobs"
		"mobs":
			# The timer only runs while fighting normal enemies
			time_survived += delta
			phase_time += delta
			if phase_time >= get_phase_duration():
				start_clearing()
		"clearing":
			time_survived += delta
			clearing_time += delta
			if count_arena_enemies() == 0:
				start_boss_fight()
			elif clearing_time >= clearing_timeout:
				wipe_mobs()
				start_boss_fight()
	update_labels()


func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or not running:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_7:
				debug_skip_phase()
			KEY_8:
				debug_clear_fight()
				endless_cycle = 0
				start_phase(maxi(phases.size() - 1, 0))
			KEY_9:
				if state != "boss":
					wipe_mobs()
					start_boss_fight()


# ---------------------------------------------------------------------------
# Phases
# ---------------------------------------------------------------------------

func is_endless() -> bool:
	return phase_index >= phases.size()


## The phase's data (in endless mode: the last phase's, used as a base).
func get_phase() -> WavePhase:
	if phases.is_empty():
		return null
	return phases[mini(phase_index, phases.size() - 1)]


func get_phase_duration() -> float:
	if is_endless():
		return endless_duration
	var phase := get_phase()
	return phase.duration if phase != null else 60.0


## Starts a phase: banner, then (after the intro breather) its enemies.
func start_phase(index: int, with_intro: bool = true) -> void:
	phase_index = index
	phase_time = 0.0
	if with_intro:
		state = "intro"
		intro_left = intro_time
	else:
		state = "mobs"

	var title := "PHASE %d" % (index + 1)
	if is_endless():
		title = "ENDLESS"
	elif get_phase() != null:
		title = get_phase().phase_name
	if is_endless() and endless_cycle > 0:
		title = "ENDLESS  %d" % (endless_cycle + 1)
	show_banner(title, PHASE_BANNER_COLOR)
	print("%s [%s]: spawn speed %.2f -> %.2f, enemies in arena %d -> %d, enemy HP x%.2f" % [
		title, Difficulty.name_of(), get_spawn_speed_at(0.0), get_spawn_speed_at(1.0),
		get_max_enemies_at(0.0), get_max_enemies_at(1.0), get_enemy_hp_multiplier()])


## After a boss fight: the next phase, or the next endless cycle.
func advance_phase() -> void:
	if is_endless():
		endless_cycle += 1
		start_phase(phase_index)
	else:
		start_phase(phase_index + 1)


# ---------------------------------------------------------------------------
# Boss
# ---------------------------------------------------------------------------

## The phase is over: no more summons. The boss comes once the enemies
## still alive are dead (see _process).
func start_clearing() -> void:
	state = "clearing"
	clearing_time = 0.0
	if count_arena_enemies() > 0:
		show_banner("CLEAR THE ARENA", PHASE_BANNER_COLOR)


## Stops the timer and brings in the boss (or bosses).
func start_boss_fight() -> void:
	state = "boss"

	# Which bosses: [scene, name]
	var picks: Array = []
	if is_endless():
		var options := get_all_bosses()
		options.shuffle()
		for i in endless_boss_count:
			picks.append(options[i % options.size()])
	else:
		picks.append(get_phase_boss(phase_index))

	var hp_multiplier := Difficulty.boss_hp()
	if is_endless():
		hp_multiplier *= 1.0 + endless_cycle * endless_boss_hp_growth
		if picks.size() > 1:
			hp_multiplier *= endless_pair_hp_multiplier
	hp_multiplier *= get_phase_difficulty_multiplier()

	var coliseum := get_tree().get_first_node_in_group("coliseum") as Coliseum
	var names: Array = []
	for i in picks.size():
		var scene: PackedScene = picks[i][0]
		var boss_name: String = picks[i][1]
		names.append(boss_name)
		var boss := scene.instantiate() as Node2D
		boss.set("boss_name", boss_name)
		boss.set("hp_multiplier", hp_multiplier)
		Difficulty.apply_move_speed(boss)
		if coliseum != null:
			# Spread them over the top of the arena
			var area := coliseum.get_inner_rect()
			var x := area.position.x + area.size.x * (i + 1) / (picks.size() + 1)
			boss.position = Vector2(x, area.position.y + 100.0)
		bosses_alive += 1
		live_bosses.append(boss)
		get_tree().current_scene.add_child(boss)

	Audio.play("boss_warning")
	Audio.play_boss_music()
	show_banner("!!  %s  !!" % " & ".join(names), BOSS_BANNER_COLOR)


## [scene, name] of a phase's boss (The Overseer if it has none yet).
func get_phase_boss(index: int) -> Array:
	var phase: WavePhase = phases[index] if index < phases.size() else null
	if phase == null:
		return [default_boss_scene, "THE OVERSEER"]
	if phase.boss_scene == null:
		# No boss of its own yet: The Overseer stands in, under its real name
		return [default_boss_scene, "THE OVERSEER"]
	return [phase.boss_scene, phase.boss_name]


## Every phase's boss, for endless mode (each boss scene only once, so a
## phase without its own boss doesn't make The Overseer twice as likely).
func get_all_bosses() -> Array:
	var result: Array = []
	var seen: Array = []
	for i in phases.size():
		var pick := get_phase_boss(i)
		if seen.has(pick[0]):
			continue
		seen.append(pick[0])
		result.append(pick)
	if result.is_empty():
		result.append([default_boss_scene, "THE OVERSEER"])
	return result


## The boss calls this when it dies (through the "run" group).
## Every boss drops a First aid (on the floor/platform below where it died).
func boss_defeated(points: int, where: Vector2) -> void:
	add_score(points, where)
	var coliseum := get_tree().get_first_node_in_group("coliseum")
	if coliseum != null:
		coliseum.call("drop_power_up", "first_aid", where)
	bosses_alive = maxi(bosses_alive - 1, 0)
	if bosses_alive == 0 and state == "boss":
		live_bosses.clear()
		Audio.stop_boss_music()
		if not is_endless() and phase_index == phases.size() - 1:
			finish_run()  # the final boss: the run is complete
		else:
			advance_phase()


## After the final boss: waits for its death explosions, then the victory
## screen (from there the player can keep going in endless mode).
func finish_run() -> void:
	state = "victory"
	await get_tree().create_timer(victory_delay).timeout
	if not is_inside_tree() or state != "victory":
		return
	var record := score > best_score or time_survived > best_time
	save_high_scores()
	# Beating THE APEX unlocks this difficulty's achievement
	var achievement := Achievements.for_difficulty(Difficulty.level)
	var unlocked_now := Achievements.unlock(achievement["id"])
	var stats := {"time": format_time(time_survived), "score": score, "scores": scores,
		"new_record": record, "achievement": achievement["title"] if unlocked_now else ""}
	var coop := get_tree().get_first_node_in_group("coop")
	if coop != null:
		coop.call("show_victory", stats)
	else:
		continue_endless()


## The victory screen's CONTINUE: on into endless mode.
func continue_endless() -> void:
	if state == "victory":
		advance_phase()


## Removes every normal enemy (no points) and their projectiles in flight.
func wipe_mobs() -> void:
	var coliseum := get_tree().get_first_node_in_group("coliseum")
	if coliseum != null:
		for spawner in coliseum.get_node("Spawners").get_children():
			if spawner.has_method("wipe"):
				spawner.call("wipe", wipe_effect_scene)
	for projectile in get_tree().get_nodes_in_group("projectiles"):
		# Hurts players (a hazard with no collision mask counts as an enemy one)
		var mask = projectile.get("collision_mask")
		if (mask == null or int(mask) & 2) and projectile.has_method("explode"):
			projectile.call("explode")


## Big text in the middle of the screen, flashing for a few seconds.
func show_banner(text: String, color: Color) -> void:
	if boss_banner == null:
		return
	if banner_tween != null:
		banner_tween.kill()
	boss_banner.text = text
	boss_banner.add_theme_color_override("font_color", color)
	boss_banner.visible = true
	boss_banner.modulate.a = 1.0
	banner_tween = boss_banner.create_tween()
	for i in 3:
		banner_tween.tween_property(boss_banner, "modulate:a", 0.25, 0.3)
		banner_tween.tween_property(boss_banner, "modulate:a", 1.0, 0.3)
	banner_tween.tween_interval(0.6)
	banner_tween.tween_property(boss_banner, "modulate:a", 0.0, 0.6)
	banner_tween.tween_callback(boss_banner.hide)


## A free HP bar panel for a boss (null if both are taken). Its "Name"
## label shows the boss's name.
func claim_boss_panel(boss: Node) -> Control:
	for panel in boss_panels:
		var owner_boss = panel_owners.get(panel)
		if owner_boss == null or not is_instance_valid(owner_boss):
			panel_owners[panel] = boss
			panel.visible = true
			panel.modulate = Color.WHITE
			var bar := panel.get_node("Bar") as Control
			bar.modulate = Color.WHITE
			var boss_name = boss.get("boss_name")
			if boss_name != null:
				(panel.get_node("Name") as Label).text = boss_name
			return panel
	return null


func release_boss_panel(panel: Control) -> void:
	if panel == null:
		return
	panel_owners.erase(panel)
	panel.visible = false


# ---------------------------------------------------------------------------
# Debug
# ---------------------------------------------------------------------------

## Removes enemies and bosses without points.
func debug_clear_fight() -> void:
	wipe_mobs()
	for boss in live_bosses:
		if is_instance_valid(boss):
			boss.queue_free()
	live_bosses.clear()
	for panel in boss_panels:
		release_boss_panel(panel)
	if bosses_alive > 0:
		Audio.stop_boss_music()
	bosses_alive = 0


func debug_skip_phase() -> void:
	debug_clear_fight()
	advance_phase()


# ---------------------------------------------------------------------------
# Difficulty
# ---------------------------------------------------------------------------

## False during boss fights and the breather between phases.
func can_spawn() -> bool:
	return state == "mobs" and bosses_alive == 0


## Enemies a spawner can summon now (ground or air).
## A phase with no enemies yet uses the previous phase's. Endless: all of them.
func get_enemy_pool(is_air: bool) -> Array:
	if is_endless():
		var all: Array = []
		for phase in phases:
			for scene in (phase.air_enemies if is_air else phase.ground_enemies):
				if scene != null and not all.has(scene):
					all.append(scene)
		return all
	for i in range(phase_index, -1, -1):
		var list: Array = phases[i].air_enemies if is_air else phases[i].ground_enemies
		if not list.is_empty():
			return list
	return []


## True if the arena already has as many living enemies of this type as
## enemy_caps allows (then spawners summon something else).
func is_enemy_capped(scene: PackedScene) -> bool:
	if scene == null or not enemy_caps.has(scene):
		return false
	var cap: int = enemy_caps[scene] + (Players.count - 1) * enemy_cap_coop_extra + Difficulty.enemy_caps()
	var alive := 0
	for enemy in get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("flying_enemies"):
		# Pooled enemies are hidden; dying ones don't count anymore
		if enemy.visible and not enemy.get("is_dead") and enemy.scene_file_path == scene.resource_path:
			alive += 1
	return alive >= cap


## 0 at the start of the phase, 1 right before the boss.
func get_phase_progress() -> float:
	return clampf(phase_time / get_phase_duration(), 0.0, 1.0)


## How many times faster spawners summon (1.0 at the start of the run).
func get_spawn_speed() -> float:
	return get_spawn_speed_at(get_phase_progress())


func get_spawn_speed_at(progress: float) -> float:
	var phase := get_phase()
	if phase == null:
		return 1.0
	var speed := lerpf(phase.start_spawn_speed, phase.peak_spawn_speed, progress)
	if is_endless():
		speed += (endless_cycle + 1) * endless_speed_growth
	return minf(speed, max_spawn_speed) * Difficulty.spawn_speed()


## How many more enemies each spawner can have alive (0 at the start).
func get_extra_enemies() -> int:
	return get_extra_enemies_at(get_phase_progress()) + (Players.count - 1)


## Most enemies alive in the whole arena right now (all spawners together):
## the phase's start value, growing to its peak right before the boss.
func get_max_enemies() -> int:
	return get_max_enemies_at(get_phase_progress())


func get_max_enemies_at(progress: float) -> int:
	var phase := get_phase()
	if phase == null:
		return max_arena_enemies
	var count := lerpf(phase.start_max_enemies, phase.peak_max_enemies, progress)
	if is_endless():
		count += (endless_cycle + 1) * endless_max_enemies_growth
	count = maxf(minf(count, max_arena_enemies) + Difficulty.arena_enemies(), 3.0)
	return int(round(count * (1.0 + (Players.count - 1) * coop_enemy_bonus)))


## True if the arena has room for one more enemy. Enemies being summoned
## right now count too, so several spawners can't overshoot the limit.
func has_arena_room(asking_spawner: Node) -> bool:
	return count_arena_enemies(asking_spawner) < get_max_enemies()


## Enemies alive in the arena plus the ones being summoned right now
## (the summon of "skip_spawner", the one asking, doesn't count).
func count_arena_enemies(skip_spawner: Node = null) -> int:
	var coliseum := get_tree().get_first_node_in_group("coliseum")
	if coliseum == null:
		return 0
	var count := 0
	for spawner in coliseum.get_node("Spawners").get_children():
		if not spawner.has_method("wipe"):
			continue  # summon effects live in that node too
		count += (spawner.get("active_enemies") as Array).size()
		if spawner.get("is_summoning") and spawner != skip_spawner:
			count += 1
	return count


func get_extra_enemies_at(progress: float) -> int:
	var phase := get_phase()
	if phase == null:
		return 0
	var extra := lerpf(phase.start_extra_enemies, phase.peak_extra_enemies, progress)
	if is_endless():
		extra += (endless_cycle + 1) * endless_extra_growth
	return mini(int(round(extra)), max_extra_enemies)


## Seconds between power-ups (the coliseum asks): shorter every phase.
func get_power_up_interval() -> float:
	if is_endless():
		return endless_power_up_interval * Difficulty.power_up_interval()
	return maxf(power_up_interval - phase_index * power_up_interval_per_phase,
		endless_power_up_interval) * Difficulty.power_up_interval()


## Most power-ups lying on the map at the same time.
func get_max_power_ups() -> int:
	return endless_max_power_ups if is_endless() else max_power_ups


## A random power-up kind, with First aid more likely in endless mode.
func pick_power_up_kind() -> String:
	var chance := endless_first_aid_chance if is_endless() else first_aid_chance
	if randf() < chance + Difficulty.first_aid_chance():
		return "first_aid"
	return ["shield", "piercing", "blood_hunt", "explosive"].pick_random()


## Enemies' HP is multiplied by this (more every endless cycle).
func get_enemy_hp_multiplier() -> float:
	var phase_multiplier: float = get_phase_difficulty_multiplier()
	if not is_endless():
		return phase_multiplier * Difficulty.enemy_hp()
	return phase_multiplier * (1.0 + endless_cycle * endless_enemy_hp_growth) * Difficulty.enemy_hp()


func get_phase_difficulty_multiplier() -> float:
	var phase_slot: int = mini(phase_index, PHASE_ENEMY_HP_MULTIPLIERS.size() - 1)
	return PHASE_ENEMY_HP_MULTIPLIERS[phase_slot]


func get_early_phase_incoming_damage_multiplier() -> float:
	if phase_index < PHASE_INCOMING_DAMAGE_MULTIPLIERS.size():
		return PHASE_INCOMING_DAMAGE_MULTIPLIERS[phase_index]
	return 1.0


# ---------------------------------------------------------------------------
# Score
# ---------------------------------------------------------------------------

## Adds points and shows "+points" floating up where the enemy died.
func add_score(points: int, where: Vector2) -> void:
	if not running:
		return
	score += points
	var scorer := Players.last_hitter if Players.count > 1 else 1
	scores[scorer] = int(scores.get(scorer, 0)) + points
	update_labels()
	show_floating_points(points, where)

	# Small "pop" on the score label
	if score_label != null:
		score_label.scale = Vector2(1.2, 1.2)
		score_label.create_tween().tween_property(score_label, "scale", Vector2.ONE, 0.15)


func show_floating_points(points: int, where: Vector2) -> void:
	var label := Label.new()
	label.text = "+%d" % points
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	label.add_theme_color_override("font_outline_color", Color(0.2, 0.05, 0.1))
	label.add_theme_constant_override("outline_size", 4)
	label.z_index = 10  # in front of everything
	get_tree().current_scene.add_child(label)
	label.global_position = where + Vector2(-20, -110)

	# Float up and fade out, then delete it
	var tween := label.create_tween().set_parallel(true)
	tween.tween_property(label, "global_position:y", label.global_position.y - 40, 0.8)
	tween.tween_property(label, "modulate:a", 0.0, 0.8)
	tween.chain().tween_callback(label.queue_free)


# ---------------------------------------------------------------------------
# HUD
# ---------------------------------------------------------------------------

func update_labels() -> void:
	if Players.duel_mode:
		return
	update_player_labels()
	if score_label != null:
		score_label.text = "SCORE  %d" % score
	if time_label != null:
		time_label.text = "%s   %s" % [get_phase_label(), format_time(time_survived)]
	update_best_label()


## "PHASE 2" or "ENDLESS 3" for the time label.
func get_phase_label() -> String:
	if is_endless():
		return "ENDLESS %d · %s" % [endless_cycle + 1, Difficulty.name_of()]
	return "PHASE %d · %s" % [phase_index + 1, Difficulty.name_of()]


func update_player_labels() -> void:
	for id in Players.labels:
		var label := Players.labels[id] as Label
		if label == null or not is_instance_valid(label):
			continue
		var player_name := Players.name_of(id)
		var best := maxi(int(personal_best.get(player_name, 0)), int(scores.get(id, 0)))
		label.text = "%s  %d   BEST %d" % [player_name, int(scores.get(id, 0)), best]


## "BEST 4200 · 03:12.5". If this run is beating a record, the record shown
## is this run's (it updates live) and the line flashes gold once.
func update_best_label() -> void:
	if best_label == null:
		return
	var shown_score := maxi(best_score, score)
	var shown_time := maxf(best_time, time_survived)
	best_label.text = "BEST  %d  ·  %s" % [shown_score, format_time(shown_time)]

	var beating := score > best_score or time_survived > best_time
	if beating and not new_record:
		new_record = true
		best_label.modulate = Color(1.0, 0.85, 0.4, 1.0)  # gold for a moment
		best_label.create_tween().tween_property(best_label, "modulate", Color(1, 1, 1, 0.55), 1.5)


# ---------------------------------------------------------------------------
# High scores (saved in a small file with ConfigFile)
# ---------------------------------------------------------------------------

## Each difficulty has its own records. Normal uses the sections without a
## suffix ("high_score", "players"), so saves from before difficulties count.
func get_save_suffix() -> String:
	if Difficulty.level == Difficulty.NORMAL:
		return ""
	return "_" + Difficulty.name_of().to_lower()


func load_high_scores() -> void:
	var file := ConfigFile.new()
	var high_section := "high_score" + get_save_suffix()
	var players_section := "players" + get_save_suffix()
	if file.load(save_path) == OK:  # if there is no file yet, keep the zeros
		best_score = file.get_value(high_section, "score", 0)
		best_time = file.get_value(high_section, "time", 0.0)
	if file.has_section(players_section):
		for key in file.get_section_keys(players_section):
			personal_best[key] = int(file.get_value(players_section, key, 0))


## Saves the records this run beat. Each one is checked on its own: a run can
## beat the best time without beating the best score (or the other way round).
func save_high_scores() -> void:
	best_score = maxi(best_score, score)
	best_time = maxf(best_time, time_survived)
	var file := ConfigFile.new()
	file.load(save_path)  # keep the other difficulties' records
	var high_section := "high_score" + get_save_suffix()
	var players_section := "players" + get_save_suffix()
	file.set_value(high_section, "score", best_score)
	file.set_value(high_section, "time", best_time)
	for id in range(1, Players.count + 1):
		var player_name := Players.name_of(id)
		personal_best[player_name] = maxi(int(personal_best.get(player_name, 0)), int(scores.get(id, 0)))
	for key in personal_best:
		file.set_value(players_section, key, personal_best[key])
	file.save(save_path)


## Also save if the game is closed (or the scene reloaded) in the middle of a run.
func _exit_tree() -> void:
	if running:
		save_high_scores()


## 125.4 seconds -> "02:05.4"
func format_time(seconds: float) -> String:
	var minutes := int(seconds / 60.0)
	var rest := fmod(seconds, 60.0)
	return "%02d:%04.1f" % [minutes, rest]
