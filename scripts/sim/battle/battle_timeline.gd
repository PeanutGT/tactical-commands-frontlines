class_name BattleTimeline
extends RefCounted
## The battle index over the whole match, for the results screen
## (docs/core_redesign.md section 9): a sample of the total and the four parts
## every BattleRules.TIMELINE_SEC from the end of deployment, one more when
## the match ends, and every event (BattleEvent), oldest first. Data only.

## Tick of each sample.
var ticks: PackedInt32Array = PackedInt32Array()
## Total at each sample, from the player's side.
var totals: PackedFloat32Array = PackedFloat32Array()
## Per BattleIndex.Part, the part at each sample.
var parts: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
## Every event of the match, oldest first, at most BattleRules.TIMELINE_EVENTS_KEPT.
var events: Array[BattleEvent] = []


func size() -> int:
	return ticks.size()


## Samples `index` at `tick`; a second sample at the same tick replaces the first.
func record(tick: int, index: BattleIndex) -> void:
	if not ticks.is_empty() and ticks[ticks.size() - 1] == tick:
		ticks.resize(ticks.size() - 1)
		totals.resize(totals.size() - 1)
		for p: PackedFloat32Array in parts:
			p.resize(p.size() - 1)
	ticks.append(tick)
	totals.append(index.total)
	for i: int in parts.size():
		parts[i].append(index.parts[i])


func add_event(e: BattleEvent) -> void:
	events.append(e)
	if events.size() > BattleRules.TIMELINE_EVENTS_KEPT:
		events.pop_front()
