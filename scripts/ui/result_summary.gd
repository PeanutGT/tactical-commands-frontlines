class_name ResultSummary
extends RefCounted
## What the results screen shows, read once from the finished match: why it
## ended, both sides' totals, the loss table by unit type, the numbers over
## time with what to mark on them, and the groups' records.

enum MarkKind { POINT, BATTLE, OBJECT }

## A fight counts as a big one from this much value lost by both sides
## within BATTLE_SEC; at most this many marks of each kind.
const BATTLE_VALUE: float = 15.0
const BATTLE_SEC: float = 60.0
const MARKS_KEPT: int = 10
## Row for what no unit type of its own did (MatchStats.OTHER).
const OTHER_NAME: String = "支援火力等"


## One total for both sides.
class Total:
	var name: String
	var values: Array[float] = [0.0, 0.0]
	## Fewer is better.
	var low_wins: bool = false
	var percent: bool = false
	## Neither more nor less of it is better.
	var neutral: bool = false

	## Side that did better, or -1.
	func better() -> int:
		if neutral or values[0] == values[1]:
			return -1
		return 0 if (values[0] > values[1]) != low_wins else 1


## One unit type of the loss table; per side.
class LossRow:
	var type_id: StringName
	var name: String
	var deployed: Array[int] = [0, 0]
	var lost: Array[int] = [0, 0]
	var kills: Array[int] = [0, 0]
	## Per side, what destroyed the lost ones: [name, count], most first.
	var lost_to: Array[Array] = [[], []]


## Something on the chart, `side` the one it was good for.
class Mark:
	var kind: MarkKind
	var tick: int
	var side: int
	var text: String


## VictoryScore.goals of the match.
var goals: int = VictoryScore.DEFAULT_GOALS
var reason: String = ""
## WorldNames.map_line for the map.
var world: String = ""
var end_tick: int = 0
var timeline: BattleTimeline
var totals: Array[Total] = []
## Most deployed first; OTHER last.
var losses: Array[LossRow] = []
## Oldest first.
var marks: Array[Mark] = []
## The player's groups (both sides' while watching): [group, kills, losses, control time "m:ss", supply cuts].
var group_rows: Array[Array] = []
## GameMap.Side of each of them.
var group_sides: PackedInt32Array = PackedInt32Array()


static func from_sim(sim: Simulation, end: Simulation.End, winner: int) -> ResultSummary:
	var r: ResultSummary = ResultSummary.new()
	r.goals = sim.battle.score.goals
	r.reason = ResultText.reason(end, winner)
	r.world = WorldNames.map_line(sim.map.config.name)
	r.timeline = sim.battle.timeline
	r.end_tick = sim.tick
	r._read_totals(sim)
	r.losses = loss_rows(sim.stats)
	r.marks = marks_of(sim.battle.timeline, BattleText.point_names(sim.map))
	r._read_groups(sim)
	return r


func _read_totals(sim: Simulation) -> void:
	var s: VictoryScore = sim.battle.score
	if s.has(VictoryScore.Goal.FRONT):
		_total("據點占比", s.share[0] * 100.0, s.share[1] * 100.0).percent = true
	if s.has(VictoryScore.Goal.MORALE):
		_total("剩餘士氣", s.morale[0], s.morale[1])
	if s.has(VictoryScore.Goal.HQ) and sim.hq[0] != null and sim.hq[1] != null:
		_total("總部血量", sim.hq_hp(0) / sim.hq[0].max_hp() * 100.0, sim.hq_hp(1) / sim.hq[1].max_hp() * 100.0).percent = true
	var a: MatchStats = sim.stats[0]
	var b: MatchStats = sim.stats[1]
	_total("擊毀", a.kills, b.kills)
	_total("損失", a.lost, b.lost).low_wins = true
	_total("最多據點", a.peak_points, b.peak_points)
	_total("摧毀設施", a.objects_destroyed, b.objects_destroyed)
	_total("花費補給", a.supply_spent, b.supply_spent).neutral = true


func _total(p_name: String, own: float, enemy: float) -> Total:
	var t: Total = Total.new()
	t.name = p_name
	t.values = [own, enemy]
	totals.append(t)
	return t


