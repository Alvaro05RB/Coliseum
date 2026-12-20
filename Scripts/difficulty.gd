class_name Difficulty
extends RefCounted
## The difficulty chosen in the start menu (saved with the other menu
## choices in user://players.cfg, see players.gd).
##
## Normal is the game as designed. Easy and Hard scale it with the table
## below. Impossible uses even stronger numbers AND turns on a new ability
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
	"Weaker enemies, fewer of them, more healing",
	"The coliseum as it was meant to be",
	"Stronger enemies, more of them, less healing",
	"Hard, and worse: every enemy and boss has a new ability",
]

## Each knob: one value per difficulty (EASY, NORMAL, HARD, IMPOSSIBLE).
const DAMAGE_TAKEN: Array[float] = [0.6, 1.0, 1.3, 1.5]
const ENEMY_HP: Array[float] = [0.8, 1.0, 1.2, 1.35]
const BOSS_HP: Array[float] = [0.8, 1.0, 1.2, 1.3]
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
