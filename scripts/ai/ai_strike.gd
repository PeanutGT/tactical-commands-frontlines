class_name AiStrike
extends RefCounted
## Breaks a front that has locked. With both sides at the weight cap and dug
## in at their points, attacks of one or two groups each got nowhere for the
## rest of the match (docs/combat_ai.md). When the number of points held has
## hardly changed for LOCK_SEC and the army is big enough, about half of the
## side's groups, holding ones too, gather short of the weakest place in the
## enemy's front and go in together. Taken, one of them stays to hold it and
## the others go straight on to the next; beaten back, they rest and the next strike goes elsewhere, with more.

enum Phase { NONE, GATHER, STRIKE }

## The front counts as locked after this long without MOVED points won or lost.
const LOCK_SEC: float = 150.0
const MOVED: int = 2
## Share of the weight cap the side must have on the field.
const STRONG_AT: float = 0.6
## Share of its groups that go; at least MIN_GROUPS go and MIN_LEFT stay.
const FORCE_SHARE: float = 0.55
## Each strike beaten back since the front last moved adds this share: half
## the army was not enough against one as big that is dug in.
const FORCE_MORE: float = 0.2
const MIN_GROUPS: int = 2
const MIN_LEFT: int = 1
## They gather this far short of the target (cells), and go once GATHERED of
## their strength is within NEAR_CELLS of there, or after GATHER_SEC.
const SHORT_CELLS: float = 22.0
const NEAR_CELLS: float = 14.0
const GATHERED: float = 0.7
const GATHER_SEC: float = 160.0
## Beaten back: down to this share of its strength, or no nearer the target
## for STUCK_SEC.
const BEATEN_AT: float = 0.4
const STUCK_SEC: float = 150.0
## Rest between strikes, and how long a target that held out counts as
## HELD_OUT cells further.
const REST_SEC: float = 60.0
const HELD_OUT_SEC: float = 420.0
const HELD_OUT: float = 120.0
## The enemy HQ counts as this share of its cost to a side that leads.
const HQ_PULL: float = 0.35
## The group left at a place taken stays this long.
const KEEP_SEC: float = 150.0
## Every so many-th group goes in round the side.
const FLANK_EVERY: int = 3

var ai: AiPlayer
var phase: Phase = Phase.NONE
var groups: Array[int] = []
var target: Vector2i = Vector2i(-1, -1)
var gather_at: Vector2i = Vector2i(-1, -1)
## Points held when the count last moved by MOVED, and when that was.
var _held: int = -1
var _moved_tick: int = 0
var _phase_tick: int = 0
var _rest_until: int = 0
## Strikes beaten back since the front last moved.
var _beaten: int = 0
var _start_strength: float = 0.0
var _nearest: float = INF
var _nearer_tick: int = 0
## Group left at a place taken -> [cell, tick until which it stays].
var _keepers: Dictionary[int, Array] = {}
## Target -> tick it beat a strike back.
var _held_out: Dictionary[Vector2i, int] = {}


func _init(p_ai: AiPlayer) -> void:
	ai = p_ai


## Orders ([kind, cell, urgent] by group) for the groups on a strike or left
## where one went through, none while there are none; everyone else's are not its business. `all` groups
## stand at `centres`; `targets` are the places the side may attack.
func orders(all: Array[int], centres: Dictionary[int, Vector2], targets: Array[Vector2i]) -> Dictionary[int, Array]:
	var out: Dictionary[int, Array] = _strike_orders(all, centres, targets)
	for g: int in _keepers.keys():
		if ai.sim.tick >= int(_keepers[g][1]) or not all.has(g) or out.has(g) or targets.has(_keepers[g][0]):
			_keepers.erase(g)
		else:
			out[g] = [GroupOrder.Kind.DEFEND, _keepers[g][0], true]
	return out


func _strike_orders(all: Array[int], centres: Dictionary[int, Vector2], targets: Array[Vector2i]) -> Dictionary[int, Array]:
	_watch()
	groups = groups.filter(func(g: int) -> bool: return all.has(g))
	if phase != Phase.NONE and groups.is_empty():
		_end(false)
	var places: Array[Vector2i] = _places(targets)
	if phase == Phase.NONE:
		if places.is_empty() or not _should_start(all.size()):
			return {}
		_start(all, centres, places)
	elif not places.has(target):
		# Taken: on to the next while the enemy is off balance.
		if places.is_empty():
			_end(false)
			return {}
		_leave_one(centres)
		target = _weakest(places, Vector2(target))
		_go(centres)
	if phase == Phase.GATHER and _is_gathered(centres):
		_go(centres)
	if phase == Phase.STRIKE and _is_beaten(centres):
		_end(true)
		return {}
	var out: Dictionary[int, Array] = {}
	for i: int in groups.size():
		if phase == Phase.GATHER:
			out[groups[i]] = [GroupOrder.Kind.ATTACK, gather_at, true]
		else:
			var side_way: bool = i % FLANK_EVERY == FLANK_EVERY - 1 and ai.can_flank()
			out[groups[i]] = [GroupOrder.Kind.FLANK if side_way else GroupOrder.Kind.ATTACK, target, true]
	return out


## Whether nothing has moved for so long that only a strike will.
func is_locked() -> bool:
	return ai.sim.tick - _moved_tick >= _ticks(LOCK_SEC)


func _watch() -> void:
	var held: int = ai.sim.points_held(ai.side)
	if _held < 0 or absi(held - _held) >= MOVED:
		_held = held
		_moved_tick = ai.sim.tick
		_beaten = 0


