extends Node2D
## THE APEX - art rig (only used to MAKE the spritesheet, not in the game).
##
## The boss is drawn by code in _draw(): armor plates (base colour, a lighter
## band, a dark outline), neon lines (glow + core), legs solved with 2-bone IK,
## a tail chain, insect wings and effects. Everything comes from a "pose"
## (a Dictionary). Each animation is a function that gives the pose at a
## moment t (0 to 1) of the animation.
##
## bake_apex_sheet.gd draws every frame of every animation (ANIMS) and saves
## them to Sprites/apex_sheet.webp. Change a pose here and bake again.
##
## Rig space: origin = between the feet, on the ground. Facing RIGHT (+x).
## Angles of limbs are in degrees, measured from straight DOWN towards
## FORWARD (+x): 0 = down, 90 = forward, 180 = up, -90 = backwards.

## [name, frames, fps, loop]. The order is the order in the sheet.
const ANIMS := [
	["idle_blade", 8, 8.0, true],
	["walk_blade", 8, 10.0, true],
	["dash_windup", 4, 8.0, false],
	["dash", 2, 12.0, true],
	["dash_recover", 5, 10.0, false],
	["slash_wave", 6, 12.0, false],
	["leap", 5, 10.0, false],
	["slam", 5, 12.0, false],
	["transform_eye", 8, 6.0, false],
	["idle_sniper", 8, 8.0, true],
	["walk_sniper", 8, 10.0, true],
	["dash_windup_s", 4, 8.0, false],
	["dash_s", 2, 12.0, true],
	["dash_recover_s", 5, 10.0, false],
	["aim", 4, 8.0, true],
	["fire", 4, 12.0, false],
	["sweep", 4, 12.0, true],
	["overheat", 6, 8.0, true],
	["transform_wings", 8, 6.0, false],
	["fly", 6, 14.0, true],
	["dive_charge", 4, 8.0, false],
	["dive", 2, 14.0, true],
	["grounded", 6, 8.0, true],
	["drone_release", 6, 10.0, false],
	["fire_fly", 3, 12.0, false],
	["death", 12, 8.0, false],
]

const OUTLINE := Color(0.03, 0.02, 0.05)
const ARMOR_DARK := Color(0.13, 0.13, 0.19)
const ARMOR := Color(0.24, 0.24, 0.32)
const ARMOR_LIGHT := Color(0.46, 0.46, 0.58)
const RED := Color(1.0, 0.16, 0.22)
const CYAN := Color(0.35, 0.95, 1.0)
const AMBER := Color(1.0, 0.72, 0.18)

## Lengths (rig pixels)
const HIP_HEIGHT := 118.0
const THIGH := 60.0
const SHIN := 58.0
const BLADE_LENGTH := 140.0
const CANNON_LENGTH := 112.0

var pose: Dictionary = {}
var fx_points: Array = []  # [position, radius, colour] for explosions


func _ready() -> void:
	set_pose("idle_blade", 0.0)


## Sets the pose of "anim" at moment t (0..1) and redraws.
func set_pose(anim: String, t: float) -> void:
	pose = base_pose()
	fx_points = []
	if has_method("pose_" + anim):
		call("pose_" + anim, t)
	queue_redraw()


# ---------------------------------------------------------------------------
# Poses
# ---------------------------------------------------------------------------

func base_pose() -> Dictionary:
	return {
		"offset": Vector2.ZERO, "squash": 1.0, "pelvis_y": 0.0, "pelvis_rot": 0.0,
		"lean": 20.0, "head": -12.0,
		# Blade arm (near): upper arm, forearm, blade (absolute angles)
		"b_up": 35.0, "b_fore": 95.0, "b_blade": 62.0, "blade_glow": 0.35,
		# Cannon arm (far)
		"c_up": 20.0, "c_fore": 75.0, "c_gun": 80.0,
		# Legs: where the toes are (rig space)
		"toe_back": Vector2(-36, 0), "toe_front": Vector2(38, 0),
		# Tail angles (absolute), stinger size
		"tail": [-100.0, -108.0, -118.0], "stinger": 0.0,
		# Unlocked parts
		"eye": 0.0, "eye_glow": 0.5, "wings": 0.0, "flap": 0.0, "wing_sweep": 0.0,
		# Effects
		"charge": 0.0, "charge_at": "blade", "muzzle": 0.0, "smear": 0.0,
		"scarf": 0.0, "flash": 0.0, "alpha": 1.0, "jitter": Vector2.ZERO,
		"vent": 0.0,
	}


func wave(t: float, cycles: float = 1.0, phase: float = 0.0) -> float:
	return sin((t * cycles + phase) * TAU)


func ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 3.0)


