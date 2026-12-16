class_name BattleIndex
extends RefCounted
## Section 3 of docs/core_redesign.md: four parts, each capped
## (BattleRules.CAPS), summed into the battle index, −100..+100, from the
## player's side (positive: the player leads). Holding ±WIN_INDEX for
## WIN_HOLD_TICKS wins; dropping back below restarts the count. Pure numbers:
## the simulation feeds it once a second.

enum Part { CONTROL, WAR, SUPPLY, OBJECTIVE }

const NO_SIDE: int = -1

## Per Part, capped, from the player's side.
var parts: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var total: float = 0.0
## Side holding the index at or past ±WIN_INDEX, or NO_SIDE.
var leader: int = NO_SIDE
## Ticks the leader has held it so far.
var hold_ticks: int = 0


## `raw` per Part: the lead as a share of what maxes that part out (1.0 =
## full cap for the player, −1.0 for the enemy); anything past ±1 is capped.
func evaluate(raw: PackedFloat32Array) -> void:
	var sum: float = 0.0
	for i: int in parts.size():
		parts[i] = clampf(raw[i], -1.0, 1.0) * BattleRules.CAPS[i]
		sum += parts[i]
	total = clampf(sum, -BattleRules.MAX_INDEX, BattleRules.MAX_INDEX)


## `ticks` more of the current total; returns the side that has now held
## ±WIN_INDEX long enough, or NO_SIDE.
func advance(ticks: int) -> int:
	var side: int = NO_SIDE
	if total >= BattleRules.WIN_INDEX:
		side = GameMap.Side.PLAYER
	elif total <= -BattleRules.WIN_INDEX:
		side = GameMap.Side.ENEMY
	if side == NO_SIDE:
		hold_ticks = 0
	elif side == leader:
		hold_ticks += ticks
	else:
		hold_ticks = ticks
	leader = side
	return side if side != NO_SIDE and hold_ticks >= BattleRules.WIN_HOLD_TICKS else NO_SIDE


func reset() -> void:
	parts = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	total = 0.0
	leader = NO_SIDE
	hold_ticks = 0


func hash_parts() -> Array:
	return [parts, total, leader, hold_ticks]
