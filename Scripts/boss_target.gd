class_name BossTarget
extends RefCounted
## Which player a boss is after. In co-op a boss that always chased the
## nearest player would stay on one of them the whole fight, so it takes turns:
##   - it keeps its target for a few seconds ("hold_min" to "hold_max"),
##   - then switches to the other living player,
##   - and switches right away if its target dies.
## Bosses call update() every frame. retarget() asks for the switch the next
## time they choose an attack, so the target never changes mid-attack.
## With one player it is always that player.

var hold_min: float = 4.0
var hold_max: float = 7.0

var target: Node2D = null
var hold_left: float = 0.0
var switch_wanted: bool = false
## Bosses that choose the moment themselves (with retarget()) set this to
## false: then the timer only marks the switch as wanted.
var switch_on_timer: bool = true


func update(tree: SceneTree, from: Vector2, delta: float) -> Node2D:
	var alive := Players.alive(tree)
	if alive.is_empty():
		target = Players.nearest(tree, from)  # everyone is dead: any player
		return target
	hold_left -= delta
	if hold_left <= 0.0:
		switch_wanted = true
	var lost := target == null or not is_instance_valid(target) or not alive.has(target)
	if lost:
		target = Players.nearest(tree, from)
		hold_left = randf_range(hold_min, hold_max)
		switch_wanted = false
	elif switch_wanted and switch_on_timer:
		switch_to_other(alive)
	return target


## Called by a boss when it is choosing its next attack: if it has been
## after the same player long enough, it goes for the other one now.
func retarget(tree: SceneTree) -> Node2D:
	if switch_wanted:
		var alive := Players.alive(tree)
		if not alive.is_empty():
			switch_to_other(alive)
	return target


func switch_to_other(alive: Array) -> void:
	switch_wanted = false
	hold_left = randf_range(hold_min, hold_max)
	for p in alive:
		if p != target:
			target = p
			return
