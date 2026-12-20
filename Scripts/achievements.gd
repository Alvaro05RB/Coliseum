class_name Achievements
extends RefCounted
## Achievements, saved in user://achievements.cfg. For now one per
## difficulty: beat THE APEX (finish the run) on it. See the start menu's
## ACHIEVEMENTS screen (coop_manager.gd) and RunManager.finish_run().

const SAVE_PATH := "user://achievements.cfg"

## id, title, description. The "win_" ones are indexed by Difficulty level.
const LIST: Array[Dictionary] = [
	{"id": "win_easy", "title": "GLADIATOR", "description": "Beat THE APEX on Easy"},
	{"id": "win_normal", "title": "CHAMPION", "description": "Beat THE APEX on Normal"},
	{"id": "win_hard", "title": "WARLORD", "description": "Beat THE APEX on Hard"},
	{"id": "win_impossible", "title": "IMMORTAL", "description": "Beat THE APEX on Impossible"},
]

static var unlocked: Dictionary = {}
static var loaded: bool = false


static func load_unlocked() -> void:
	loaded = true
	unlocked = {}
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) != OK or not file.has_section("unlocked"):
		return
	for id in file.get_section_keys("unlocked"):
		if file.get_value("unlocked", id, false):
			unlocked[id] = true


static func is_unlocked(id: String) -> bool:
	if not loaded:
		load_unlocked()
	return unlocked.has(id)


## Unlocks an achievement. True only the first time (to announce it).
static func unlock(id: String) -> bool:
	if is_unlocked(id):
		return false
	unlocked[id] = true
	var file := ConfigFile.new()
	for key in unlocked:
		file.set_value("unlocked", key, true)
	file.save(SAVE_PATH)
	return true


## The achievement for beating the game on a difficulty.
static func for_difficulty(level: int) -> Dictionary:
	return LIST[clampi(level, 0, 3)]


static func unlocked_count() -> int:
	var count := 0
	for entry in LIST:
		if is_unlocked(entry["id"]):
			count += 1
	return count
