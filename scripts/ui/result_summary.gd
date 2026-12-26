class_name ResultSummary
extends RefCounted
## What the results screen shows (docs/core_redesign.md section 9), read
## once from the finished match: why it ended, the world line, the battle
## index over time with its key events, and the player's groups' records.

## Key events listed (and marked on the chart), at most.
const EVENTS_SHOWN: int = 8

## Why it ended, then the final index and its parts.
var reason: String = ""
## WorldNames.map_line for the map.
var world: String = ""
var timeline: BattleTimeline
## Ticks the index started counting, the shields dropped (-1: never) and the match ended.
var deploy_tick: int = 0
var decisive_tick: int = -1
var end_tick: int = 0
var event_ticks: PackedInt32Array = PackedInt32Array()
## "4:05　東橋失守−3", one per key event, oldest first.
var event_lines: PackedStringArray = PackedStringArray()
## The player's groups (both sides' while watching): [group, kills, losses, control time "m:ss", supply cuts].
var group_rows: Array[Array] = []
## GameMap.Side of each of them.
var group_sides: PackedInt32Array = PackedInt32Array()


static func from_sim(sim: Simulation, end: Simulation.End, winner: int) -> ResultSummary:
	var r: ResultSummary = ResultSummary.new()
	var b: Battle = sim.battle
	r.reason = ResultText.reason(end, winner, b) + "\n戰局指數%s　%s" % [BattleText.signed(b.index.total), BattleText.result_parts(b.index)]
	r.world = WorldNames.map_line(sim.map.config.name)
	r.timeline = b.timeline
	r.deploy_tick = b.deploy_ticks
	r.end_tick = sim.tick
	var names: PackedStringArray = BattleText.site_names(b, sim.map)
	for e: BattleEvent in b.timeline.events:
		if e.kind == BattleEvent.Kind.DECISIVE:
			r.decisive_tick = e.tick
			break
	for e: BattleEvent in ResultText.key_events(b.timeline, EVENTS_SHOWN):
		r.event_ticks.append(e.tick)
		r.event_lines.append(ResultText.event_line(e, names))
	for side: int in 2 if SideNames.watching else 1:
		var a: Army = sim.armies[side]
		if a == null:
			continue
		for g: int in a.group_count():
			var rec: GroupRecord = a.records[g]
			if not rec.used:
				continue
			r.group_rows.append([Army.group_name(g), rec.kills, rec.losses,
				BattleText.clock(rec.control_sec), rec.supply_cuts])
			r.group_sides.append(side)
	return r