## A locked front and an army big enough; at once, whatever its size, when
## the enemy is winning on points.
func _should_start(group_count: int) -> bool:
	if ai.must_retake():
		return group_count >= MIN_GROUPS + MIN_LEFT
	return is_locked() and ai.sim.tick >= _rest_until and group_count >= MIN_GROUPS + MIN_LEFT \
		and ai.sim.field_weight(ai.side) >= ai.sim.map.config.weight_cap * STRONG_AT


## `targets`, and the enemy HQ for a side that holds more than half of the
## points; one already on its way there goes on. Not while a point has to be
## taken back.
func _places(targets: Array[Vector2i]) -> Array[Vector2i]:
	var hq: Vector2i = ai.enemy_hq_cell()
	var out: Array[Vector2i] = targets.filter(func(t: Vector2i) -> bool: return t != hq)
	if ai.hq_wins() and not ai.must_retake() and (ai.sim.points_held(ai.side) * 2 > ai.sim.map.pois.size() or (phase != Phase.NONE and target == hq)):
		out.append(hq)
	return out


func _start(all: Array[int], centres: Dictionary[int, Vector2], places: Array[Vector2i]) -> void:
	var front: Array[Vector2] = ai.held_points_by_front()
	if front.is_empty():
		front.append(ai.sim.home_centre(ai.side))
	var best: float = INF
	var from: Vector2 = front[0]
	for t: Vector2i in places:
		for p: Vector2 in front:
			var c: float = _cost(t, p)
			if c < best:
				best = c
				target = t
				from = p
	gather_at = ai.clamp_cell(Vector2(target).move_toward(from, minf(SHORT_CELLS, from.distance_to(Vector2(target)))))
	var near: Array[int] = all.duplicate()
	near.sort_custom(func(a: int, b: int) -> bool:
		var da: float = centres[a].distance_squared_to(Vector2(gather_at))
		var db: float = centres[b].distance_squared_to(Vector2(gather_at))
		return da < db or (da == db and a < b))
	groups = near.slice(0, clampi(roundi(all.size() * (FORCE_SHARE + FORCE_MORE * _beaten)), MIN_GROUPS, all.size() - MIN_LEFT))
	phase = Phase.GATHER
	_phase_tick = ai.sim.tick


## What it takes to get to `t` from `from`: the way there, the enemies known
## around it, and a strike it beat back not long ago.
func _cost(t: Vector2i, from: Vector2) -> float:
	var c: float = from.distance_to(Vector2(t)) + ai.commander.foe_at(Vector2(t), AiCommander.AROUND_CELLS) * AiCommander.FOE_PULL
	if _held_out.has(t) and ai.sim.tick - _held_out[t] < _ticks(HELD_OUT_SEC):
		c += HELD_OUT
	return c * (HQ_PULL if t == ai.enemy_hq_cell() else 1.0)


func _weakest(places: Array[Vector2i], from: Vector2) -> Vector2i:
	var best: Vector2i = places[0]
	for t: Vector2i in places:
		if _cost(t, from) < _cost(best, from):
			best = t
	return best


## The group nearest the place just taken stays there, if enough go on.
func _leave_one(centres: Dictionary[int, Vector2]) -> void:
	if groups.size() <= MIN_GROUPS:
		return
	var best: int = groups[0]
	for g: int in groups:
		if centres[g].distance_squared_to(Vector2(target)) < centres[best].distance_squared_to(Vector2(target)):
			best = g
	groups.erase(best)
	_keepers[best] = [target, ai.sim.tick + _ticks(KEEP_SEC)]


func _is_gathered(centres: Dictionary[int, Vector2]) -> bool:
	if ai.sim.tick - _phase_tick >= _ticks(GATHER_SEC):
		return true
	var there: float = 0.0
	var all: float = 0.0
	for g: int in groups:
		var s: float = ai.commander.group_strength(g)
		all += s
		if centres[g].distance_to(Vector2(gather_at)) <= NEAR_CELLS:
			there += s
	return there >= all * GATHERED


func _go(centres: Dictionary[int, Vector2]) -> void:
	phase = Phase.STRIKE
	_phase_tick = ai.sim.tick
	_start_strength = _strength()
	_nearest = _distance(centres)
	_nearer_tick = ai.sim.tick


func _is_beaten(centres: Dictionary[int, Vector2]) -> bool:
	var d: float = _distance(centres)
	if d < _nearest - AiCommander.NEARER_CELLS:
		_nearest = d
		_nearer_tick = ai.sim.tick
	return _strength() < _start_strength * BEATEN_AT or ai.sim.tick - _nearer_tick > _ticks(STUCK_SEC)


func _strength() -> float:
	var sum: float = 0.0
	for g: int in groups:
		sum += ai.commander.group_strength(g)
	return sum


## How far the foremost group is from the target.
func _distance(centres: Dictionary[int, Vector2]) -> float:
	var d: float = INF
	for g: int in groups:
		d = minf(d, centres[g].distance_to(Vector2(target)))
	return d


func _end(beaten: bool) -> void:
	if beaten:
		_held_out[target] = ai.sim.tick
		_beaten += 1
	phase = Phase.NONE
	groups = []
	_rest_until = ai.sim.tick + _ticks(REST_SEC)


static func _ticks(sec: float) -> int:
	return roundi(sec * Simulation.TICK_RATE)
