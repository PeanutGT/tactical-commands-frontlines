class_name VictoryScore
extends RefCounted
## How a match is won short of destroying the enemy HQ, one of two ways
## picked before it starts (Peanut, 2026-12-28). FRONT (據點戰線): hold
## BattleRules.WIN_SHARE of the map's point value for WIN_HOLD_SEC; below the
## line the count runs back slowly. MORALE (雙方士氣): each side starts with
## BattleRules.MORALE_START, losses and holding fewer points wear it down,
## and whoever has none left loses. Pure numbers: Battle feeds it once a second.

enum Mode { FRONT, MORALE }

const NO_SIDE: int = -1
## Shares are sums of point values; this much short of the line still counts.
const EPSILON: float = 0.0001

var mode: Mode = Mode.FRONT
## Share of the map's point value each GameMap.Side holds, 0..1.
var share: Array[float] = [0.0, 0.0]
## FRONT: ticks each side has held the line so far.
var hold_ticks: Array[int] = [0, 0]
## FRONT: side over the line now, or NO_SIDE.
var leader: int = NO_SIDE
## MORALE: what each side has left.
var morale: Array[float] = [BattleRules.MORALE_START, BattleRules.MORALE_START]
## MORALE: lost so far by holding fewer points.
var _drained: Array[float] = [0.0, 0.0]


## `ticks` more at the current shares, with `lost` the value each side has
## lost since deployment. The side that has won, Simulation.DRAW, or NO_SIDE.
func advance(ticks: int, lost: Array[float]) -> int:
	return _advance_front(ticks) if mode == Mode.FRONT else _advance_morale(ticks, lost)


func over_line(side: int) -> bool:
	return share[side] >= BattleRules.WIN_SHARE - EPSILON


## FRONT: seconds `side` still has to hold the line.
func hold_left_sec(side: int) -> float:
	return float(maxi(0, BattleRules.WIN_HOLD_TICKS - hold_ticks[side])) / Simulation.TICK_RATE


## MORALE: what `side` loses a minute by holding fewer points.
func drain_per_min(side: int) -> float:
	return maxf(0.0, share[1 - side] - share[side]) * BattleRules.MORALE_DRAIN_PER_MIN


## How far ahead `side` is, −1..1: by point share, or by morale.
func lead(side: int) -> float:
	if mode == Mode.MORALE:
		return (morale[side] - morale[1 - side]) / BattleRules.MORALE_START
	return share[side] - share[1 - side]


func hash_parts() -> Array:
	return [mode, share, hold_ticks, leader, morale, _drained]


func _advance_front(ticks: int) -> int:
	leader = NO_SIDE
	for side: int in 2:
		if over_line(side):
			leader = side
			hold_ticks[side] += ticks
		else:
			hold_ticks[side] = maxi(0, hold_ticks[side] - roundi(ticks * BattleRules.HOLD_BACK_RATE))
	return leader if leader != NO_SIDE and hold_ticks[leader] >= BattleRules.WIN_HOLD_TICKS else NO_SIDE


func _advance_morale(ticks: int, lost: Array[float]) -> int:
	for side: int in 2:
		_drained[side] += drain_per_min(side) * ticks / (60.0 * Simulation.TICK_RATE)
		morale[side] = maxf(0.0, BattleRules.MORALE_START - lost[side] * BattleRules.MORALE_PER_VALUE - _drained[side])
	if morale[0] > 0.0 and morale[1] > 0.0:
		return NO_SIDE
	if morale[0] == morale[1]:
		return Simulation.DRAW
	return 0 if morale[0] > morale[1] else 1
