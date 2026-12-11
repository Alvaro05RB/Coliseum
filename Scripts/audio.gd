extends Node
## Global sound player. It is an AUTOLOAD called "Audio" (Project Settings >
## Globals), so any script can do:
##     Audio.play("sword_hit")
##     Audio.play_music(2)
##
## Sound effects:
##   - each one has its own volume (some sounds are much louder than others)
##   - each one can only be playing a few times at once ("max"), with a small
##     minimum time between plays ("gap"). That's what stops 6 enemies dying
##     at the same moment from making one huge, loud sound.
##   - every play gets a slightly random pitch so repeats don't sound robotic.
## Music: one loop per tile theme, restarted when it ends.

## Volume (dB), how many can play at once, and minimum seconds between plays.
const SFX := {
	"sword_swing":  {"volume": -8.0,  "max": 2, "gap": 0.05},
	"sword_hit":    {"volume": -6.0,  "max": 2, "gap": 0.05},
	"bolt_shoot":   {"volume": -11.0, "max": 3, "gap": 0.04},
	"dash":         {"volume": -8.0,  "max": 1, "gap": 0.1},
	"player_hurt":  {"volume": -7.0,  "max": 1, "gap": 0.15},
	"player_death": {"volume": -4.0,  "max": 1, "gap": 1.0},
	"shield_block": {"volume": -6.0,  "max": 1, "gap": 0.1},
	"powerup":      {"volume": -9.0,  "max": 1, "gap": 0.1},
	"rewind":       {"volume": -4.0,  "max": 1, "gap": 0.5},
	"explosion":    {"volume": -5.0,  "max": 1, "gap": 0.5},
	# Enemies: quieter, and limited, because there can be a lot of them
	"enemy_hit":    {"volume": -13.0, "max": 3, "gap": 0.04},
	"enemy_death":  {"volume": -17.0, "max": 3, "gap": 0.08},
	"enemy_slash":  {"volume": -10.0, "max": 3, "gap": 0.08},
	"card_throw":   {"volume": -12.0, "max": 3, "gap": 0.08},
	"plasma_shot":  {"volume": -10.0, "max": 2, "gap": 0.1},
	"summon":       {"volume": -19.0, "max": 2, "gap": 0.15},
	# Boss
	"boss_warning":   {"volume": -14.0, "max": 1, "gap": 1.0},
	"boss_charge":    {"volume": -9.0,  "max": 1, "gap": 0.3},
	"boss_beam_warn": {"volume": -15.0, "max": 3, "gap": 0.1},
	"boss_beam":      {"volume": -6.0,  "max": 3, "gap": 0.1},
	"boss_roar":      {"volume": -4.0,  "max": 1, "gap": 1.0},
	"boss_slam":      {"volume": -5.0,  "max": 1, "gap": 0.5},
	"boss_death":     {"volume": -2.0,  "max": 1, "gap": 1.0},
}

## Music during the boss fight (replaces the theme music until it dies).
const BOSS_MUSIC := {"file": "boss", "volume": -3.5}

## One music file per tile theme, in the same order as Coliseum.THEME_NAMES,
## with a volume correction so all of them sound about as loud.
const MUSIC := [
	{"file": "neon_grid", "volume": -2.0},
	{"file": "ember_forge", "volume": -2.3},
	{"file": "toxic_lab", "volume": -4.0},
	{"file": "crystal_vault", "volume": 0.3},
	{"file": "royal_arena", "volume": 0.1},
]

## Overall music volume (dB). Lower = quieter music.
@export var music_volume: float = -14.0
## How many sound effects can play at the same time in total.
@export var channels: int = 16

var streams: Dictionary = {}     # sound name -> AudioStream
var last_played: Dictionary = {} # sound name -> time (seconds) it last played
var players: Array = []          # AudioStreamPlayer pool for sound effects
var music_player: AudioStreamPlayer
var music_index: int = -1
var boss_music_on: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # keep playing even if the game is paused
	for sound_name in SFX:
		streams[sound_name] = load("res://Sounds/sfx/%s.wav" % sound_name)
	for i in channels:
		var player := AudioStreamPlayer.new()
		add_child(player)
		players.append(player)

	music_player = AudioStreamPlayer.new()
	add_child(music_player)
	music_player.finished.connect(music_player.play)  # loop the song


## Plays a sound effect by name (see SFX above).
func play(sound_name: String) -> void:
	if not SFX.has(sound_name):
		push_warning("Audio: unknown sound '%s'" % sound_name)
		return
	var settings: Dictionary = SFX[sound_name]
	var stream: AudioStream = streams[sound_name]

	# Too soon after the last time?
	var now := Time.get_ticks_msec() / 1000.0
	if now - last_played.get(sound_name, -100.0) < settings["gap"]:
		return
	# Already playing too many times?
	var playing := 0
	var free_player: AudioStreamPlayer = null
	for player in players:
		if player.playing:
			if player.stream == stream:
				playing += 1
		elif free_player == null:
			free_player = player
	if playing >= settings["max"] or free_player == null:
		return

	last_played[sound_name] = now
	free_player.stream = stream
	free_player.volume_db = settings["volume"]
	free_player.pitch_scale = randf_range(0.93, 1.07)
	free_player.play()


## Starts the music of a tile theme (0 to 4). If it is already playing,
## it just keeps going.
func play_music(theme_index: int) -> void:
	if theme_index < 0 or theme_index >= MUSIC.size():
		return
	if theme_index == music_index and music_player.playing and not boss_music_on:
		return
	boss_music_on = false
	music_index = theme_index
	var track: Dictionary = MUSIC[theme_index]
	music_player.stream = load("res://Sounds/music/%s.wav" % track["file"])
	music_player.volume_db = music_volume + track["volume"]
	music_player.play()


## Switches to the boss music (the theme music comes back with stop_boss_music).
func play_boss_music() -> void:
	boss_music_on = true
	music_player.stream = load("res://Sounds/music/%s.wav" % BOSS_MUSIC["file"])
	music_player.volume_db = music_volume + BOSS_MUSIC["volume"]
	music_player.play()


## Goes back to the music of the current tile theme.
func stop_boss_music() -> void:
	if not boss_music_on:
		return
	var theme := music_index
	music_index = -1  # so play_music() starts it again
	play_music(theme)
