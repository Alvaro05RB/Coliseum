class_name WavePhase
extends Resource
## One phase of the run (see run_manager.gd). Each one is a .tres file in
## res://Phases/ that can be edited in the Inspector.
##
## A phase: "duration" seconds of normal enemies, getting harder from the
## "start_" values to the "peak_" values, then summoning stops and the boss
## appears once the enemies still alive are dead. Killing the boss starts the next phase.
## After the last phase the run goes ENDLESS (every enemy of every phase, and
## two random bosses at a time).
##
## Empty slots are fine while a phase isn't finished:
##   - no enemies -> the previous phase's enemies are used
##   - no boss    -> The Overseer is used (with this phase's boss_name)
##
## A boss scene only needs to:
##   - call get_tree().call_group("run", "boss_defeated", points, position)
##     when it dies (exactly once), and
##   - optionally show its HP with the bar from
##     get_tree().get_first_node_in_group("run").claim_boss_panel(self)
##     (returns a Control with "Name" and "Bar" children, or null), and
##     release_boss_panel(panel) when it is gone.
## Before adding it to the scene the RunManager sets "boss_name" and
## "hp_multiplier" on it (if it has those variables).

## Shown in the banner when the phase starts ("PHASE 2").
@export var phase_name: String = "PHASE"

@export_group("Enemies")
## Enemies summoned by ground spawners.
@export var ground_enemies: Array[PackedScene] = []
## Enemies summoned by air spawners.
@export var air_enemies: Array[PackedScene] = []

@export_group("Boss")
@export var boss_scene: PackedScene
## Name in the banner and above the HP bar.
@export var boss_name: String = "THE OVERSEER"

@export_group("Difficulty")
## Seconds of normal enemies before the boss.
@export var duration: float = 60.0
## How many times faster spawners summon, at the start of the phase...
@export var start_spawn_speed: float = 1.0
## ...and right before the boss.
@export var peak_spawn_speed: float = 1.5
## Most enemies alive in the WHOLE arena (all spawners together), at the
## start of the phase (1 player; co-op gets more, see RunManager)...
@export var start_max_enemies: int = 4
## ...and right before the boss.
@export var peak_max_enemies: int = 7
## How many more enemies each spawner can have alive, at the start...
@export var start_extra_enemies: int = 0
## ...and right before the boss.
@export var peak_extra_enemies: int = 1
