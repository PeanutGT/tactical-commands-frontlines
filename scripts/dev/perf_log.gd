class_name PerfLog
extends RefCounted
## How long the last frames, simulation ticks and AI turns took, in
## milliseconds, for the debug panel. Only written to while it shows.

const FRAMES: int = 240
const TICKS: int = 100

var frames: PackedFloat32Array = PackedFloat32Array()
var steps: PackedFloat32Array = PackedFloat32Array()
var ai: PackedFloat32Array = PackedFloat32Array()
var _last_us: int = 0


## A frame begins at `now_us` (Time.get_ticks_usec).
func frame(now_us: int) -> void:
	if _last_us > 0:
		_push(frames, (now_us - _last_us) / 1000.0, FRAMES)
	_last_us = now_us


## One tick: the simulation took `step_us`, the AIs `ai_us`.
func tick(step_us: int, ai_us: int) -> void:
	_push(steps, step_us / 1000.0, TICKS)
	_push(ai, ai_us / 1000.0, TICKS)


## Forgets everything, so that time spent closed does not count as a frame.
func clear() -> void:
	frames.clear()
	steps.clear()
	ai.clear()
	_last_us = 0


static func average(list: PackedFloat32Array) -> float:
	var sum: float = 0.0
	for v: float in list:
		sum += v
	return sum / list.size() if not list.is_empty() else 0.0


static func worst(list: PackedFloat32Array) -> float:
	var most: float = 0.0
	for v: float in list:
		most = maxf(most, v)
	return most


static func _push(list: PackedFloat32Array, v: float, most: int) -> void:
	list.append(v)
	if list.size() > most:
		list.remove_at(0)
