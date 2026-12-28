class_name VictoryScore
extends RefCounted
## The ways to win, any of them picked together before the match starts
## (Peanut, 2026-12-28); the first one reached ends it. FRONT (據點戰線): hold
## BattleRules.WIN_SHARE of the map's point value for WIN_HOLD_SEC; below the
## line the count runs back slowly. MORALE (雙方士氣): each side starts with
## BattleRules.MORALE_START, losses and holding fewer points wear it down,
## and whoever has none left loses. HQ (摧毀總部): Simulation._check_end looks
## at that one. Pure numbers: Battle feeds it once a second.

enum Goal { FRONT, MORALE, HQ }

const DEFAULT_GOALS: int = 1 << Goal.FRONT | 1 << Goal.HQ

const NO_SIDE: int = -1
## Shares are sums of point values; this much short of the line still counts.
const EPSILON: float = 0.0001

## The goals this match has, a bit (1 << Goal) for each.
var goals: int = DEFAULT_GOALS
## The goal advance() found reached.
var won_by: Goal = Goal.FRONT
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
	var front: int = _advance_front(ticks) if has(Goal.FRONT) else NO_SIDE
	var worn: int = _advance_morale(ticks, lost) if has(Goal.MORALE) else NO_SIDE
	won_by = Goal.MORALE if front == NO_SIDE else Goal.FRONT
	return worn if front == NO_SIDE else front


func has(goal: Goal) -> bool:
	return goals & (1 << goal) != 0


## A set of goals as `goals` keeps it.
static func of(picked: Array[Goal]) -> int:
	var out: int = 0
	for g: Goal in picked:
		out |= 1 << g
	return out


## `wanted` without anything unknown; the default when nothing is left.
static func valid_goals(wanted: int) -> int:
	var known: int = wanted & ((1 << Goal.size()) - 1)
	return known if known != 0 else DEFAULT_GOALS


## The goals kept in `section` of a preferences file. Before they could be
## combined, "victory" held one of FRONT and MORALE, always with the HQ.
static func load_goals(cfg: ConfigFile, section: String) -> int:
	if not cfg.has_section_key(section, "goals") and cfg.has_section_key(section, "victory"):
		return of([clampi(int(cfg.get_value(section, "victory")), 0, 1) as Goal, Goal.HQ])
	return valid_goals(int(cfg.get_value(section, "goals", DEFAULT_GOALS)))


func over_line(side: int) -> bool:
	return share[side] >= BattleRules.WIN_SHARE - EPSILON


## FRONT: seconds `side` still has to hold the line.
func hold_left_sec(side: int) -> float:
	return float(maxi(0, BattleRules.WIN_HOLD_TICKS - hold_ticks[side])) / Simulation.TICK_RATE


## MORALE: what `side` loses a minute by holding fewer points.
func drain_per_min(side: int) -> float:
	return maxf(0.0, share[1 - side] - share[side]) * BattleRules.MORALE_DRAIN_PER_MIN


## How far ahead `side` is, −1..1: by point share, by morale, or halfway
## between them when the match has both; 0 with neither.
func lead(side: int) -> float:
	var sum: float = 0.0
	var n: int = 0
	if has(Goal.FRONT):
		sum += share[side] - share[1 - side]
		n += 1
	if has(Goal.MORALE):
		sum += (morale[side] - morale[1 - side]) / BattleRules.MORALE_START
		n += 1
	return sum / n if n > 0 else 0.0


func hash_parts() -> Array:
	return [goals, share, hold_ticks, leader, morale, _drained]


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