static func loss_rows(stats: Array[MatchStats]) -> Array[LossRow]:
	var by_id: Dictionary[StringName, LossRow] = {}
	for side: int in 2:
		for id: StringName in stats[side].by_type:
			var t: MatchStats.Tally = stats[side].by_type[id]
			if t.deployed <= 0 and t.lost == 0 and t.kills == 0:
				continue
			if not by_id.has(id):
				by_id[id] = LossRow.new()
				by_id[id].type_id = id
				by_id[id].name = _type_name(id)
			var row: LossRow = by_id[id]
			row.deployed[side] = t.deployed
			row.lost[side] = t.lost
			row.kills[side] = t.kills
			for killer: StringName in t.lost_to:
				row.lost_to[side].append([_type_name(killer), t.lost_to[killer]])
			row.lost_to[side].sort_custom(func(x: Array, y: Array) -> bool: return x[1] > y[1] or (x[1] == y[1] and x[0] < y[0]))
	var out: Array[LossRow] = []
	out.assign(by_id.values())
	out.sort_custom(func(x: LossRow, y: LossRow) -> bool:
		if (x.type_id == MatchStats.OTHER) != (y.type_id == MatchStats.OTHER):
			return y.type_id == MatchStats.OTHER
		var dx: int = x.deployed[0] + x.deployed[1]
		var dy: int = y.deployed[0] + y.deployed[1]
		return dx > dy or (dx == dy and x.type_id < y.type_id))
	return out


static func _type_name(id: StringName) -> String:
	return OTHER_NAME if id == MatchStats.OTHER else UnitType.of(id).display_name


## Points taken, big battles and objects destroyed, the biggest of each kind.
static func marks_of(t: BattleTimeline, names: PackedStringArray) -> Array[Mark]:
	var out: Array[Mark] = _battles(t)
	for kind: MarkKind in [MarkKind.POINT, MarkKind.OBJECT]:
		var of_kind: BattleEvent.Kind = BattleEvent.Kind.POINT if kind == MarkKind.POINT else BattleEvent.Kind.OBJECT_LOST
		var found: Array[BattleEvent] = t.events.filter(func(e: BattleEvent) -> bool:
			return e.kind == of_kind and (kind != MarkKind.POINT or e.side != VictoryScore.NO_SIDE))
		found.sort_custom(func(x: BattleEvent, y: BattleEvent) -> bool:
			return absf(x.delta) > absf(y.delta) or (absf(x.delta) == absf(y.delta) and x.tick < y.tick))
		for e: BattleEvent in found.slice(0, MARKS_KEPT):
			out.append(_mark(kind, e.tick, 0 if e.delta > 0.0 else 1, BattleText.event_text(e, names)))
	out.sort_custom(func(x: Mark, y: Mark) -> bool: return x.tick < y.tick or (x.tick == y.tick and x.kind < y.kind))
	return out


## Windows of BATTLE_SEC where the most value was lost, none overlapping.
static func _battles(t: BattleTimeline) -> Array[Mark]:
	var out: Array[Mark] = []
	var lost: Array[PackedFloat32Array] = [t.series(BattleTimeline.Metric.LOST, 0), t.series(BattleTimeline.Metric.LOST, 1)]
	var span: int = roundi(BATTLE_SEC / BattleRules.TIMELINE_SEC)
	var windows: Array[Array] = []
	for i: int in range(1, t.size()):
		var from: int = maxi(0, i - span)
		var own: float = lost[0][i] - lost[0][from]
		var enemy: float = lost[1][i] - lost[1][from]
		if own + enemy >= BATTLE_VALUE:
			windows.append([own + enemy, i, own, enemy])
	windows.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0] or (x[0] == y[0] and x[1] < y[1]))
	var taken: Array[int] = []
	for w: Array in windows:
		if taken.size() >= MARKS_KEPT:
			break
		if taken.any(func(i: int) -> bool: return absi(i - int(w[1])) < span):
			continue
		taken.append(w[1])
		out.append(_mark(MarkKind.BATTLE, t.ticks[maxi(0, int(w[1]) - span / 2)], 0 if w[2] <= w[3] else 1,
			"大戰　%s損失 %d　%s損失 %d" % [SideNames.of(0), roundi(w[2]), SideNames.of(1), roundi(w[3])]))
	return out


static func _mark(kind: MarkKind, tick: int, side: int, text: String) -> Mark:
	var m: Mark = Mark.new()
	m.kind = kind
	m.tick = tick
	m.side = side
	m.text = text
	return m


func _read_groups(sim: Simulation) -> void:
	for side: int in 2 if SideNames.watching else 1:
		var a: Army = sim.armies[side]
		if a == null:
			continue
		for g: int in a.group_count():
			var rec: GroupRecord = a.records[g]
			if not rec.used:
				continue
			group_rows.append([Army.group_name(g), rec.kills, rec.losses, BattleText.clock(rec.control_sec), rec.supply_cuts])
			group_sides.append(side)
