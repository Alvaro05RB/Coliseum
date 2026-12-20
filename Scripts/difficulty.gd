class_name Difficulty
extends RefCounted
## The difficulty chosen in the start menu (saved with the other menu
## choices in user://players.cfg, see players.gd).
##
## Every difficulty, Normal included, scales the game's base numbers with
## the table below (Normal is a bit gentler than the raw values). Impossible uses even stronger numbers AND turns on a new ability
## for every enemy and boss: their scripts check Difficulty.is_impossible().

enum { EASY, NORMAL, HARD, IMPOSSIBLE }

const NAMES: Array[String] = ["EASY", "NORMAL", "HARD", "IMPOSSIBLE"]
const COLORS: Array[Color] = [
	Color(0.55, 1.0, 0.6),
	Color(0.9, 0.9, 1.0),
	Color(1.0, 0.65, 0.3),
	Color(1.0, 0.3, 0.35),
]
const DESCRIPTIONS: Array[String] = [
	"Weaker, slower enemies, fewer of them, more healing; duels: more HP, less damage",
	"The coliseum as it was meant to be",
	"Stronger enemies, more of them, less healing; duels: less HP, more damage",
	"Hardest enemies, new abilities; duels: low HP, high damage, rare healing"
]

## Each knob: one value per difficulty (EASY, NORMAL, HARD, IMPOSSIBLE).
const DAMAGE_TAKEN: Array[float] = [0.45, 0.9, 1.15, 1.35]
const ENEMY_HP: Array[float] = [0.65, 0.9, 1.1, 1.25]
const BOSS_HP: Array[float] = [0.7, 0.9, 1.1, 1.2]
const MOVE_SPEED: Array[float] = [0.8, 1.0, 1.0, 1.0]

## The walking / flying speeds MOVE_SPEED scales (enemies and bosses).
## Dashes, jumps (air_speed) and projectiles keep their speed, so jump
## arcs and attack ranges still work.
const MOVE_SPEED_PROPERTIES: Array[String] = [
	"speed", "fly_speed", "walk_speed", "cruise_speed",
	"rush_start_speed", "rush_speed", "roll_speed",
	"walk_speed_p1", "walk_speed_p2", "walk_speed_p3",
	"whirlwind_max_speed", "whirlwind_max_speed_p2", "whirlwind_max_speed_p3",
]
const SPAWN_SPEED: Array[float] = [0.8, 1.0, 1.15, 1.3]
const ARENA_ENEMIES: Array[int] = [-2, 0, 1, 2]
const ENEMY_CAPS: Array[int] = [0, 0, 0, 1]
const POWER_UP_INTERVAL: Array[float] = [0.8, 1.0, 1.15, 1.25]
const FIRST_AID_CHANCE: Array[float] = [0.15, 0.0, -0.05, -0.1]

static var level: int = NORMAL


static func name_of(value: int = level) -> String:
	return NAMES[clampi(value, 0, NAMES.size() - 1)]


static func color_of(value: int = level) -> Color:
	return COLORS[clampi(value, 0, COLORS.size() - 1)]


static func is_impossible() -> bool:
	return level == IMPOSSIBLE


## Multiplies the damage a player takes.
static func damage_taken() -> float:
	return DAMAGE_TAKEN[level]


static func enemy_hp() -> float:
	return ENEMY_HP[level]


static func boss_hp() -> float:
	return BOSS_HP[level]


static func move_speed() -> float:
	return MOVE_SPEED[level]


## Scales an enemy's or boss's movement speeds by move_speed(). The original
## values are remembered, so a pooled enemy that respawns doesn't stack it.
static func apply_move_speed(node: Node) -> void:
	var base: Dictionary = node.get_meta("base_move_speeds", {})
	for property in MOVE_SPEED_PROPERTIES:
		var value = node.get(property)
		if not (value is float):
			continue
		if not base.has(property):
			base[property] = value
		node.set(property, float(base[property]) * move_speed())
	node.set_meta("base_move_speeds", base)


## In duels, the monster-run damage-taken setting becomes a player-health
## multiplier: harder settings mean less health for both duelists.
static func duel_hp_multiplier() -> float:
	return DAMAGE_TAKEN[NORMAL] / DAMAGE_TAKEN[level]


## In duels, harder settings raise both players' weapon damage instead of
## making enemies tougher (there are no enemies in this mode).
static func duel_damage_multiplier() -> float:
	return ENEMY_HP[level] / ENEMY_HP[NORMAL]


## First-aid probability per duel power-up spawn. Keep healing scarce at high
## difficulty while other power-ups continue to appear normally.
const DUEL_FIRST_AID_CHANCE: Array[float] = [0.35, 0.2, 0.1, 0.03]


static func duel_first_aid_chance() -> float:
	return DUEL_FIRST_AID_CHANCE[clampi(level, EASY, IMPOSSIBLE)]


static func spawn_speed() -> float:
	return SPAWN_SPEED[level]


## Added to the most enemies alive in the arena.
static func arena_enemies() -> int:
	return ARENA_ENEMIES[level]


## Added to every enemy type's cap (RunManager.enemy_caps).
static func enemy_caps() -> int:
	return ENEMY_CAPS[level]


static func power_up_interval() -> float:
	return POWER_UP_INTERVAL[level]


## Added to the chance that a power-up is a First aid.
static func first_aid_chance() -> float:
	return FIRST_AID_CHANCE[level]