func ease_in_out(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Blend the current pose towards "other" values by amount k.
func blend(other: Dictionary, k: float) -> void:
	for key in other:
		var a = pose[key]
		var b = other[key]
		if a is Array:
			var mixed := []
			for i in a.size():
				mixed.append(lerpf(a[i], b[i], k))
			pose[key] = mixed
		elif a is String:
			pose[key] = b if k >= 0.5 else a
		else:
			pose[key] = lerp(a, b, k)


func breathe(t: float, amount: float = 1.0) -> void:
	pose.pelvis_y += wave(t) * 3.0 * amount
	pose.lean += wave(t, 1.0, 0.25) * 1.5 * amount
	pose.head += wave(t, 1.0, 0.1) * 2.0 * amount
	pose.b_blade += wave(t, 1.0, 0.3) * 3.0 * amount
	pose.tail = [pose.tail[0] + wave(t) * 4.0, pose.tail[1] + wave(t, 1.0, 0.15) * 7.0,
		pose.tail[2] + wave(t, 1.0, 0.3) * 10.0]
	pose.scarf = t


func walk_cycle(t: float) -> void:
	var stride := 40.0
	var front := wave(t, 1.0, 0.25)
	var back := wave(t, 1.0, 0.75)
	pose.toe_front = Vector2(4 + stride * front, -maxf(0.0, wave(t)) * 26.0)
	pose.toe_back = Vector2(-4 + stride * back, -maxf(0.0, -wave(t)) * 26.0)
	pose.pelvis_y += -absf(wave(t, 2.0)) * 6.0 + 3.0
	pose.lean += 4.0
	pose.b_up += front * 8.0
	pose.c_up -= front * 8.0
	pose.tail = [pose.tail[0] + wave(t) * 6.0, pose.tail[1] + wave(t, 1.0, 0.2) * 10.0,
		pose.tail[2] + wave(t, 1.0, 0.4) * 14.0]
	pose.scarf = t


func sniper_stance() -> void:
	pose.eye = 1.0
	pose.eye_glow = 0.7
	pose.c_up = 55.0
	pose.c_fore = 88.0
	pose.c_gun = 92.0
	pose.b_up = 15.0
	pose.b_fore = 40.0
	pose.b_blade = 30.0
	pose.blade_glow = 0.2


func swarm_stance() -> void:
	sniper_stance()
	pose.wings = 1.0
	pose.stinger = 1.0


func pose_idle_blade(t: float) -> void:
	breathe(t)


func pose_walk_blade(t: float) -> void:
	walk_cycle(t)


func dash_windup(t: float) -> void:
	var k := ease_out(t)
	blend({"squash": 0.86, "pelvis_y": 22.0, "lean": 46.0, "head": -30.0,
		"b_up": -45.0, "b_fore": -20.0, "b_blade": -70.0, "blade_glow": 1.0,
		"toe_back": Vector2(-60, 0), "toe_front": Vector2(46, 0)}, k)
	pose.charge = k
	pose.charge_at = "blade"
	pose.scarf = t * 0.5


func dash_pose(t: float) -> void:
	blend({"squash": 0.86, "pelvis_y": 26.0, "lean": 58.0, "head": -40.0,
		"b_up": 72.0, "b_fore": 92.0, "b_blade": 94.0, "blade_glow": 1.0,
		"toe_back": Vector2(-84, 0), "toe_front": Vector2(66, -6),
		"tail": [-84.0, -86.0, -90.0]}, 1.0)
	pose.smear = 1.0
	pose.jitter = Vector2(0, 2) if int(t * 2.0) % 2 == 0 else Vector2(0, -2)
	pose.scarf = t * 3.0


func dash_recover(t: float) -> void:
	dash_pose(0.0)
	pose.smear = 0.0
	pose.jitter = Vector2.ZERO
	# The blade swings up through the front, then settles
	var swing := sin(ease_out(t) * PI)
	pose.b_blade = lerpf(94.0, 62.0, ease_in_out(t)) + swing * 70.0
	pose.b_fore = lerpf(92.0, 95.0, t) + swing * 30.0
	var settle := ease_in_out(t)
	blend({"squash": 1.0, "pelvis_y": 0.0, "lean": 20.0, "head": -12.0,
		"b_up": 35.0, "blade_glow": 0.35, "toe_back": Vector2(-36, 0),
		"toe_front": Vector2(38, 0), "tail": [-100.0, -108.0, -118.0]}, settle)


func pose_dash_windup(t: float) -> void:
	dash_windup(t)


func pose_dash(t: float) -> void:
	dash_pose(t)


func pose_dash_recover(t: float) -> void:
	dash_recover(t)


func pose_dash_windup_s(t: float) -> void:
	sniper_stance()
	dash_windup(t)


func pose_dash_s(t: float) -> void:
	sniper_stance()
	dash_pose(t)


func pose_dash_recover_s(t: float) -> void:
	sniper_stance()
	dash_recover(t)


## Blade raised over the head (t < 0.45), then a big downward slash.
func pose_slash_wave(t: float) -> void:
	if t < 0.45:
		var k := ease_out(t / 0.45)
		blend({"b_up": 160.0, "b_fore": 175.0, "b_blade": 200.0, "blade_glow": 1.0,
			"lean": 6.0, "head": -20.0, "pelvis_y": -6.0}, k)
		pose.charge = k
	else:
		var k := ease_out((t - 0.45) / 0.55)
		blend({"b_up": 160.0, "b_fore": 175.0, "b_blade": 200.0, "lean": 6.0,
			"pelvis_y": -6.0}, 1.0)
		blend({"b_up": 70.0, "b_fore": 70.0, "b_blade": 40.0, "blade_glow": 0.8,
			"lean": 42.0, "head": -30.0, "pelvis_y": 14.0, "squash": 0.92,
			"toe_front": Vector2(56, 0)}, k)
		pose.smear = 1.0 - k
	pose.scarf = t


func pose_leap(t: float) -> void:
	if t < 0.4:
		var k := ease_out(t / 0.4)
		blend({"squash": 0.8, "pelvis_y": 26.0, "lean": 40.0, "b_up": -20.0,
			"b_fore": 10.0, "b_blade": -30.0}, k)
	else:
		var k := ease_out((t - 0.4) / 0.6)
		blend({"squash": 0.8, "pelvis_y": 26.0, "lean": 40.0}, 1.0 - k)
		blend({"squash": 1.12, "pelvis_y": -10.0, "lean": 10.0, "b_up": 150.0,
			"b_fore": 165.0, "b_blade": 185.0, "blade_glow": 1.0, "head": -25.0,
			"toe_back": Vector2(-30, -46), "toe_front": Vector2(30, -40),
			"tail": [-70.0, -60.0, -50.0]}, k)
	pose.scarf = t


func pose_slam(t: float) -> void:
	# Impact on the first frames, then back up a little
	var hit := 1.0 - ease_out(t)
	blend({"squash": 0.76, "pelvis_y": 30.0, "lean": 55.0, "head": -45.0,
		"b_up": 60.0, "b_fore": 30.0, "b_blade": 8.0, "blade_glow": 1.0,
		"toe_back": Vector2(-62, 0), "toe_front": Vector2(62, 0),
		"tail": [-80.0, -70.0, -60.0]}, 0.35 + hit * 0.65)
	pose.flash = hit * 0.5
	pose.scarf = t


## Roar: stands tall, the scope-eye opens on the shoulder.
func pose_transform_eye(t: float) -> void:
	var rise := ease_in_out(minf(t / 0.5, 1.0))
	blend({"lean": -6.0, "head": -38.0, "pelvis_y": -8.0, "b_up": 120.0,
		"b_fore": 140.0, "b_blade": 150.0, "c_up": 110.0, "c_fore": 130.0,
		"c_gun": 140.0}, rise)
	pose.eye = ease_out(clampf((t - 0.3) / 0.4, 0.0, 1.0))
	pose.eye_glow = 1.0
	pose.flash = 0.6 if (t > 0.3 and t < 0.6) else 0.0
	pose.jitter = Vector2(wave(t, 9.0) * 3.0, 0) if t > 0.3 else Vector2.ZERO
	if t > 0.75:
		sniper_stance()
		blend({"lean": -6.0, "head": -38.0}, 1.0 - (t - 0.75) / 0.25)
	pose.scarf = t * 2.0


func pose_idle_sniper(t: float) -> void:
	sniper_stance()
	breathe(t)
	pose.eye_glow = 0.6 + wave(t) * 0.2


func pose_walk_sniper(t: float) -> void:
	sniper_stance()
	walk_cycle(t)


func pose_aim(t: float) -> void:
	sniper_stance()
	blend({"lean": 12.0, "head": -4.0, "c_up": 82.0, "c_fore": 92.0, "c_gun": 90.0,
		"toe_back": Vector2(-56, 0), "toe_front": Vector2(46, 0), "pelvis_y": 8.0}, 1.0)
	pose.eye_glow = 0.8 + wave(t) * 0.2
	pose.charge = 0.5 + wave(t) * 0.25
	pose.charge_at = "muzzle"
	pose.scarf = t


func pose_fire(t: float) -> void:
	pose_aim(0.0)
	var kick := sin(ease_out(t) * PI) if t > 0.0 else 0.0
	pose.c_gun = 90.0 + kick * 18.0
	pose.c_fore = 92.0 + kick * 12.0
	pose.lean = 12.0 - kick * 10.0
	pose.muzzle = 1.0 - t
	pose.charge = 0.0
	pose.eye_glow = 1.0
	pose.scarf = t


func pose_sweep(t: float) -> void:
	sniper_stance()
	blend({"lean": 4.0, "head": -30.0, "c_up": 140.0, "c_fore": 150.0, "c_gun": 155.0,
		"toe_back": Vector2(-58, 0), "toe_front": Vector2(50, 0), "pelvis_y": 6.0}, 1.0)
	pose.muzzle = 0.8 + wave(t, 2.0) * 0.2
	pose.eye_glow = 1.0
	pose.jitter = Vector2(wave(t, 2.0) * 1.5, 0)
	pose.scarf = t


## Slumped, smoking, the eye flickers: the opening.
func pose_overheat(t: float) -> void:
	sniper_stance()
	blend({"lean": 42.0, "pelvis_y": 20.0, "squash": 0.94, "head": 18.0,
		"c_up": 8.0, "c_fore": 12.0, "c_gun": 4.0, "b_up": 5.0, "b_fore": 10.0,
		"b_blade": 4.0, "blade_glow": 0.1, "tail": [-90.0, -80.0, -70.0]}, 1.0)
	breathe(t, 2.0)
	pose.eye_glow = 0.2 + (0.6 if int(t * 6.0) % 3 == 0 else 0.0)
	pose.vent = 0.6 + wave(t, 2.0) * 0.4


## Wings burst out of the back, the tail grows a stinger.
func pose_transform_wings(t: float) -> void:
	sniper_stance()
	var rise := ease_in_out(minf(t / 0.4, 1.0))
	blend({"lean": -4.0, "head": -40.0, "pelvis_y": -6.0, "b_up": 110.0, "b_fore": 120.0,
		"b_blade": 140.0}, rise)
	var unfold := ease_out(clampf((t - 0.25) / 0.5, 0.0, 1.0))
	pose.wings = unfold * (1.0 + 0.15 * sin(unfold * PI))  # a little overshoot
	pose.flap = wave(t, 2.0) * unfold
	pose.stinger = ease_out(clampf((t - 0.4) / 0.4, 0.0, 1.0))
	pose.flash = 0.6 if (t > 0.25 and t < 0.5) else 0.0
	pose.jitter = Vector2(wave(t, 9.0) * 3.0, 0) if t > 0.25 and t < 0.7 else Vector2.ZERO
	pose.scarf = t * 2.0


func fly_pose(t: float) -> void:
	swarm_stance()
	blend({"lean": 30.0, "head": -16.0, "pelvis_y": -4.0,
		"toe_back": Vector2(-30, -30), "toe_front": Vector2(22, -22),
		"tail": [-60.0, -30.0, 0.0], "b_up": 50.0, "b_fore": 90.0, "b_blade": 70.0}, 1.0)
	pose.flap = wave(t, 2.0)
	pose.pelvis_y += wave(t, 2.0, 0.25) * 4.0
	pose.scarf = t * 2.0


func pose_fly(t: float) -> void:
	fly_pose(t)


func pose_dive_charge(t: float) -> void:
	fly_pose(t)
	var k := ease_out(t)
	blend({"lean": 60.0, "head": -45.0, "b_up": 80.0, "b_fore": 100.0, "b_blade": 100.0,
		"blade_glow": 1.0, "wing_sweep": 0.6, "tail": [-90.0, -100.0, -110.0]}, k)
	pose.flap = wave(t, 4.0) * (1.0 - k)
	pose.charge = k
	pose.charge_at = "stinger"
	pose.jitter = Vector2(wave(t, 7.0) * 2.0 * k, 0)


func pose_dive(t: float) -> void:
	fly_pose(t)
	blend({"lean": 75.0, "head": -60.0, "b_up": 95.0, "b_fore": 105.0, "b_blade": 110.0,
		"blade_glow": 1.0, "wing_sweep": 1.0, "toe_back": Vector2(-50, -36),
		"toe_front": Vector2(-10, -30), "tail": [-95.0, -95.0, -95.0]}, 1.0)
	pose.flap = 0.0
	pose.smear = 1.0
	pose.jitter = Vector2(0, 2) if int(t * 2.0) % 2 == 0 else Vector2(0, -2)


## Crashed into the floor: blade stuck, wings drooping. The opening.
func pose_grounded(t: float) -> void:
	swarm_stance()
	blend({"lean": 50.0, "pelvis_y": 26.0, "squash": 0.9, "head": 10.0,
		"b_up": 60.0, "b_fore": 40.0, "b_blade": 2.0, "blade_glow": 0.15,
		"c_up": 10.0, "c_fore": 20.0, "c_gun": 10.0,
		"toe_back": Vector2(-60, 0), "toe_front": Vector2(52, 0),
		"wing_sweep": -0.4, "tail": [-85.0, -75.0, -65.0]}, 1.0)
	breathe(t, 2.0)
	pose.flap = wave(t) * 0.15
	pose.wings = 0.75
	pose.eye_glow = 0.2 + (0.6 if int(t * 6.0) % 3 == 1 else 0.0)
	pose.vent = 0.4 + wave(t, 2.0) * 0.3


## The tail curls under the body and the stinger pulses out drones.
func pose_drone_release(t: float) -> void:
	fly_pose(t)
	var curl := sin(ease_in_out(t) * PI)
	blend({"tail": [-20.0, 40.0, 90.0], "lean": 10.0, "head": -30.0}, curl)
	pose.charge = curl
	pose.charge_at = "stinger"
	pose.flap = wave(t, 3.0)


func pose_fire_fly(t: float) -> void:
	fly_pose(t)
	pose.c_up = 80.0
	pose.c_fore = 95.0
	var kick := sin(ease_out(t) * PI)
	pose.c_gun = 95.0 + kick * 18.0
	pose.muzzle = 1.0 - t


## Convulses and glitches, then blows up.
func pose_death(t: float) -> void:
	swarm_stance()
	var droop := ease_in_out(minf(t / 0.5, 1.0))
	blend({"lean": 60.0, "pelvis_y": 30.0, "squash": 0.86, "head": 40.0, "b_up": 0.0,
		"b_fore": 0.0, "b_blade": -10.0, "blade_glow": 0.0, "c_up": 0.0, "c_fore": 5.0,
		"c_gun": 0.0, "wings": 0.5, "tail": [-80.0, -60.0, -30.0]}, droop)
	var frame := int(t * 11.0 + 0.5)
	pose.jitter = Vector2(wave(t, 13.0) * 6.0, wave(t, 7.0) * 3.0) if t < 0.6 else Vector2.ZERO
	pose.flash = 0.8 if frame % 2 == 1 and t < 0.55 else 0.0
	pose.eye_glow = 1.0 if frame % 2 == 0 else 0.0
	pose.alpha = 1.0 - ease_in_out(clampf((t - 0.5) / 0.35, 0.0, 1.0))
	# Explosions on the body from the middle of the animation
	if t >= 0.4:
		var k := (t - 0.4) / 0.6
		var spots := [Vector2(-10, -150), Vector2(40, -210), Vector2(-60, -110),
			Vector2(20, -90), Vector2(-30, -190)]
		for i in spots.size():
			var local_k := clampf(k * 1.6 - i * 0.12, 0.0, 1.0)
			if local_k > 0.0:
				fx_points.append([spots[i], 20.0 + local_k * 70.0, local_k])


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func dir(angle_deg: float) -> Vector2:
	var a := deg_to_rad(angle_deg)
	return Vector2(sin(a), cos(a))


## Rig space -> drawing space (squash around the feet, offset, jitter).
func base_transform() -> Transform2D:
	var squash: float = pose.squash
	var stretch := 1.0 + (1.0 - squash) * 0.5
	return Transform2D(0.0, Vector2(stretch, squash), 0.0, pose.offset + pose.jitter)


func _draw() -> void:
	if pose.is_empty():
		return
	draw_set_transform_matrix(base_transform())
	var alpha: float = pose.alpha

	var pelvis := Transform2D(deg_to_rad(pose.pelvis_rot), Vector2(0, -HIP_HEIGHT + pose.pelvis_y))
	var torso := pelvis * Transform2D(deg_to_rad(pose.lean), Vector2(6, -8))
	var head := torso * Transform2D(deg_to_rad(pose.head), Vector2(1.35, 1.35), 0.0, Vector2(44, -110))

	# Arm joints
	var b_shoulder: Vector2 = torso * Vector2(22, -86)
	var b_elbow: Vector2 = b_shoulder + dir(pose.b_up) * 48.0
	var b_hand: Vector2 = b_elbow + dir(pose.b_fore) * 46.0
	var c_shoulder: Vector2 = torso * Vector2(4, -94)
	var c_elbow: Vector2 = c_shoulder + dir(pose.c_up) * 44.0
	var c_hand: Vector2 = c_elbow + dir(pose.c_fore) * 36.0

	# Tail chain
	var tail_points: Array = [pelvis * Vector2(-30, 2)]
	var tail_lengths := [46.0, 40.0, 34.0]
	for i in 3:
		tail_points.append(tail_points[i] + dir(pose.tail[i]) * tail_lengths[i])

	# --- Back layer --------------------------------------------------------
	draw_smear(alpha)
	draw_wings(torso, alpha, true)
	draw_scarf(head, alpha)
	draw_tail(tail_points, alpha)
	draw_leg(pelvis * Vector2(-6, 6), pose.toe_back, alpha, true)
	draw_cannon_arm(c_shoulder, c_elbow, c_hand, alpha)
	draw_wings(torso, alpha, false)

	# --- Body --------------------------------------------------------------
	plate(pelvis, [Vector2(-40, -18), Vector2(30, -20), Vector2(40, 8), Vector2(10, 26),
		Vector2(-30, 20)], ARMOR, alpha)
	draw_torso(torso, alpha)
	draw_scope(torso, alpha)

	# --- Front layer -------------------------------------------------------
	draw_leg(pelvis * Vector2(4, 6), pose.toe_front, alpha, false)
	draw_head(head, alpha)
	draw_blade_arm(b_shoulder, b_elbow, b_hand, alpha)
	draw_effects(b_hand, c_hand, tail_points[3], torso, alpha)

	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_explosions()


func with_alpha(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)


## Brightens a colour when the pose flashes white.
func lit(c: Color) -> Color:
	var f: float = pose.flash
	return c.lerp(Color(1, 1, 1, c.a), f * 0.75)


## An armor plate: base, lighter band (top-left), dark band, outline.
func plate(xf: Transform2D, points: Array, base: Color, alpha: float, outline_width: float = 3.0) -> void:
	var p := PackedVector2Array()
	for point in points:
		p.append(xf * point)
	var centre := Vector2.ZERO
	for point in p:
		centre += point
	centre /= p.size()
	if Geometry2D.triangulate_polygon(p).is_empty():
		return  # a pose folded the shape onto itself: skip it this frame
	draw_colored_polygon(p, with_alpha(lit(base), alpha))
	var light := PackedVector2Array()
	var dark := PackedVector2Array()
	for point in p:
		light.append(centre + (point - centre) * 0.66 + Vector2(-2, -4))
		dark.append(centre + (point - centre) * 0.8 + Vector2(2, 5))
	draw_colored_polygon(dark, with_alpha(lit(base.darkened(0.35)), alpha * 0.6))
	draw_colored_polygon(light, with_alpha(lit(base.lerp(ARMOR_LIGHT, 0.6)), alpha * 0.75))
	var closed := p.duplicate()
	closed.append(p[0])
	draw_polyline(closed, with_alpha(OUTLINE, alpha), outline_width, true)


## A limb between two points: a tapered plate.
func limb(a: Vector2, b: Vector2, width_a: float, width_b: float, base: Color, alpha: float) -> void:
	var along := (b - a).normalized()
	var side := Vector2(-along.y, along.x)
	plate(Transform2D.IDENTITY, [a + side * width_a, b + side * width_b, b + along * width_b * 0.6,
		b - side * width_b, a - side * width_a, a - along * width_a * 0.5], base, alpha)


## Neon line: a wide soft glow, the colour, and a bright core.
func neon(points: PackedVector2Array, color: Color, width: float, alpha: float, glow: float = 1.0) -> void:
	if points.size() < 2:
		return
	draw_polyline(points, with_alpha(color, 0.22 * glow * alpha), width * 3.2, true)
	draw_polyline(points, with_alpha(color, 0.9 * alpha), width, true)
	draw_polyline(points, with_alpha(color.lerp(Color.WHITE, 0.65), alpha), maxf(width * 0.35, 1.0), true)


func glow_circle(centre: Vector2, radius: float, color: Color, strength: float) -> void:
	for i in 4:
		var k := 1.0 - i * 0.25
		draw_circle(centre, radius * (0.4 + k * 0.9), with_alpha(color, strength * 0.18 * (i + 1)), true, -1.0, true)
	draw_circle(centre, radius * 0.3, with_alpha(color.lerp(Color.WHITE, 0.7), strength), true, -1.0, true)


func draw_torso(xf: Transform2D, alpha: float) -> void:
	# Spine spikes on the back (behind the chest)
	for i in 5:
		var y := -10.0 - i * 24.0
		plate(xf, [Vector2(-34 + i * 3, y), Vector2(-62 + i * 5, y - 22), Vector2(-30 + i * 3, y - 16)],
			ARMOR_LIGHT, alpha, 2.0)
	# Main chest: a heavy wedge leaning forward from the pelvis
	plate(xf, [Vector2(-36, 10), Vector2(30, 12), Vector2(58, -50), Vector2(52, -106),
		Vector2(6, -122), Vector2(-40, -80)], ARMOR, alpha)
	# Belly plates
	plate(xf, [Vector2(-14, -2), Vector2(24, 0), Vector2(32, -30), Vector2(-8, -36)], ARMOR_DARK, alpha, 2.0)
	plate(xf, [Vector2(-6, -42), Vector2(38, -40), Vector2(46, -70), Vector2(2, -78)], ARMOR_DARK, alpha, 2.0)
	# Core: a red reactor in the chest
	glow_circle(xf * Vector2(28, -58), 12.0, RED, alpha * (0.5 + pose.blade_glow * 0.5))
	# Neon seams
	neon(PackedVector2Array([xf * Vector2(-26, -10), xf * Vector2(-4, -60), xf * Vector2(14, -112)]),
		RED, 2.5, alpha, 0.8)
	neon(PackedVector2Array([xf * Vector2(32, 6), xf * Vector2(54, -48)]), RED, 2.0, alpha, 0.6)
	# Shoulder armor (near side): big layered pauldron
	plate(xf, [Vector2(0, -110), Vector2(44, -114), Vector2(56, -84), Vector2(34, -66), Vector2(2, -76)],
		ARMOR_LIGHT.darkened(0.15), alpha)
	plate(xf, [Vector2(8, -90), Vector2(48, -92), Vector2(54, -76), Vector2(34, -62), Vector2(10, -70)],
		ARMOR, alpha, 2.0)
	neon(PackedVector2Array([xf * Vector2(6, -104), xf * Vector2(42, -108)]), RED, 1.6, alpha, 0.5)


func draw_head(xf: Transform2D, alpha: float) -> void:
	# Horns (swept back)
	plate(xf, [Vector2(-8, -14), Vector2(6, -22), Vector2(-50, -54), Vector2(-30, -34)], ARMOR_LIGHT, alpha, 2.0)
	plate(xf, [Vector2(6, -22), Vector2(18, -24), Vector2(-18, -70), Vector2(-4, -40)], ARMOR_LIGHT, alpha, 2.0)
	# Lower jaw (lizard snout)
	plate(xf, [Vector2(6, 6), Vector2(46, 2), Vector2(40, 14), Vector2(4, 18)], ARMOR_DARK, alpha, 2.0)
	# Helmet
	plate(xf, [Vector2(-18, -8), Vector2(2, -26), Vector2(30, -22), Vector2(50, -4), Vector2(34, 8),
		Vector2(-8, 12)], ARMOR, alpha)
	# Visor: red neon slit, and the eye glint
	neon(PackedVector2Array([xf * Vector2(12, -8), xf * Vector2(46, -4)]), RED, 3.0, alpha, 1.2)
	glow_circle(xf * Vector2(40, -5), 7.0, RED, alpha)


## Scarf ribbons from the back of the head, trailing behind (drawn behind
## the body so they don't cross the chest).
func draw_scarf(xf: Transform2D, alpha: float) -> void:
	for ribbon in 2:
		var start: Vector2 = xf * Vector2(-16, 6 + ribbon * 4)
		var points := PackedVector2Array([start])
		for k in range(1, 8):
			var phase: float = pose.scarf * TAU + k * 0.9 + ribbon * 1.7
			points.append(start + Vector2(-k * 17.0, k * (2.0 + ribbon * 3.0) + sin(phase) * k * 2.0))
		for k in points.size() - 1:
			var w := lerpf(11.0, 3.0, float(k) / (points.size() - 1))
			draw_line(points[k], points[k + 1], with_alpha(lit(RED.darkened(0.35)), alpha), w, true)
		neon(points, RED, 1.4, alpha, 0.4)


func draw_blade_arm(shoulder: Vector2, elbow: Vector2, hand: Vector2, alpha: float) -> void:
	limb(shoulder, elbow, 15, 12, ARMOR, alpha)
	limb(elbow, hand, 13, 11, ARMOR_LIGHT.darkened(0.25), alpha)
	# The blade
	var d := dir(pose.b_blade)
	var side := Vector2(-d.y, d.x)
	var tip := hand + d * BLADE_LENGTH
	var glow: float = pose.blade_glow
	var blade := PackedVector2Array([hand + side * 6, hand + d * (BLADE_LENGTH - 18) + side * 5,
		tip, hand + d * (BLADE_LENGTH - 18) - side * 4, hand - side * 5])
	draw_colored_polygon(blade, with_alpha(RED.lerp(Color.WHITE, 0.15 + glow * 0.25), alpha))
	neon(PackedVector2Array([hand + d * 6, tip]), RED, 3.0 + glow * 3.0, alpha, 0.6 + glow * 1.2)
	# Guard
	plate(Transform2D.IDENTITY, [hand + side * 12, hand + side * 12 + d * 8, hand - side * 12 + d * 8,
		hand - side * 12], ARMOR_DARK, alpha, 2.0)


func draw_cannon_arm(shoulder: Vector2, elbow: Vector2, hand: Vector2, alpha: float) -> void:
	var dark := ARMOR.darkened(0.25)  # far side: a bit darker
	limb(shoulder, elbow, 13, 11, dark, alpha)
	limb(elbow, hand, 11, 10, dark, alpha)
	var d := dir(pose.c_gun)
	var side := Vector2(-d.y, d.x)
	var muzzle := hand + d * CANNON_LENGTH
	plate(Transform2D.IDENTITY, [hand - d * 18 + side * 10, hand + d * 40 + side * 12,
		muzzle + side * 6, muzzle - side * 6, hand + d * 40 - side * 10, hand - d * 18 - side * 9],
		ARMOR_DARK, alpha)
	# Scope rail and cyan lines
	neon(PackedVector2Array([hand + d * 10 + side * 6, muzzle + side * 3]), CYAN, 1.8, alpha, 0.6)
	glow_circle(muzzle, 5.0, CYAN, alpha * (0.4 + pose.muzzle))


func draw_scope(torso: Transform2D, alpha: float) -> void:
	var open: float = pose.eye
	if open <= 0.01:
		return
	var centre: Vector2 = torso * Vector2(-8, -92)
	var r := 16.0 * open
	draw_circle(centre, r + 4, with_alpha(OUTLINE, alpha), true, -1.0, true)
	draw_circle(centre, r, with_alpha(ARMOR_DARK, alpha), true, -1.0, true)
	draw_arc(centre, r - 2, 0, TAU, 24, with_alpha(CYAN, alpha * 0.9), 2.5, true)
	glow_circle(centre, r * 0.8, CYAN, alpha * open * (0.3 + pose.eye_glow * 0.7))


func draw_leg(hip: Vector2, toe: Vector2, alpha: float, far: bool) -> void:
	var ankle := toe + Vector2(-26, -28)
	# 2-bone IK: hip -> knee -> ankle, knee bends forward
	var to_ankle := ankle - hip
	var dist := clampf(to_ankle.length(), 10.0, THIGH + SHIN - 0.5)
	var cos_a := (THIGH * THIGH + dist * dist - SHIN * SHIN) / (2.0 * THIGH * dist)
	var a := acos(clampf(cos_a, -1.0, 1.0))
	var base_dir := to_ankle.normalized()
	var k1 := hip + base_dir.rotated(a) * THIGH
	var k2 := hip + base_dir.rotated(-a) * THIGH
	var knee := k1 if k1.x > k2.x else k2
	var color := ARMOR.darkened(0.3) if far else ARMOR
	limb(hip, knee, 22, 15, color, alpha)
	limb(knee, ankle, 13, 9, color.lerp(ARMOR_LIGHT, 0.2), alpha)
	limb(ankle, toe, 9, 6, color, alpha)
	# Claws
	plate(Transform2D.IDENTITY, [toe + Vector2(-2, -6), toe + Vector2(16, -2), toe + Vector2(18, 2),
		toe + Vector2(-2, 2)], ARMOR_LIGHT, alpha, 2.0)
	if not far:
		neon(PackedVector2Array([knee + Vector2(4, 2), ankle + Vector2(4, 0)]), RED, 1.6, alpha, 0.5)


func draw_tail(points: Array, alpha: float) -> void:
	var widths := [19.0, 13.0, 8.0, 3.0]
	for i in 3:
		limb(points[i], points[i + 1], widths[i], widths[i + 1], ARMOR.darkened(0.15), alpha)
	var tip: Vector2 = points[3]
	var s: float = pose.stinger
	if s > 0.01:
		var d: Vector2 = (points[3] - points[2]).normalized()
		var side := Vector2(-d.y, d.x)
		var stinger := PackedVector2Array([tip + side * 9 * s, tip + d * 34 * s, tip - side * 9 * s])
		draw_colored_polygon(stinger, with_alpha(lit(AMBER), alpha))
		neon(PackedVector2Array([tip, tip + d * 34 * s]), AMBER, 2.0, alpha, s)


## Four translucent insect wings. "behind" = the far pair.
func draw_wings(torso: Transform2D, alpha: float, behind: bool) -> void:
	var open: float = pose.wings
	if open <= 0.01:
		return
	var root: Vector2 = torso * Vector2(-20, -92)
	var flap: float = pose.flap
	var sweep: float = pose.wing_sweep
	# [angle when open, length]: the far pair is a bit higher and smaller
	var specs := [[-172.0, 150.0], [-128.0, 118.0]] if behind else [[-150.0, 165.0], [-105.0, 128.0]]
	for spec in specs:
		var angle: float = lerpf(-80.0, spec[0], minf(open, 1.0)) + (spec[0] + 80.0) * maxf(open - 1.0, 0.0)
		angle += flap * 26.0 - sweep * 40.0
		var length: float = spec[1] * lerpf(0.3, 1.0, minf(open, 1.0))
		var d := dir(angle)
		var side := Vector2(-d.y, d.x)
		var w := length * 0.34
		# A leaf: narrow at the root, wide in the middle, rounded tip
		var points := PackedVector2Array([root,
			root + d * length * 0.22 + side * w * 0.7,
			root + d * length * 0.55 + side * w,
			root + d * length * 0.88 + side * w * 0.6,
			root + d * length,
			root + d * length * 0.86 - side * w * 0.35,
			root + d * length * 0.45 - side * w * 0.45,
			root + d * length * 0.12 - side * w * 0.2])
		var tint := AMBER.darkened(0.3) if behind else AMBER
		draw_colored_polygon(points, with_alpha(lit(tint), 0.22 * alpha))
		# Inner sheen (smaller, lighter)
		var sheen := PackedVector2Array()
		var centre := root + d * length * 0.5
		for p in points:
			sheen.append(centre + (p - centre) * 0.6 + side * 4)
		draw_colored_polygon(sheen, with_alpha(tint.lerp(Color.WHITE, 0.4), 0.14 * alpha))
		var closed := points.duplicate()
		closed.append(points[0])
		draw_polyline(closed, with_alpha(tint, 0.9 * alpha), 2.0, true)
		# Veins: the main one and branches
		neon(PackedVector2Array([root, root + d * length * 0.95]), tint, 1.4, alpha, 0.5)
		for b in 3:
			var from := root + d * length * (0.25 + b * 0.22)
			draw_line(from, from + d * length * 0.18 + side * w * (0.75 - b * 0.15),
				with_alpha(tint, 0.65 * alpha), 1.2, true)
			draw_line(from, from + d * length * 0.15 - side * w * 0.35, with_alpha(tint, 0.45 * alpha), 1.0, true)


func draw_smear(alpha: float) -> void:
	var s: float = pose.smear
	if s <= 0.01:
		return
	# Red speed streaks behind the body
	for i in 6:
		var y := -40.0 - i * 26.0
		var length := 90.0 + (i % 3) * 40.0
		draw_line(Vector2(-40, y), Vector2(-40 - length, y + 4), with_alpha(RED, 0.25 * s * alpha), 10.0 - i, true)
		draw_line(Vector2(-30, y), Vector2(-30 - length * 0.6, y + 2), with_alpha(Color.WHITE, 0.3 * s * alpha), 2.0, true)


func draw_effects(blade_hand: Vector2, cannon_hand: Vector2, tail_tip: Vector2, torso: Transform2D, alpha: float) -> void:
	var charge: float = pose.charge
	if charge > 0.01:
		var at: String = pose.charge_at
		var where := blade_hand
		var color := RED
		if at == "muzzle":
			where = cannon_hand + dir(pose.c_gun) * CANNON_LENGTH
			color = CYAN
		elif at == "stinger":
			where = tail_tip
			color = AMBER
		glow_circle(where, 10.0 + charge * 16.0, color, charge * alpha)
	var muzzle: float = pose.muzzle
	if muzzle > 0.01:
		var tip := cannon_hand + dir(pose.c_gun) * CANNON_LENGTH
		glow_circle(tip, 14.0 + muzzle * 18.0, CYAN, muzzle * alpha)
		var d := dir(pose.c_gun)
		draw_line(tip, tip + d * 40.0 * muzzle, with_alpha(Color.WHITE, muzzle * alpha), 6.0, true)
	var vent: float = pose.vent
	if vent > 0.01:
		for i in 3:
			glow_circle(torso * Vector2(-30 + i * 4, -30 - i * 24), 6.0 + vent * 5.0, Color(1.0, 0.45, 0.15), vent * alpha)


func draw_explosions() -> void:
	for fx in fx_points:
		var centre: Vector2 = base_transform() * fx[0]
		var radius: float = fx[1]
		var k: float = fx[2]
		var fade := 1.0 - k
		draw_circle(centre, radius * 1.15, Color(0.25, 0.22, 0.25, 0.45 * fade + 0.1), true, -1.0, true)
		draw_circle(centre, radius, Color(1.0, 0.35, 0.15, 0.85 * fade), true, -1.0, true)
		draw_circle(centre, radius * 0.7, Color(1.0, 0.75, 0.25, 0.9 * fade), true, -1.0, true)
		draw_circle(centre, radius * 0.4, Color(1.0, 1.0, 0.85, fade), true, -1.0, true)
		draw_arc(centre, radius * 1.3, 0, TAU, 32, Color(1.0, 0.85, 0.6, 0.6 * fade), 3.0, true)
