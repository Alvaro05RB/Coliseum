class_name BossHP
## Boss HP calculated from the player's own damage (used by every boss).
##
## HP = average player damage per second x attack uptime x fight length.
## The damage per second of each form is read from the player itself
## (damage of one attack / seconds one attack animation lasts), so if the
## player gets stronger or faster, the bosses get more HP automatically.
## With the current numbers: Melee 50 / (8 frames / 21.6 fps) = 135 DPS,
## Ranged 50 / (8 frames / 32.4 fps) = 202 DPS, average 169
## -> 169 x 0.35 x 45 s = about 2650 HP (an Adrian has 100).


## "multiplier" is the endless-mode scaling (and the 75% pair rule).
static func calculate(player: Node, fight_time: float, uptime: float, min_hp: int,
		multiplier: float, boss_name: String) -> int:
	if player == null:
		return int(round(min_hp * multiplier / 50.0)) * 50
	var melee_dps := get_attack_dps(player, "Melee_Attack", player.get("attack_damage"))
	var ranged_dps := get_attack_dps(player, "Ranged_Attack", player.get("ranged_damage"))
	var average_dps := (melee_dps + ranged_dps) / 2.0
	var hp_needed := average_dps * uptime * fight_time * Players.hp_scale()
	var hp := maxi(int(round(hp_needed / 50.0)) * 50, min_hp)  # rounded to 50
	hp = maxi(int(round(hp * Players.boss_hp_scale() / 50.0)) * 50, 50)
	hp = int(round(hp * multiplier / 50.0)) * 50
	print("%s HP: %d (x%.2f, player DPS: melee %.0f, ranged %.0f)" % [boss_name, hp, multiplier, melee_dps, ranged_dps])
	return hp


## Damage per second of one player attack animation.
static func get_attack_dps(player: Node, animation: String, damage: int) -> float:
	var frames := (player.get_node("AnimatedSprite2D") as AnimatedSprite2D).sprite_frames
	var seconds := frames.get_frame_count(animation) / frames.get_animation_speed(animation)
	return damage / seconds
