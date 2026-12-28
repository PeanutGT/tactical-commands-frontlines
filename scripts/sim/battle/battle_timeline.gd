class_name BattleTimeline
extends RefCounted
## The match over time for the results screen: a sample of each side's
## numbers every BattleRules.TIMELINE_SEC, one more when the match ends, and
## every event (BattleEvent), oldest first. Data only.

## What is sampled for each side. SHARE: per cent of the map's point value
## held. MORALE: VictoryScore.morale. ARMY: value of the troops in the field.
## LOST: value lost since deployment. SPENT: supply spent on cards.
enum Metric { SHARE, MORALE, ARMY, LOST, SPENT }

## Tick of each sample.
var ticks: PackedInt32Array = PackedInt32Array()
## Every event of the match, oldest first, at most BattleRules.TIMELINE_EVENTS_KEPT.
var events: Array[BattleEvent] = []
## Metric × 2 + side -> its value at each sample.
var _series: Array[PackedFloat32Array] = []


func _init() -> void:
	for i: int in Metric.size() * 2:
		_series.append(PackedFloat32Array())


func size() -> int:
	return ticks.size()


## `side`'s `metric` at each sample.
func series(metric: Metric, side: int) -> PackedFloat32Array:
	return _series[metric * 2 + side]


## A sample at `tick`: per Metric, [player's, enemy's]. A second one at the
## same tick replaces the first.
func record(tick: int, values: Array[PackedFloat32Array]) -> void:
	var again: bool = not ticks.is_empty() and ticks[ticks.size() - 1] == tick
	if not again:
		ticks.append(tick)
	for m: int in Metric.size():
		for side: int in 2:
			var s: PackedFloat32Array = _series[m * 2 + side]
			if again:
				s[s.size() - 1] = values[m][side]
			else:
				s.append(values[m][side])
			_series[m * 2 + side] = s


func add_event(e: BattleEvent) -> void:
	events.append(e)
	if events.size() > BattleRules.TIMELINE_EVENTS_KEPT:
		events.pop_front()
